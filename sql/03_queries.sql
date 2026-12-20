\pset pager off
\encoding UTF8

-- топ-5 блюд по выручке и их доля в общей выручке
-- одинаковые блюда разных ресторанов суммируются, рейтинг идёт по названию блюда
WITH delivered_lines AS (
    SELECT mi.name AS item,
           c.name AS category,
           oi.quantity * oi.unit_price
               * (1 - oi.discount_percent / 100.0) AS line_revenue
    FROM orders o
    JOIN order_item oi ON oi.order_id = o.order_id
    JOIN menu_item mi ON mi.item_id = oi.item_id
    JOIN category c ON c.category_id = mi.category_id
    WHERE o.status = 'delivered'
),
item_revenue AS (
    SELECT item, category, sum(line_revenue) AS revenue
    FROM delivered_lines
    GROUP BY item, category
),
revenue_total AS (
    SELECT sum(revenue) AS total_revenue
    FROM item_revenue
)
SELECT ir.item,
       ir.category,
       round(ir.revenue, 2) AS revenue,
       round(100 * ir.revenue / rt.total_revenue, 2) AS share_percent
FROM item_revenue ir
CROSS JOIN revenue_total rt
ORDER BY ir.revenue DESC, ir.item
LIMIT 5;

-- сводка по клиентам, которые сделали не меньше 10 заказов
-- inner join связывает клиента с заказами и ресторанами, left join - с оплатой и отзывом
SELECT cu.customer_id,
       cu.full_name,
       count(*) AS orders_total,
       count(*) FILTER (WHERE o.status = 'delivered') AS delivered_orders,
       count(*) FILTER (WHERE o.status = 'cancelled') AS cancelled_orders,
       count(DISTINCT rs.restaurant_id) AS restaurants_tried,
       round(coalesce(sum(p.amount) FILTER (WHERE p.status = 'paid'), 0), 2)
           AS paid_total,
       count(r.review_id) AS reviews_total,
       round(avg(r.rating), 2) AS avg_rating
FROM customer cu
JOIN orders o ON o.customer_id = cu.customer_id
JOIN restaurant rs ON rs.restaurant_id = o.restaurant_id
LEFT JOIN payment p ON p.order_id = o.order_id
LEFT JOIN review r ON r.order_id = o.order_id
GROUP BY cu.customer_id, cu.full_name
HAVING count(*) >= 10
ORDER BY paid_total DESC
LIMIT 15;

-- выручка категорий по месяцам и место в месяце, динамика к прошлому месяцу и накопленный итог
-- rank, lag и sum over работают по разным окнам
WITH monthly_category AS (
    SELECT date_trunc('month', o.created_at)::date AS month,
           c.name AS category,
           sum(oi.quantity * oi.unit_price
               * (1 - oi.discount_percent / 100.0)) AS revenue
    FROM orders o
    JOIN order_item oi ON oi.order_id = o.order_id
    JOIN menu_item mi ON mi.item_id = oi.item_id
    JOIN category c ON c.category_id = mi.category_id
    WHERE o.status = 'delivered'
    GROUP BY 1, 2
)
SELECT month,
       category,
       round(revenue, 2) AS revenue,
       rank() OVER (PARTITION BY month ORDER BY revenue DESC) AS rank_in_month,
       round(lag(revenue) OVER w, 2) AS prev_month_revenue,
       round(100 * (revenue - lag(revenue) OVER w)
             / nullif(lag(revenue) OVER w, 0), 1) AS growth_percent,
       round(sum(revenue) OVER w, 2) AS running_total
FROM monthly_category
WINDOW w AS (PARTITION BY category ORDER BY month)
ORDER BY month DESC, rank_in_month
LIMIT 16;
