package main

import (
	"context"
	"crypto/sha256"
	"crypto/subtle"
	"database/sql"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"os"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"

	"go.opentelemetry.io/otel"
	"go.opentelemetry.io/otel/propagation"
	"go.opentelemetry.io/otel/trace"
)

type donation struct {
	ID        int64       `json:"id"`
	NgoID     int         `json:"ngo_id"`
	Amount    json.Number `json:"amount"`
	DonorName string      `json:"donor_name"`
	Status    string      `json:"status"`
	CreatedAt time.Time   `json:"created_at"`
}

type app struct {
	db       *sql.DB
	queue    queueWriter
	queueURL string
}

var (
	errKeyConflict = errors.New("idempotency key used for a different donation")
	amountPattern  = regexp.MustCompile(`^(0|[1-9][0-9]{0,7})(\.[0-9]{1,2})?$`)
	keyPattern     = regexp.MustCompile(`^[a-zA-Z0-9_.:-]{1,128}$`)
)

func decodeDonation(reader io.Reader) (donation, error) {
	var d donation
	decoder := json.NewDecoder(reader)
	if err := decoder.Decode(&d); err != nil {
		return d, err
	}
	if err := decoder.Decode(new(any)); !errors.Is(err, io.EOF) {
		return d, errors.New("expected one JSON object")
	}
	amount := d.Amount.String()
	if d.NgoID <= 0 || strings.TrimSpace(d.DonorName) == "" || utf8.RuneCountInString(d.DonorName) > 100 || !amountPattern.MatchString(amount) {
		return d, errors.New("invalid donation")
	}
	whole, fraction, _ := strings.Cut(amount, ".")
	fraction = (fraction + "00")[:2]
	if whole == "0" && fraction == "00" {
		return d, errors.New("amount must be positive")
	}
	d.Amount = json.Number(whole + "." + fraction)
	d.DonorName = strings.TrimSpace(d.DonorName)
	return d, nil
}

func (a *app) create(w http.ResponseWriter, r *http.Request) {
	if token := os.Getenv("SOLIDARY_CHAOS_TOKEN"); token != "" && subtle.ConstantTimeCompare([]byte(token), []byte(r.Header.Get("X-Solidary-Drill"))) == 1 {
		switch r.Header.Get("X-Solidary-Mode") {
		case "error":
			respond(w, 503, map[string]string{"error": "ensaio controlado"})
			return
		case "slow":
			select {
			case <-r.Context().Done():
				return
			case <-time.After(900 * time.Millisecond):
			}
		}
	}

	d, err := decodeDonation(http.MaxBytesReader(w, r.Body, 32<<10))
	if err != nil {
		respond(w, 400, map[string]string{"error": "doação inválida"})
		return
	}
	key := r.Header.Get("Idempotency-Key")
	if key != "" && !keyPattern.MatchString(key) {
		respond(w, 400, map[string]string{"error": "Idempotency-Key inválida"})
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 8*time.Second)
	defer cancel()
	d, replayed, err := a.persist(ctx, d, key)
	switch {
	case errors.Is(err, errKeyConflict):
		respond(w, 409, map[string]string{"error": "chave já utilizada com outros dados"})
	case err != nil:
		slog.Error("donation persistence failed", "trace_id", trace.SpanContextFromContext(ctx).TraceID().String())
		respond(w, 500, map[string]string{"error": "erro ao registrar doação"})
	default:
		if replayed {
			w.Header().Set("Idempotent-Replayed", "true")
		}
		respond(w, 201, d)
	}
}

func (a *app) persist(ctx context.Context, d donation, key string) (donation, bool, error) {
	ctx, span := otel.Tracer("solidarytech/donation").Start(ctx, "postgres.create_donation", trace.WithSpanKind(trace.SpanKindClient))
	defer span.End()
	tx, err := a.db.BeginTx(ctx, nil)
	if err != nil {
		return d, false, err
	}
	defer tx.Rollback()
	body, err := json.Marshal([]any{d.NgoID, d.Amount, d.DonorName})
	if err != nil {
		return d, false, err
	}
	sum := sha256.Sum256(body)
	hash := hex.EncodeToString(sum[:])
	d.Status = "APPROVED"
	err = tx.QueryRowContext(ctx, `
  INSERT INTO donations (ngo_id,amount,donor_name,status,idempotency_key,request_hash)
  VALUES ($1,$2,$3,$4,NULLIF($5,''),$6)
  ON CONFLICT (idempotency_key) DO NOTHING RETURNING id,created_at
 `, d.NgoID, d.Amount.String(), d.DonorName, d.Status, key, hash).Scan(&d.ID, &d.CreatedAt)
	if errors.Is(err, sql.ErrNoRows) && key != "" {
		var actualHash string
		err = tx.QueryRowContext(ctx, `
   SELECT id,created_at,status,request_hash FROM donations WHERE idempotency_key=$1
  `, key).Scan(&d.ID, &d.CreatedAt, &d.Status, &actualHash)
		if err != nil {
			return d, false, err
		}
		if actualHash != hash {
			return d, false, errKeyConflict
		}
		return d, true, tx.Commit()
	}
	if err != nil {
		return d, false, err
	}
	envelope := struct {
		EventID    string      `json:"event_id"`
		Type       string      `json:"type"`
		DonationID int64       `json:"donation_id"`
		NgoID      int         `json:"ngo_id"`
		Amount     json.Number `json:"amount"`
	}{fmt.Sprintf("donation-%d-created", d.ID), "donation.created", d.ID, d.NgoID, d.Amount}
	payload, err := json.Marshal(envelope)
	if err != nil {
		return d, false, err
	}
	carrier := propagation.MapCarrier{}
	otel.GetTextMapPropagator().Inject(ctx, carrier)
	_, err = tx.ExecContext(ctx, `
  INSERT INTO donation_outbox(event_id,donation_id,payload,traceparent)
  VALUES ($1,$2,$3,NULLIF($4,''))
 `, envelope.EventID, d.ID, string(payload), carrier.Get("traceparent"))
	if err != nil {
		return d, false, err
	}
	return d, false, tx.Commit()
}

func (a *app) list(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), 8*time.Second)
	defer cancel()
	ctx, span := otel.Tracer("solidarytech/donation").Start(ctx, "postgres.list_donations", trace.WithSpanKind(trace.SpanKindClient))
	defer span.End()
	rows, err := a.db.QueryContext(ctx, `
  SELECT id,ngo_id,amount::text,donor_name,status,created_at FROM donations ORDER BY id DESC
 `)
	if err == nil {
		defer rows.Close()
		donations := []donation{}
		for rows.Next() {
			var d donation
			var amount string
			if err = rows.Scan(&d.ID, &d.NgoID, &amount, &d.DonorName, &d.Status, &d.CreatedAt); err != nil {
				break
			}
			d.Amount = json.Number(amount)
			donations = append(donations, d)
		}
		if err == nil {
			err = rows.Err()
		}
		if err == nil {
			respond(w, 200, donations)
			return
		}
	}
	slog.Error("donation query failed")
	respond(w, 500, map[string]string{"error": "erro ao consultar doações"})
}
