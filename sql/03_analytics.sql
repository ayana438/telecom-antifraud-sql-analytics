-- 1. ARPU и динамика по месяцам + MoM изменение
WITH monthly AS (
    SELECT
        month_bucket,
        COUNT(DISTINCT subscriber_id) AS active_subscribers,
        ROUND(AVG(estimated_arpu), 2) AS avg_arpu,
        ROUND(SUM(usage_revenue_plus_fee), 2) AS total_revenue
    FROM (
        SELECT
            subscriber_id,
            month_bucket,
            estimated_arpu,
            estimated_arpu AS usage_revenue_plus_fee
        FROM v_subscriber_monthly_metrics
        WHERE month_bucket IS NOT NULL
    ) m
    GROUP BY month_bucket
)
SELECT
    month_bucket,
    active_subscribers,
    avg_arpu,
    total_revenue,
    LAG(avg_arpu) OVER (ORDER BY month_bucket) AS prev_arpu,
    ROUND(
        (avg_arpu - LAG(avg_arpu) OVER (ORDER BY month_bucket))
        / NULLIF(LAG(avg_arpu) OVER (ORDER BY month_bucket), 0) * 100,
        2
    ) AS mom_arpu_pct
FROM monthly
ORDER BY month_bucket;

-- 2. Скользящее окно трафика (7 событий) и рейтинг внутри тарифа
WITH sub_spend AS (
    SELECT
        s.subscriber_id,
        t.name AS tariff_name,
        DATE_TRUNC('day', c.event_ts) AS day_bucket,
        SUM(c.cost_amount) AS day_cost
    FROM subscribers s
    JOIN tariffs t ON t.tariff_id = s.tariff_id
    JOIN cdr_events c ON c.subscriber_id = s.subscriber_id
    GROUP BY s.subscriber_id, t.name, DATE_TRUNC('day', c.event_ts)
)
SELECT
    subscriber_id,
    tariff_name,
    day_bucket,
    day_cost,
    SUM(day_cost) OVER (
        PARTITION BY subscriber_id
        ORDER BY day_bucket
        ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
    ) AS rolling_7d_cost,
    DENSE_RANK() OVER (
        PARTITION BY tariff_name, day_bucket
        ORDER BY day_cost DESC
    ) AS rank_in_tariff_day
FROM sub_spend;

-- 3. Антифрод: веерные исходящие (много разных получателей за 1 час)
WITH hourly_fanout AS (
    SELECT
        subscriber_id,
        DATE_TRUNC('hour', event_ts) AS hour_bucket,
        COUNT(*) AS events_cnt,
        COUNT(DISTINCT counterparty_hash) AS unique_targets,
        SUM(cost_amount) AS hour_cost
    FROM cdr_events
    WHERE event_type IN ('call', 'sms')
    GROUP BY subscriber_id, DATE_TRUNC('hour', event_ts)
)
SELECT
    subscriber_id,
    hour_bucket,
    events_cnt,
    unique_targets,
    ROUND(hour_cost, 2) AS hour_cost
FROM hourly_fanout
WHERE unique_targets >= 15
ORDER BY unique_targets DESC, hour_cost DESC;

-- 4. Когортное удержание по месяцу регистрации
WITH cohorts AS (
    SELECT
        subscriber_id,
        DATE_TRUNC('month', registered_at) AS cohort_month
    FROM subscribers
),
activity AS (
    SELECT DISTINCT
        subscriber_id,
        DATE_TRUNC('month', event_ts) AS active_month
    FROM cdr_events
)
SELECT
    c.cohort_month,
    a.active_month,
    (
        EXTRACT(YEAR FROM AGE(a.active_month, c.cohort_month)) * 12
        + EXTRACT(MONTH FROM AGE(a.active_month, c.cohort_month))
    )::INT AS month_index,
    COUNT(DISTINCT c.subscriber_id) AS retained_users
FROM cohorts c
JOIN activity a ON a.subscriber_id = c.subscriber_id
GROUP BY 1, 2, 3
ORDER BY 1, 3;