\pset pager off
\encoding UTF8

SELECT o.customer_id AS top_customer
FROM orders o
GROUP BY o.customer_id
ORDER BY count(*) DESC
LIMIT 1
\gset

-- повторный запуск не должен зависеть от индексов прошлого прогона
DROP INDEX IF EXISTS orders_status_created_idx;
DROP INDEX IF EXISTS orders_customer_created_idx;
DROP INDEX IF EXISTS order_item_order_id_idx;
DROP INDEX IF EXISTS order_item_item_id_idx;
DROP INDEX IF EXISTS menu_item_category_id_idx;

\echo 'Планы до индексов'
EXPLAIN (ANALYZE, BUFFERS)
WITH recent AS (
    SELECT o.order_id, o.created_at
    FROM orders o
    WHERE o.status = 'delivered'
      AND o.created_at >= '2026-11-01'
      AND o.created_at < '2026-12-01'
)
SELECT c.name AS category,
       date_trunc('month', r.created_at)::date AS month,
       round(sum(oi.quantity * oi.unit_price * (1 - oi.discount_percent / 100.0)), 2) AS revenue
FROM recent r
JOIN order_item oi ON oi.order_id = r.order_id
JOIN menu_item mi ON mi.item_id = oi.item_id
JOIN category c ON c.category_id = mi.category_id
GROUP BY c.name, date_trunc('month', r.created_at)
ORDER BY revenue DESC;

EXPLAIN (ANALYZE, BUFFERS)
SELECT cu.customer_id, cu.full_name,
       count(*) AS orders_total,
       round(coalesce(sum(p.amount) FILTER (WHERE p.status = 'paid'), 0), 2) AS paid_total,
       count(r.review_id) AS reviews_total,
       round(avg(r.rating), 2) AS avg_rating
FROM customer cu
JOIN orders o ON o.customer_id = cu.customer_id
JOIN restaurant rs ON rs.restaurant_id = o.restaurant_id
LEFT JOIN payment p ON p.order_id = o.order_id
LEFT JOIN review r ON r.order_id = o.order_id
WHERE cu.customer_id = :top_customer
GROUP BY cu.customer_id, cu.full_name;

\echo 'Создание индексов'
\ir 04_indexes.sql

\echo 'Планы после индексов'
EXPLAIN (ANALYZE, BUFFERS)
WITH recent AS (
    SELECT o.order_id, o.created_at
    FROM orders o
    WHERE o.status = 'delivered'
      AND o.created_at >= '2026-11-01'
      AND o.created_at < '2026-12-01'
)
SELECT c.name AS category,
       date_trunc('month', r.created_at)::date AS month,
       round(sum(oi.quantity * oi.unit_price * (1 - oi.discount_percent / 100.0)), 2) AS revenue
FROM recent r
JOIN order_item oi ON oi.order_id = r.order_id
JOIN menu_item mi ON mi.item_id = oi.item_id
JOIN category c ON c.category_id = mi.category_id
GROUP BY c.name, date_trunc('month', r.created_at)
ORDER BY revenue DESC;

EXPLAIN (ANALYZE, BUFFERS)
SELECT cu.customer_id, cu.full_name,
       count(*) AS orders_total,
       round(coalesce(sum(p.amount) FILTER (WHERE p.status = 'paid'), 0), 2) AS paid_total,
       count(r.review_id) AS reviews_total,
       round(avg(r.rating), 2) AS avg_rating
FROM customer cu
JOIN orders o ON o.customer_id = cu.customer_id
JOIN restaurant rs ON rs.restaurant_id = o.restaurant_id
LEFT JOIN payment p ON p.order_id = o.order_id
LEFT JOIN review r ON r.order_id = o.order_id
WHERE cu.customer_id = :top_customer
GROUP BY cu.customer_id, cu.full_name;
