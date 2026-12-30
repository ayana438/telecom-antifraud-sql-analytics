CREATE TABLE IF NOT EXISTS tariffs (
    tariff_id SERIAL PRIMARY KEY,
    name VARCHAR(80) UNIQUE NOT NULL,
    monthly_fee NUMERIC(10, 2) NOT NULL CHECK (monthly_fee >= 0),
    included_minutes INTEGER NOT NULL DEFAULT 0 CHECK (included_minutes >= 0)
);

CREATE TABLE IF NOT EXISTS subscribers (
    subscriber_id BIGSERIAL PRIMARY KEY,
    phone_hash VARCHAR(64) UNIQUE NOT NULL,
    tariff_id INTEGER NOT NULL REFERENCES tariffs (tariff_id),
    registered_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    kyc_status VARCHAR(20) NOT NULL DEFAULT 'pending'
        CHECK (kyc_status IN ('pending', 'verified', 'suspended'))
);

CREATE TABLE IF NOT EXISTS cdr_events (
    event_id BIGSERIAL PRIMARY KEY,
    subscriber_id BIGINT NOT NULL REFERENCES subscribers (subscriber_id),
    event_type VARCHAR(16) NOT NULL CHECK (event_type IN ('call', 'sms', 'data')),
    counterparty_hash VARCHAR(64) NOT NULL,
    cell_id VARCHAR(32) NOT NULL,
    duration_sec INTEGER NOT NULL DEFAULT 0 CHECK (duration_sec >= 0),
    cost_amount NUMERIC(10, 4) NOT NULL DEFAULT 0 CHECK (cost_amount >= 0),
    event_ts TIMESTAMP NOT NULL
);

CREATE TABLE IF NOT EXISTS topups (
    topup_id BIGSERIAL PRIMARY KEY,
    subscriber_id BIGINT NOT NULL REFERENCES subscribers (subscriber_id),
    amount NUMERIC(10, 2) NOT NULL CHECK (amount > 0),
    channel VARCHAR(24) NOT NULL CHECK (channel IN ('app', 'terminal', 'card', 'partner')),
    status VARCHAR(20) NOT NULL DEFAULT 'success'
        CHECK (status IN ('pending', 'success', 'failed', 'chargeback')),
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS fraud_alerts (
    alert_id BIGSERIAL PRIMARY KEY,
    subscriber_id BIGINT NOT NULL REFERENCES subscribers (subscriber_id),
    rule_code VARCHAR(32) NOT NULL,
    risk_score NUMERIC(5, 2) NOT NULL CHECK (risk_score BETWEEN 0 AND 100),
    detected_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(20) NOT NULL DEFAULT 'open'
        CHECK (status IN ('open', 'investigating', 'confirmed_fraud', 'false_positive'))
);

CREATE INDEX IF NOT EXISTS idx_subscribers_tariff ON subscribers (tariff_id);
CREATE INDEX IF NOT EXISTS idx_cdr_sub_ts ON cdr_events (subscriber_id, event_ts DESC);
CREATE INDEX IF NOT EXISTS idx_cdr_ts_type ON cdr_events (event_ts, event_type);
CREATE INDEX IF NOT EXISTS idx_topups_sub_ts ON topups (subscriber_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_alerts_open ON fraud_alerts (subscriber_id, detected_at DESC)
    WHERE status IN ('open', 'investigating');