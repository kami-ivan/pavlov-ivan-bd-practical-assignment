DROP TABLE IF EXISTS order_item, review, payment, orders, promo_code,
    menu_item, category, courier, restaurant, customer_address, customer CASCADE;

CREATE TABLE customer (
    customer_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name   TEXT NOT NULL CHECK (length(btrim(full_name)) > 0),
    email       TEXT NOT NULL UNIQUE CHECK (email LIKE '%_@_%._%'),
    phone       TEXT NOT NULL UNIQUE CHECK (phone ~ '^\+7[0-9]{10}$'),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE customer_address (
    address_id  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id BIGINT NOT NULL REFERENCES customer (customer_id) ON DELETE CASCADE,
    city        TEXT NOT NULL CHECK (length(btrim(city)) > 0),
    street      TEXT NOT NULL CHECK (length(btrim(street)) > 0),
    building    TEXT NOT NULL CHECK (length(btrim(building)) > 0),
    apartment   TEXT NOT NULL DEFAULT '',
    is_default  BOOLEAN NOT NULL DEFAULT false,
    UNIQUE (customer_id, city, street, building, apartment)
);

CREATE TABLE restaurant (
    restaurant_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name          TEXT NOT NULL UNIQUE CHECK (length(btrim(name)) > 0),
    city          TEXT NOT NULL CHECK (length(btrim(city)) > 0)
);

CREATE TABLE category (
    category_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        TEXT NOT NULL UNIQUE CHECK (length(btrim(name)) > 0)
);

CREATE TABLE menu_item (
    item_id      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    restaurant_id BIGINT NOT NULL
        REFERENCES restaurant (restaurant_id) ON DELETE RESTRICT,
    category_id  BIGINT NOT NULL REFERENCES category (category_id) ON DELETE RESTRICT,
    name         TEXT NOT NULL CHECK (length(btrim(name)) > 0),
    price        NUMERIC(12, 2) NOT NULL CHECK (price > 0),
    is_available BOOLEAN NOT NULL DEFAULT true,
    UNIQUE (restaurant_id, name)
);

CREATE TABLE courier (
    courier_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name  TEXT NOT NULL CHECK (length(btrim(full_name)) > 0),
    phone      TEXT NOT NULL UNIQUE CHECK (phone ~ '^\+7[0-9]{10}$'),
    vehicle    TEXT NOT NULL CHECK (vehicle IN ('foot', 'bike', 'car')),
    status     TEXT NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'vacation', 'fired')),
    hired_at   DATE NOT NULL
);

CREATE TABLE promo_code (
    promo_id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code             TEXT NOT NULL UNIQUE CHECK (code ~ '^[A-Z0-9_-]{3,20}$'),
    discount_percent NUMERIC(5, 2) NOT NULL CHECK (discount_percent BETWEEN 0 AND 100),
    valid_from       DATE NOT NULL,
    valid_to         DATE NOT NULL,
    max_uses         INTEGER NOT NULL CHECK (max_uses > 0),
    CHECK (valid_to > valid_from)
);

CREATE TABLE orders (
    order_id      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_number  TEXT NOT NULL UNIQUE CHECK (order_number ~ '^ORD-[0-9]{6}$'),
    customer_id   BIGINT NOT NULL
        REFERENCES customer (customer_id) ON DELETE RESTRICT,
    address_id    BIGINT NOT NULL
        REFERENCES customer_address (address_id) ON DELETE RESTRICT,
    restaurant_id BIGINT NOT NULL
        REFERENCES restaurant (restaurant_id) ON DELETE RESTRICT,
    courier_id    BIGINT REFERENCES courier (courier_id) ON DELETE SET NULL,
    promo_id      BIGINT REFERENCES promo_code (promo_id) ON DELETE SET NULL,
    status        TEXT NOT NULL
        CHECK (status IN ('created', 'paid', 'preparing', 'delivering',
                          'delivered', 'cancelled')),
    delivery_fee  NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (delivery_fee >= 0),
    created_at    TIMESTAMPTZ NOT NULL,
    delivered_at  TIMESTAMPTZ,
    CHECK (delivered_at IS NULL OR delivered_at >= created_at),
    CHECK (status <> 'delivered' OR delivered_at IS NOT NULL),
    CHECK (delivered_at IS NULL OR status = 'delivered')
);

CREATE TABLE order_item (
    order_item_id    BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id         BIGINT NOT NULL
        REFERENCES orders (order_id) ON DELETE CASCADE,
    item_id          BIGINT NOT NULL
        REFERENCES menu_item (item_id) ON DELETE RESTRICT,
    quantity         INTEGER NOT NULL CHECK (quantity BETWEEN 1 AND 50),
    unit_price       NUMERIC(12, 2) NOT NULL CHECK (unit_price > 0),
    discount_percent NUMERIC(5, 2) NOT NULL DEFAULT 0
        CHECK (discount_percent BETWEEN 0 AND 100),
    line_amount      NUMERIC(12, 2) GENERATED ALWAYS AS
        (round(quantity * unit_price * (1 - discount_percent / 100.0), 2)) STORED,
    UNIQUE (order_id, item_id)
);

CREATE TABLE payment (
    payment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id   BIGINT NOT NULL UNIQUE REFERENCES orders (order_id) ON DELETE CASCADE,
    method     TEXT NOT NULL CHECK (method IN ('card', 'cash', 'online')),
    amount     NUMERIC(12, 2) NOT NULL CHECK (amount > 0),
    status     TEXT NOT NULL CHECK (status IN ('pending', 'paid', 'refunded')),
    paid_at    TIMESTAMPTZ,
    CHECK (status <> 'paid' OR paid_at IS NOT NULL)
);

CREATE TABLE review (
    review_id  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id   BIGINT NOT NULL UNIQUE REFERENCES orders (order_id) ON DELETE CASCADE,
    rating     SMALLINT NOT NULL CHECK (rating BETWEEN 1 AND 5),
    comment    TEXT CHECK (comment IS NULL OR length(comment) <= 2000),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
