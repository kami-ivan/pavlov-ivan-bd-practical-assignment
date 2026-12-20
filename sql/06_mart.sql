\pset pager off
\encoding UTF8

DROP SCHEMA IF EXISTS mart CASCADE;
CREATE SCHEMA mart;

CREATE TABLE mart.dim_date (
    date_key      INTEGER PRIMARY KEY,
    full_date     DATE NOT NULL UNIQUE,
    year          SMALLINT NOT NULL,
    quarter       SMALLINT NOT NULL,
    month         SMALLINT NOT NULL,
    month_name    TEXT NOT NULL,
    day_of_month  SMALLINT NOT NULL,
    day_of_week   SMALLINT NOT NULL,
    day_name      TEXT NOT NULL,
    is_weekend    BOOLEAN NOT NULL
);

CREATE TABLE mart.dim_customer (
    customer_key  INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id   BIGINT NOT NULL UNIQUE,
    full_name     TEXT NOT NULL,
    email         TEXT NOT NULL,
    city          TEXT,
    registered_at DATE NOT NULL
);

CREATE TABLE mart.dim_item (
    item_key        INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    item_id         BIGINT NOT NULL UNIQUE,
    item_name       TEXT NOT NULL,
    category_name   TEXT NOT NULL,
    restaurant_name TEXT NOT NULL,
    base_price      NUMERIC(12, 2) NOT NULL
);

CREATE TABLE mart.dim_courier (
    courier_key INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    courier_id  BIGINT NOT NULL UNIQUE,
    full_name   TEXT NOT NULL,
    vehicle     TEXT NOT NULL,
    hired_at    DATE NOT NULL
);

CREATE TABLE mart.fact_sales (
    sale_id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id         BIGINT NOT NULL,
    date_key         INTEGER NOT NULL REFERENCES mart.dim_date (date_key),
    customer_key     INTEGER NOT NULL REFERENCES mart.dim_customer (customer_key),
    item_key         INTEGER NOT NULL REFERENCES mart.dim_item (item_key),
    courier_key      INTEGER REFERENCES mart.dim_courier (courier_key),
    quantity         SMALLINT NOT NULL CHECK (quantity > 0),
    unit_price       NUMERIC(12, 2) NOT NULL CHECK (unit_price > 0),
    discount_amount  NUMERIC(12, 2) NOT NULL CHECK (discount_amount >= 0),
    revenue          NUMERIC(12, 2) NOT NULL CHECK (revenue > 0),
    delivery_minutes INTEGER,
    UNIQUE (order_id, item_key)
);

TRUNCATE mart.fact_sales, mart.dim_courier, mart.dim_item,
         mart.dim_customer, mart.dim_date RESTART IDENTITY CASCADE;

-- измерение даты на весь период данных и запас на будущее
INSERT INTO mart.dim_date
SELECT to_char(d, 'YYYYMMDD')::int,
       d,
       extract(year FROM d)::smallint,
       extract(quarter FROM d)::smallint,
       extract(month FROM d)::smallint,
       (ARRAY['январь', 'февраль', 'март', 'апрель', 'май', 'июнь', 'июль',
              'август', 'сентябрь', 'октябрь', 'ноябрь', 'декабрь'])[extract(month FROM d)::int],
       extract(day FROM d)::smallint,
       extract(isodow FROM d)::smallint,
       (ARRAY['понедельник', 'вторник', 'среда', 'четверг',
              'пятница', 'суббота', 'воскресенье'])[extract(isodow FROM d)::int],
       extract(isodow FROM d) >= 6
FROM generate_series(date '2025-01-01', date '2026-12-31', interval '1 day') AS g(d);

INSERT INTO mart.dim_customer (customer_id, full_name, email, city, registered_at)
SELECT c.customer_id,
       c.full_name,
       c.email,
       (SELECT a.city
        FROM customer_address a
        WHERE a.customer_id = c.customer_id
        ORDER BY a.is_default DESC, a.address_id
        LIMIT 1),
       c.created_at::date
FROM customer c;

INSERT INTO mart.dim_item (item_id, item_name, category_name, restaurant_name, base_price)
SELECT mi.item_id, mi.name, c.name, r.name, mi.price
FROM menu_item mi
JOIN category c ON c.category_id = mi.category_id
JOIN restaurant r ON r.restaurant_id = mi.restaurant_id;

INSERT INTO mart.dim_courier (courier_id, full_name, vehicle, hired_at)
SELECT courier_id, full_name, vehicle, hired_at
FROM courier;

INSERT INTO mart.fact_sales (order_id, date_key, customer_key, item_key, courier_key,
                             quantity, unit_price, discount_amount, revenue, delivery_minutes)
SELECT o.order_id,
       to_char(o.created_at, 'YYYYMMDD')::int,
       dc.customer_key,
       di.item_key,
       dcu.courier_key,
       oi.quantity,
       oi.unit_price,
       round(oi.quantity * oi.unit_price * oi.discount_percent / 100.0, 2),
       oi.line_amount,
       (extract(epoch FROM o.delivered_at - o.created_at) / 60)::int
FROM orders o
JOIN order_item oi ON oi.order_id = o.order_id
JOIN mart.dim_customer dc ON dc.customer_id = o.customer_id
JOIN mart.dim_item di ON di.item_id = oi.item_id
LEFT JOIN mart.dim_courier dcu ON dcu.courier_id = o.courier_id
WHERE o.status = 'delivered';

ANALYZE mart.fact_sales;
ANALYZE mart.dim_date;
ANALYZE mart.dim_item;

-- итоговый агрегат для отчётов: материализованное представление вместо пересчёта факта
CREATE MATERIALIZED VIEW mart.mv_monthly_category AS
SELECT dd.year,
       dd.month,
       di.category_name,
       sum(f.revenue) AS revenue
FROM mart.fact_sales f
JOIN mart.dim_date dd ON dd.date_key = f.date_key
JOIN mart.dim_item di ON di.item_key = f.item_key
GROUP BY dd.year, dd.month, di.category_name;

CREATE UNIQUE INDEX mv_monthly_category_pk
    ON mart.mv_monthly_category (year, month, category_name);

ANALYZE mart.mv_monthly_category;

-- пример запроса по витрине: выручка категорий по месяцам и место в месяце
SELECT dd.year,
       dd.month,
       di.category_name,
       round(sum(f.revenue), 2) AS revenue,
       rank() OVER (PARTITION BY dd.year, dd.month ORDER BY sum(f.revenue) DESC) AS rank_in_month
FROM mart.fact_sales f
JOIN mart.dim_date dd ON dd.date_key = f.date_key
JOIN mart.dim_item di ON di.item_key = f.item_key
GROUP BY dd.year, dd.month, di.category_name
ORDER BY dd.year DESC, dd.month DESC, rank_in_month
LIMIT 16;

-- план запроса к готовому агрегату
EXPLAIN (ANALYZE, BUFFERS)
SELECT year, month, category_name, revenue,
       rank() OVER (PARTITION BY year, month ORDER BY revenue DESC) AS rank_in_month
FROM mart.mv_monthly_category
ORDER BY year DESC, month DESC, rank_in_month;
