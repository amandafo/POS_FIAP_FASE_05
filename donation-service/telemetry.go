package main

import (
	"context"
	"log/slog"
	"net/http"
	"os"
	"time"

	"go.opentelemetry.io/contrib/instrumentation/net/http/otelhttp"
	"go.opentelemetry.io/otel"
	"go.opentelemetry.io/otel/attribute"
	"go.opentelemetry.io/otel/exporters/otlp/otlpmetric/otlpmetrichttp"
	"go.opentelemetry.io/otel/exporters/otlp/otlptrace/otlptracehttp"
	"go.opentelemetry.io/otel/metric"
	"go.opentelemetry.io/otel/propagation"
	sdkmetric "go.opentelemetry.io/otel/sdk/metric"
	"go.opentelemetry.io/otel/sdk/resource"
	sdktrace "go.opentelemetry.io/otel/sdk/trace"
	"go.opentelemetry.io/otel/trace"
)

const service = "donation-service"

func initTelemetry(ctx context.Context) (func(), error) {
	otel.SetTextMapPropagator(propagation.TraceContext{})
	if os.Getenv("OTEL_EXPORTER_OTLP_ENDPOINT") == "" {
		return func() {}, nil
	}
	res := resource.NewWithAttributes("", attribute.String("service.name", service))
	metrics, err := otlpmetrichttp.New(ctx)
	if err != nil {
		return nil, err
	}
	traces, err := otlptracehttp.New(ctx)
	if err != nil {
		return nil, err
	}
	tp := sdktrace.NewTracerProvider(sdktrace.WithBatcher(traces), sdktrace.WithResource(res))
	mp := sdkmetric.NewMeterProvider(sdkmetric.WithResource(res),
		sdkmetric.WithView(sdkmetric.NewView(sdkmetric.Instrument{Name: "solidary.http.duration"}, sdkmetric.Stream{
			Aggregation: sdkmetric.AggregationExplicitBucketHistogram{Boundaries: []float64{.01, .025, .05, .1, .25, .5, 1, 2.5, 5, 10}},
		})), sdkmetric.WithReader(sdkmetric.NewPeriodicReader(metrics, sdkmetric.WithInterval(5*time.Second))))
	otel.SetTracerProvider(tp)
	otel.SetMeterProvider(mp)
	return func() {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		_ = tp.Shutdown(ctx)
		_ = mp.Shutdown(ctx)
	}, nil
}

type statusWriter struct {
	http.ResponseWriter
	status int
}

func (w *statusWriter) WriteHeader(code int) { w.status = code; w.ResponseWriter.WriteHeader(code) }

func observe(next http.Handler) http.Handler {
	meter := otel.Meter(service)
	requests, _ := meter.Int64Counter("solidary.http.requests")
	duration, _ := meter.Float64Histogram("solidary.http.duration", metric.WithUnit("s"))
	return otelhttp.NewHandler(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		sw := &statusWriter{ResponseWriter: w, status: 200}
		id := trace.SpanContextFromContext(r.Context()).TraceID()
		if id.IsValid() {
			w.Header().Set("X-Trace-ID", id.String())
		}
		next.ServeHTTP(sw, r)
		if r.URL.Path != "/donations" {
			return
		}
		labels := metric.WithAttributes(attribute.String("service_name", service), attribute.String("route", "/donations"),
			attribute.String("method", r.Method), attribute.Int("status_code", sw.status))
		requests.Add(r.Context(), 1, labels)
		duration.Record(r.Context(), time.Since(start).Seconds(), labels)
		slog.Info("request", "service", service, "route", "/donations", "method", r.Method, "status", sw.status, "trace_id", id.String())
	}), service)
}
