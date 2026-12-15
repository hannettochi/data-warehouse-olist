\set ON_ERROR_STOP on

BEGIN;

SELECT version();

CREATE TEMP VIEW weekly_sales_benchmark AS
SELECT
    orders.purchase_date,
    SUM(items.price) AS revenue
FROM dwh.fact_orders AS orders
JOIN dwh.fact_order_items AS items
    ON items.order_id = orders.order_id
WHERE orders.purchase_date >= DATE '2018-03-01'
  AND orders.purchase_date < DATE '2018-03-08'
  AND orders.order_status NOT IN ('canceled', 'unavailable')
GROUP BY orders.purchase_date;

-- Сохраняем результат и прогреваем запрос перед серией замеров.
CREATE TEMP TABLE weekly_sales_before AS
SELECT * FROM weekly_sales_benchmark;

\echo === До создания индекса ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM weekly_sales_benchmark ORDER BY purchase_date;
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM weekly_sales_benchmark ORDER BY purchase_date;
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM weekly_sales_benchmark ORDER BY purchase_date;

CREATE INDEX weekly_sales_benchmark_purchase_date_idx
    ON dwh.fact_orders (purchase_date);

CREATE TEMP TABLE weekly_sales_after AS
SELECT * FROM weekly_sales_benchmark;

\echo === После создания индекса ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM weekly_sales_benchmark ORDER BY purchase_date;
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM weekly_sales_benchmark ORDER BY purchase_date;
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM weekly_sales_benchmark ORDER BY purchase_date;

-- EXCEPT ALL сравнивает значение и кратность каждой строки.
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM weekly_sales_before) THEN
        RAISE EXCEPTION 'За выбранную неделю нет продаж. Проверьте загрузку DWH.';
    END IF;

    IF EXISTS (
        (SELECT * FROM weekly_sales_before EXCEPT ALL SELECT * FROM weekly_sales_after)
        UNION ALL
        (SELECT * FROM weekly_sales_after EXCEPT ALL SELECT * FROM weekly_sales_before)
    ) THEN
        RAISE EXCEPTION 'Результаты до и после индекса различаются.';
    END IF;
END $$;

\echo === Результаты совпали ===
SELECT * FROM weekly_sales_after ORDER BY purchase_date;

-- Откатываем экспериментальный индекс, представление и временные таблицы.
ROLLBACK;
