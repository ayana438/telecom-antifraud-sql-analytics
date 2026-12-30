-- Запрос: абоненты с аномальным числом звонков за неделю.
-- Даты фиксированы, чтобы замер не зависел от дня запуска.

-- Убираем индексы прошлых запусков, чтобы сравнение "до/после" было честным
DROP INDEX IF EXISTS idx_cdr_ts_type_cov;
DROP INDEX IF EXISTS idx_cdr_type_ts_cov;

-- Свежая статистика и карта видимости: оба замера в равных условиях
VACUUM (ANALYZE) cdr_events;

-- ДО: работает idx_cdr_ts_type, но за subscriber_id приходится ходить в таблицу
EXPLAIN (ANALYZE, BUFFERS)
SELECT subscriber_id, COUNT(*) AS calls_cnt
FROM cdr_events
WHERE event_type = 'call'
  AND event_ts >= TIMESTAMP '2026-12-22'
  AND event_ts < TIMESTAMP '2026-12-29'
GROUP BY subscriber_id
HAVING COUNT(*) >= 25;

-- Покрывающий индекс: сначала равенство (event_type), затем диапазон (event_ts),
-- а subscriber_id лежит в самом индексе, поэтому таблицу можно не читать
CREATE INDEX CONCURRENTLY idx_cdr_type_ts_cov
    ON cdr_events (event_type, event_ts)
    INCLUDE (subscriber_id);

-- ПОСЛЕ: ожидаем Index Only Scan, Heap Fetches: 0
EXPLAIN (ANALYZE, BUFFERS)
SELECT subscriber_id, COUNT(*) AS calls_cnt
FROM cdr_events
WHERE event_type = 'call'
  AND event_ts >= TIMESTAMP '2026-12-22'
  AND event_ts < TIMESTAMP '2026-12-29'
GROUP BY subscriber_id
HAVING COUNT(*) >= 25;

-- Пример декларативного партиционирования для продакшн-журнала CDR
CREATE TABLE IF NOT EXISTS cdr_events_part (
    event_id BIGSERIAL,
    subscriber_id BIGINT NOT NULL,
    event_type VARCHAR(16) NOT NULL,
    counterparty_hash VARCHAR(64) NOT NULL,
    cell_id VARCHAR(32) NOT NULL,
    duration_sec INTEGER NOT NULL DEFAULT 0,
    cost_amount NUMERIC(10, 4) NOT NULL DEFAULT 0,
    event_ts TIMESTAMP NOT NULL,
    PRIMARY KEY (event_id, event_ts)
) PARTITION BY RANGE (event_ts);

CREATE TABLE IF NOT EXISTS cdr_events_2026_12
    PARTITION OF cdr_events_part
    FOR VALUES FROM ('2026-12-01 00:00:00') TO ('2027-01-01 00:00:00');