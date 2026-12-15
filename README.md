# Olist: хранилище данных и ETL pipeline

## Описание проекта

Собрала хранилище данных и ETL на открытом датасете [Brazilian E-Commerce (Olist)](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce).

В проекте:
- загрузка CSV в PostgreSQL;
- преобразование данных с помощью SQL;
- проверки качества данных;
- хранилище по схеме «звезда»;
- аналитические витрины и дашборд в Redash;
- автоматизация ETL на Python и запуск задач через Airflow;
- запуск через Docker Compose.

## Используемые технологии

- PostgreSQL
- SQL
- Python
- Psycopg 3
- Apache Airflow 3.4.1
- Redash
- Docker, Docker Compose
- Git

## Слои данных

```text
CSV -> raw -> staging -> dwh -> mart
```

- `raw` — исходные данные из CSV, все столбцы TEXT;
- `staging` — приведение типов и подготовка данных;
- `dwh` — факты и измерения;
- `mart` — витрины для аналитики.

## Модель данных

![Star Schema](images/star_schema.png)

### Fact tables

- `fact_orders` — один заказ: статус, даты, суммы товаров и доставки, оплата, оценка, срок доставки и опоздание;
- `fact_order_items` — одна позиция заказа.

### Dimension tables

- `dim_customers`
- `dim_products` — с английским названием категории;
- `dim_sellers`
- `dim_date` — календарь.

*Покупатель — `customer_unique_id`, потому что `customer_id` в Olist свой у каждого заказа.*

*Товары, платежи и отзывы агрегируются до соединения с заказами, чтобы суммы не задваивались.*

## Проверка качества данных

В `sql/4_quality_check.sql` проверяются:

- дубликаты и NULL;
- некорректные даты;
- отрицательные суммы и значения;
- заказы без товаров;
- нарушения ссылочной целостности;
- некорректные платежи и оценки.

Дополнительно проверяется совпадение количества заказов и выручки между слоями, а также витрин с DWH.

Эти проверки помогают найти проблемы в данных. В Airflow задача `check_staging` останавливает сборку витрин, если таблица заказов пуста или в `order_id` есть NULL либо дубликаты.

## Витрины

| Витрина | Одна строка | Назначение |
|---|---|---|
| `daily_sales` | день | динамика продаж |
| `daily_category_sales` | день × категория | продажи по категориям |

*Обе витрины — materialized views.*

## Дашборд

Запросы [дашборда Redash](dashboard/dashboard_queries.sql) используют две витрины, которые создаёт ETL. Выбери для переменной `period` тип **Date Range** и настрой её для каждого запроса.

- KPI за период — заказы, выручка, средний чек, доля задержек и средняя оценка.
- Динамика заказов, выручки и среднего чека по месяцам.
- Средняя дневная выручка по дням недели.
- Топ-10 категорий по выручке от товаров.

## Оптимизация SQL

В [разборе недельного отчёта](benchmarks/README.md) один запрос с `JOIN` проверяется через `EXPLAIN (ANALYZE, BUFFERS)` до и после индекса на дату покупки. SQL сравнивает строки результатов. В замере на PostgreSQL 16.15 индекс сократил число обращений к общему кешу на 26,9%, а медиана времени выросла с 11,664 до 13,090 мс. [Планы выполнения](benchmarks/weekly_sales_plans.txt).

## ETL pipeline

[DAG `olist_etl`](airflow/dags/olist_etl.py) запускает шаги ETL по очереди. DWH и витрины собираются в одной транзакции.

Без Airflow шаги запускает `scripts/run_pipeline.py`.

1. `load_data.py` загружает CSV в RAW через COPY;
2. `3_staging.sql` преобразует данные;
3. `4_quality_check.sql` выполняет проверки;
4. `5_dwh.sql` создаёт факты и измерения;
5. `6_mart.sql` создаёт витрины.

## Docker

В Docker Compose два сервиса:

- `db` — PostgreSQL 16;
- `pipeline` — Python с ETL-скриптами.

При первом запуске PostgreSQL создаёт базу и RAW-таблицы. Данные сохраняются в Docker volume.

## Структура проекта

```text
olist_dwh/
├── airflow/
│   └── dags/olist_etl.py
├── benchmarks/
│   ├── README.md
│   └── weekly_sales_purchase_date.sql
├── data/
├── dashboard/
│   └── dashboard_queries.sql
├── images/
│   └── star_schema.png
├── notebooks/
├── scripts/
│   ├── load_data.py
│   └── run_pipeline.py
├── sql/
│   ├── 1_create_database.sql
│   ├── 2_raw.sql
│   ├── 3_staging.sql
│   ├── 4_quality_check.sql
│   ├── 5_dwh.sql
│   └── 6_mart.sql
├── Dockerfile
├── docker-compose.yml
├── requirements.txt
├── requirements-docker.txt
├── .gitignore
└── README.md
```

## Как запустить с Airflow

Инструкция для Docker Desktop на macOS и уже инициализированного стенда Airflow 3.4.1. Папки `olist_dwh` и `olist-airflow-lab` должны находиться рядом. В `olist_dwh/.env` нужны `POSTGRES_DB`, `POSTGRES_USER` и `POSTGRES_PASSWORD`.

Из корня `olist_dwh`:

```bash
docker compose up -d db
docker compose ps db
cd ../olist-airflow-lab
docker compose -f docker-compose.yaml \
  -f ../olist_dwh/airflow/docker-compose.olist.yaml up -d --build
```

В [Airflow](http://localhost:8080/dags) запусти `olist_etl` вручную. У всех четырёх задач должен появиться статус `success`. В логе `check_staging` для исходного CSV ожидается по 99 441 заказу, непустому ID и уникальному ID. Оба способа пересобирают одни и те же таблицы. Запускай их по одному.

## Как запустить без Airflow

1. Клонировать репозиторий.
2. Создать файл `.env` и указать параметры подключения к PostgreSQL.
3. Из корневой папки проекта выполнить:

```bash
docker compose up --build
```

После запуска базы ETL стартует автоматически. Код `0` у сервиса `pipeline` означает, что загрузка завершилась успешно.

Остановить контейнеры:

```bash
docker compose down
```
