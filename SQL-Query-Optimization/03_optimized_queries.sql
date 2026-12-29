-- PostgreSQL 17 | 03 of 04 | Same session and unchanged rows as 02. Run once.
-- Index-only changes reuse the exact baseline view. Replace only the three rewritten queries.
-- 1. Match the customer and sort keys. INCLUDE can avoid heap reads on all-visible pages.
CREATE INDEX orders_customer_recent ON shop.orders (customer_id, ordered_at DESC, order_id DESC)
    INCLUDE (status);
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM customer_history;

-- 2. The half-open interval includes midnight and excludes the next day.
-- The chronological index also serves the next-page query.
CREATE INDEX orders_chronological ON shop.orders (ordered_at DESC, order_id DESC);
CREATE OR REPLACE TEMP VIEW daily_orders AS
SELECT order_id, ordered_at, customer_id
FROM shop.orders
WHERE ordered_at >= TIMESTAMP '2025-03-10 00:00'
  AND ordered_at <  TIMESTAMP '2025-03-11 00:00';
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM daily_orders;

-- 3. Maintain only pending entries. Completing an order removes it from this index.
CREATE INDEX orders_pending_queue ON shop.orders (ordered_at, order_id)
    WHERE status = 'pending';
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM pending_orders;

-- 4. The item primary key starts with order_id. This index supports product-first lookups.
CREATE INDEX order_items_product ON shop.order_items (product_id);
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM product_sales;

-- 5. In the untouched fixture, descending IDs 5000 through 2001 occupy the first 3,000 rows.
-- A client passes the previous page's last timestamp and ID. Arbitrary jumps need a cursor first.
CREATE OR REPLACE TEMP VIEW order_page AS
SELECT order_id, ordered_at
FROM shop.orders
WHERE (ordered_at, order_id) < (
    SELECT ordered_at, order_id FROM shop.orders WHERE order_id = 2001
)
ORDER BY ordered_at DESC, order_id DESC
LIMIT 25;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM order_page;

-- 6. Aggregate lines to one row per order before joining customers. COUNT(*) now counts orders.
CREATE OR REPLACE TEMP VIEW city_sales AS
WITH order_totals AS (
    SELECT order_id, SUM(quantity * unit_price) AS amount
    FROM shop.order_items
    GROUP BY order_id
)
SELECT c.city, COUNT(*) AS orders, SUM(t.amount) AS revenue
FROM order_totals AS t
JOIN shop.orders AS o USING (order_id)
JOIN shop.customers AS c USING (customer_id)
WHERE o.status = 'completed'
GROUP BY c.city;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM city_sales;
