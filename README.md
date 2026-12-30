# telecom-antifraud-sql-analytics

Учебный портфолио-проект по проектированию реляционной БД, SQL-аналитике и выявлению антифрод-аномалий для телеком-оператора. Все данные синтетические.

**Стек:** PostgreSQL 14, SQL, Python 3 (только стандартная библиотека).

## Что внутри
- `docs/er-diagram.mmd` — ER-диаграмма сущностей (`tariffs`, `subscribers`, `cdr_events`, `topups`, `fraud_alerts`).
- `sql/01_schema.sql` — DDL, ограничения целостности и индексы.
- `sql/02_seed_helpers.sql` — базовые тарифы и представление `v_subscriber_monthly_metrics`.
- `sql/load_data.sql` — загрузка `data/*.csv` в таблицы.
- `sql/03_analytics.sql` — CTE, оконные функции (`LAG`, `DENSE_RANK`), когорты и поиск веерных аномалий.
- `sql/04_optimization.sql` — замеры `EXPLAIN (ANALYZE, BUFFERS)`, покрывающий индекс и пример партиционирования.
- `scripts/generate_data.py` — воспроизводимый генератор синтетических данных в `data/*.csv`.

## Быстрый старт

Нужны PostgreSQL 14+ и Python 3.9+. Команды выполняются из корня проекта.

Для Windows PowerShell сначала настройте окно терминала:

```powershell
$env:Path += ";C:\Program Files\PostgreSQL\14\bin"
$env:PGCLIENTENCODING = "UTF8"
$env:PGUSER = "postgres"
```

Затем создайте базу, загрузите данные и запустите запросы:

```bash
python scripts/generate_data.py
createdb telecom_analytics
psql -d telecom_analytics -f sql/01_schema.sql
psql -d telecom_analytics -f sql/02_seed_helpers.sql
psql -d telecom_analytics -f sql/load_data.sql
psql -d telecom_analytics -f sql/03_analytics.sql -o results.txt
psql -d telecom_analytics -f sql/04_optimization.sql
```

Результаты аналитики сохраняются в `results.txt`, планы запросов выводятся в терминал.

`load_data.sql` перед загрузкой очищает `subscribers`, `cdr_events`, `topups` и `fraud_alerts`, поэтому его можно запускать повторно.

## Данные

Период: 1 ноября – 29 декабря 2026 года. Генератор использует фиксированный seed, поэтому данные каждый раз одинаковые.

| Таблица | Строк |
|---|---:|
| `tariffs` | 4 |
| `subscribers` | 2 000 |
| `cdr_events` | 302 738 |
| `topups` | 6 000 |
| `fraud_alerts` | 69 |

В обычный трафик добавлены серии ночного веерного обзвона: 25 абонентов в отдельные ночи связываются с 20–60 разными получателями за час.

## Результаты

### Антифрод
Правило «15 и более уникальных получателей за час» находит все 69 заложенных серий у 25 абонентов без ложных срабатываний. У обычных абонентов максимум 5 получателей за час. Данные синтетические, и аномалии в них выражены явно: на реальном трафике порог пришлось бы подбирать.

### Оптимизация
Запрос считает звонки каждого абонента за неделю и ищет аномально активных.

| | До | После |
|---|---:|---:|
| Доступ к данным | Bitmap Heap Scan | Index Only Scan |
| Прочитано буферов | 579 | 93 |
| Время выполнения | ~12 мс | ~10 мс |

Покрывающий индекс `(event_type, event_ts) INCLUDE (subscriber_id)` сокращает чтение примерно в 6 раз. Время меняется слабо, потому что все данные уже в памяти, а заметную его часть занимает агрегация. Время зависит от компьютера.
