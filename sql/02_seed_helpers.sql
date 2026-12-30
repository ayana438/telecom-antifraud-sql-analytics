INSERT INTO tariffs (name, monthly_fee, included_minutes)
VALUES
    ('Start_199', 199.00, 100),
    ('Smart_399', 399.00, 350),
    ('Pro_699', 699.00, 800),
    ('Unlimited_Max', 1199.00, 2000)
ON CONFLICT (name) DO NOTHING;

CREATE OR REPLACE VIEW v_subscriber_monthly_metrics AS
WITH cdr_agg AS (
    SELECT
        subscriber_id,
        DATE_TRUNC('month', event_ts) AS month_bucket,
        COUNT(*) FILTER (WHERE event_type = 'call') AS calls_cnt,
        COALESCE(SUM(duration_sec) FILTER (WHERE event_type = 'call'), 0) AS call_sec,
        COALESCE(SUM(cost_amount), 0) AS usage_revenue
    FROM cdr_events
    GROUP BY subscriber_id, DATE_TRUNC('month', event_ts)
),
topup_agg AS (
    SELECT
        subscriber_id,
        DATE_TRUNC('month', created_at) AS month_bucket,
        COALESCE(SUM(amount) FILTER (WHERE status = 'success'), 0) AS topups_sum,
        COUNT(*) FILTER (WHERE status = 'chargeback') AS chargebacks_cnt
    FROM topups
    GROUP BY subscriber_id, DATE_TRUNC('month', created_at)
)
SELECT
    s.subscriber_id,
    s.kyc_status,
    t.name AS tariff_name,
    COALESCE(c.month_bucket, p.month_bucket) AS month_bucket,
    COALESCE(c.calls_cnt, 0) AS calls_cnt,
    COALESCE(c.call_sec, 0) AS call_sec,
    COALESCE(c.usage_revenue, 0) + t.monthly_fee AS estimated_arpu,
    COALESCE(p.topups_sum, 0) AS topups_sum,
    COALESCE(p.chargebacks_cnt, 0) AS chargebacks_cnt
FROM subscribers s
JOIN tariffs t ON t.tariff_id = s.tariff_id
FULL OUTER JOIN cdr_agg c
    ON c.subscriber_id = s.subscriber_id
FULL OUTER JOIN topup_agg p
    ON p.subscriber_id = s.subscriber_id
   AND p.month_bucket = c.month_bucket
WHERE s.subscriber_id IS NOT NULL;