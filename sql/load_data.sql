-- Загрузка data/*.csv. Запускать из корня проекта.
-- ВНИМАНИЕ: прежние данные в этих таблицах удаляются, поэтому скрипт можно запускать повторно.
\set ON_ERROR_STOP on

BEGIN;

TRUNCATE subscribers, cdr_events, topups, fraud_alerts;

\copy subscribers FROM 'data/subscribers.csv' CSV HEADER
\copy cdr_events FROM 'data/cdr_events.csv' CSV HEADER
\copy topups FROM 'data/topups.csv' CSV HEADER
\copy fraud_alerts FROM 'data/fraud_alerts.csv' CSV HEADER

-- id пришли из CSV, поэтому сдвигаем последовательности для будущих INSERT
SELECT
    setval('subscribers_subscriber_id_seq', (SELECT MAX(subscriber_id) FROM subscribers)) AS subscribers,
    setval('cdr_events_event_id_seq', (SELECT MAX(event_id) FROM cdr_events)) AS cdr_events,
    setval('topups_topup_id_seq', (SELECT MAX(topup_id) FROM topups)) AS topups,
    setval('fraud_alerts_alert_id_seq', (SELECT MAX(alert_id) FROM fraud_alerts)) AS fraud_alerts;

COMMIT;

ANALYZE;
