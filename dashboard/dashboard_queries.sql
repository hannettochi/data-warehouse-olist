-- KPI за выбранный период
SELECT
    SUM(orders_count) AS orders,
    SUM(revenue) AS revenue,
    ROUND(SUM(revenue) / NULLIF(SUM(orders_count), 0), 2) AS avg_order_value,
    ROUND(100.0 * SUM(delayed_orders) / NULLIF(SUM(delivered_orders), 0), 2) AS delayed_pct,
    ROUND(SUM(review_score_sum)::NUMERIC / NULLIF(SUM(reviewed_orders), 0), 2) AS avg_review_score
FROM mart.daily_sales
WHERE date_day BETWEEN '{{ period.start }}' AND '{{ period.end }}';

-- Продажи по месяцам
SELECT
    month_start AS month,
    SUM(orders_count) AS orders,
    SUM(revenue) AS revenue,
    ROUND(SUM(revenue) / NULLIF(SUM(orders_count), 0), 2) AS avg_order_value
FROM mart.daily_sales
WHERE date_day BETWEEN '{{ period.start }}' AND '{{ period.end }}'
GROUP BY month_start
ORDER BY month_start;

-- Средняя дневная выручка по дням недели
SELECT
    day_of_week,
    ROUND(AVG(revenue), 2) AS avg_daily_revenue
FROM mart.daily_sales
WHERE date_day BETWEEN '{{ period.start }}' AND '{{ period.end }}'
GROUP BY day_of_week
ORDER BY day_of_week;

-- Топ категорий по выручке от товаров
SELECT
    category,
    SUM(item_revenue) AS revenue,
    SUM(items_sold) AS items_sold
FROM mart.daily_category_sales
WHERE date_day BETWEEN '{{ period.start }}' AND '{{ period.end }}'
GROUP BY category
ORDER BY revenue DESC, category
LIMIT 10;
