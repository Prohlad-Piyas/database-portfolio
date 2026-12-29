-- PostgreSQL 17 | 02 of 04 | After 01, before secondary indexes. Keep this session open.
-- Ordinary temporary views let the planner see each query. Save the plans from this step for comparison.
-- 1. Latest orders for a returning customer.
CREATE TEMP VIEW customer_history AS
SELECT order_id, ordered_at, status
FROM shop.orders
WHERE customer_id = 7
ORDER BY ordered_at DESC, order_id DESC
LIMIT 15;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM customer_history;

-- 2. Orders placed during one local calendar day.
CREATE TEMP VIEW daily_orders AS
SELECT order_id, ordered_at, customer_id
FROM shop.orders
WHERE ordered_at::DATE = DATE '2025-03-10';
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM daily_orders;

-- 3. The oldest pending orders for dispatch.
CREATE TEMP VIEW pending_orders AS
SELECT order_id, ordered_at, customer_id
FROM shop.orders
WHERE status = 'pending'
ORDER BY ordered_at, order_id
LIMIT 20;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM pending_orders;

-- 4. Units and revenue for one product, excluding incomplete orders.
CREATE TEMP VIEW product_sales AS
SELECT p.product_name, SUM(i.quantity) AS units, SUM(i.quantity * i.unit_price) AS revenue
FROM shop.products AS p
JOIN shop.order_items AS i USING (product_id)
JOIN shop.orders AS o USING (order_id)
WHERE p.product_id = 17 AND o.status = 'completed'
GROUP BY p.product_id;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM product_sales;

-- 5. Fetch the 25 orders following the first 3,000.
CREATE TEMP VIEW order_page AS
SELECT order_id, ordered_at
FROM shop.orders
ORDER BY ordered_at DESC, order_id DESC
OFFSET 3000 LIMIT 25;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM order_page;

-- 6. Count completed orders once per city, despite the item join.
CREATE TEMP VIEW city_sales AS
SELECT c.city, COUNT(DISTINCT o.order_id) AS orders, SUM(i.quantity * i.unit_price) AS revenue
FROM shop.customers AS c
JOIN shop.orders AS o USING (customer_id)
JOIN shop.order_items AS i USING (order_id)
WHERE o.status = 'completed'
GROUP BY c.city;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM city_sales;

-- Tag different result shapes without converting monetary amounts to floating point.
CREATE TEMP VIEW comparison_rows AS
SELECT 'history' AS scenario, TO_JSONB(h) AS result FROM customer_history AS h
UNION ALL SELECT 'day', TO_JSONB(d) FROM daily_orders AS d
UNION ALL SELECT 'pending', TO_JSONB(p) FROM pending_orders AS p
UNION ALL SELECT 'product', TO_JSONB(s) FROM product_sales AS s
UNION ALL SELECT 'page', TO_JSONB(g) FROM order_page AS g
UNION ALL SELECT 'city', TO_JSONB(c) FROM city_sales AS c;

CREATE TEMP TABLE baseline_rows AS SELECT * FROM comparison_rows;
