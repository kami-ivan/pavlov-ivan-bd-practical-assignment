-- отбор доставленных заказов за период: фильтр по статусу и диапазону дат
CREATE INDEX orders_status_created_idx ON orders (status, created_at);

-- история заказов клиента для сводки из запроса 2
CREATE INDEX orders_customer_created_idx ON orders (customer_id, created_at DESC);

-- покрывающий индекс для соединения заказов с позициями: колонки нужны в агрегате
CREATE INDEX order_item_order_id_idx ON order_item (order_id)
    INCLUDE (item_id, quantity, unit_price, discount_percent);

-- обратный поиск: какие заказы содержали конкретную позицию
CREATE INDEX order_item_item_id_idx ON order_item (item_id);

-- группировка меню по категориям в оконном запросе
CREATE INDEX menu_item_category_id_idx ON menu_item (category_id);

ANALYZE orders;
ANALYZE order_item;
ANALYZE menu_item;
