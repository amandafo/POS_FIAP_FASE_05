package main

import (
	"context"
	"database/sql"
	"errors"
	"log/slog"
	"time"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/service/sqs"
	"github.com/aws/aws-sdk-go-v2/service/sqs/types"
	"go.opentelemetry.io/otel"
	"go.opentelemetry.io/otel/codes"
	"go.opentelemetry.io/otel/propagation"
	"go.opentelemetry.io/otel/trace"
)

type queueWriter interface {
	SendMessage(context.Context, *sqs.SendMessageInput, ...func(*sqs.Options)) (*sqs.SendMessageOutput, error)
}

func (a *app) publishUntilStopped(ctx context.Context) {
	ticker := time.NewTicker(time.Second)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			for i := 0; i < 20 && ctx.Err() == nil; i++ {
				attempt, cancel := context.WithTimeout(ctx, 8*time.Second)
				sent, err := a.publishOne(attempt)
				cancel()
				if err != nil {
					slog.Warn("outbox iteration failed")
					break
				}
				if !sent {
					break
				}
			}
		}
	}
}

func (a *app) publishOne(ctx context.Context) (bool, error) {
	tx, err := a.db.BeginTx(ctx, nil)
	if err != nil {
		return false, err
	}
	defer tx.Rollback()
	var id, payload, parent string
	var attempts int
	err = tx.QueryRowContext(ctx, `
  SELECT event_id,payload::text,coalesce(traceparent,''),attempts
  FROM donation_outbox WHERE sent_at IS NULL AND next_attempt<=now()
  ORDER BY next_attempt,event_id LIMIT 1 FOR UPDATE SKIP LOCKED
 `).Scan(&id, &payload, &parent, &attempts)
	if errors.Is(err, sql.ErrNoRows) {
		return false, nil
	}
	if err != nil {
		return false, err
	}
	ctx = otel.GetTextMapPropagator().Extract(ctx, propagation.MapCarrier{"traceparent": parent})
	ctx, span := otel.Tracer("solidarytech/donation").Start(ctx, "sqs.publish_donation", trace.WithSpanKind(trace.SpanKindProducer))
	defer span.End()
	carrier := propagation.MapCarrier{}
	otel.GetTextMapPropagator().Inject(ctx, carrier)
	fields := map[string]types.MessageAttributeValue{"event_id": {DataType: aws.String("String"), StringValue: aws.String(id)}}
	if header := carrier.Get("traceparent"); header != "" {
		fields["traceparent"] = types.MessageAttributeValue{DataType: aws.String("String"), StringValue: aws.String(header)}
	}
	sendCtx, cancel := context.WithTimeout(ctx, 4*time.Second)
	_, sendErr := a.queue.SendMessage(sendCtx, &sqs.SendMessageInput{
		QueueUrl: aws.String(a.queueURL), MessageBody: aws.String(payload), MessageAttributes: fields,
	})
	cancel()
	if sendErr != nil {
		span.SetStatus(codes.Error, "SQS unavailable")
		delaySeconds := 1 << min(attempts, 8)
		_, err = tx.ExecContext(ctx, `UPDATE donation_outbox SET attempts=attempts+1,
   next_attempt=now()+($2::int * interval '1 second') WHERE event_id=$1`, id, delaySeconds)
	} else {
		_, err = tx.ExecContext(ctx, "UPDATE donation_outbox SET sent_at=now() WHERE event_id=$1", id)
	}
	if err != nil {
		return false, err
	}
	return true, tx.Commit()
}
