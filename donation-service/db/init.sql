CREATE TABLE IF NOT EXISTS donations (
    id BIGSERIAL PRIMARY KEY,
    ngo_id INT NOT NULL CHECK (ngo_id > 0),
    amount NUMERIC(10, 2) NOT NULL CHECK (amount > 0),
    donor_name VARCHAR(100) NOT NULL,
    status VARCHAR(20) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE donations ADD COLUMN IF NOT EXISTS idempotency_key VARCHAR(128);
ALTER TABLE donations ADD COLUMN IF NOT EXISTS request_hash TEXT;

CREATE UNIQUE INDEX IF NOT EXISTS donations_idempotency
    ON donations (idempotency_key);

CREATE TABLE IF NOT EXISTS donation_outbox (
    event_id TEXT PRIMARY KEY,
    donation_id BIGINT NOT NULL REFERENCES donations(id),
    payload JSONB NOT NULL,
    traceparent TEXT,
    attempts INT NOT NULL DEFAULT 0,
    next_attempt TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    sent_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS donation_outbox_pending
    ON donation_outbox (next_attempt) WHERE sent_at IS NULL;
