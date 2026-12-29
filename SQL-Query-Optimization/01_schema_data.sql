-- PostgreSQL 17 | 01 of 04 | Use a fresh training database for this small e-commerce study.
-- Load once. Run 02 to 04 in the same session, with no concurrent data changes.
BEGIN;
CREATE SCHEMA shop;

CREATE TABLE shop.customers (
    customer_id INTEGER PRIMARY KEY,
    customer_name TEXT NOT NULL,
    city TEXT NOT NULL
);

CREATE TABLE shop.products (
    product_id INTEGER PRIMARY KEY,
    product_name TEXT NOT NULL UNIQUE,
    list_price NUMERIC(10, 2) NOT NULL CHECK (list_price > 0)
);

CREATE TABLE shop.orders (
    order_id INTEGER PRIMARY KEY,
    customer_id INTEGER NOT NULL REFERENCES shop.customers,
    ordered_at TIMESTAMP NOT NULL,
    status TEXT NOT NULL CHECK (status IN ('completed', 'pending', 'cancelled'))
);

CREATE TABLE shop.order_items (
    order_id INTEGER REFERENCES shop.orders,
    product_id INTEGER REFERENCES shop.products,
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    unit_price NUMERIC(10, 2) NOT NULL CHECK (unit_price > 0),
    PRIMARY KEY (order_id, product_id)
);

INSERT INTO shop.customers (customer_id, customer_name, city)
SELECT n, 'Customer ' || n,
       (ARRAY['Dhaka', 'Chattogram', 'Khulna', 'Sylhet', 'Rajshahi'])[1 + n % 5]
FROM GENERATE_SERIES(1, 300) AS g(n);

INSERT INTO shop.products (product_id, product_name, list_price)
SELECT n, 'Item ' || n, 40 + (n * 83) % 1200
FROM GENERATE_SERIES(1, 80) AS g(n);

-- Dhaka local timestamps. Two orders share each time slot, so ID breaks pagination ties.
INSERT INTO shop.orders (order_id, customer_id, ordered_at, status)
SELECT n,
       CASE WHEN n % 4 = 0 THEN 1 + (n / 4) % 15 ELSE 1 + (n * 37 + n / 17) % 300 END,
       TIMESTAMP '2025-01-01 00:00' + ((n - 1) / 2) * INTERVAL '3 hours',
       CASE WHEN n % 41 = 0 THEN 'pending'
            WHEN n % 11 = 0 THEN 'cancelled'
            ELSE 'completed' END
FROM GENERATE_SERIES(1, 5000) AS g(n);

-- Distinct offsets guarantee two different products per order.
INSERT INTO shop.order_items (order_id, product_id, quantity, unit_price)
SELECT o.order_id, p.product_id, 1 + (o.order_id + x.step) % 3, p.list_price
FROM shop.orders AS o
CROSS JOIN (VALUES (0), (19)) AS x(step)
JOIN shop.products AS p ON p.product_id = 1 + (o.order_id * 13 + x.step) % 80;
COMMIT;

ANALYZE shop.customers;
ANALYZE shop.products;
ANALYZE shop.orders;
ANALYZE shop.order_items;
