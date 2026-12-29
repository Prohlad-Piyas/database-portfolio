-- PostgreSQL 17 | 03 of 05 | Business reports after 02. Revenue always uses invoice prices.
-- 1. Which products sold the most units, including ties?
SELECT p.product_name, SUM(i.quantity) AS units,
       RANK() OVER (ORDER BY SUM(i.quantity) DESC) AS sales_rank
FROM retail.products AS p
INNER JOIN retail.sale_items AS i USING (product_id)
GROUP BY p.product_id
ORDER BY sales_rank, p.product_name;

-- 2. Which five products generated the most revenue?
SELECT p.sku, p.product_name, SUM(i.quantity * i.unit_price) AS revenue_bdt
FROM retail.products AS p
JOIN retail.sale_items AS i USING (product_id)
GROUP BY p.product_id
ORDER BY revenue_bdt DESC, p.sku
LIMIT 5;

-- 3. How many invoices and units were sold per month?
SELECT DATE_TRUNC('month', s.sold_on)::DATE AS month_start,
       COUNT(DISTINCT s.invoice_no) AS invoices, SUM(i.quantity) AS units
FROM retail.sales AS s
JOIN retail.sale_items AS i USING (invoice_no)
GROUP BY month_start
ORDER BY month_start;

-- 4. How did monthly revenue change? Skip comparisons across missing months.
WITH monthly AS (
    SELECT DATE_TRUNC('month', s.sold_on)::DATE AS month_start,
           SUM(i.quantity * i.unit_price) AS revenue
    FROM retail.sales AS s
    JOIN retail.sale_items AS i USING (invoice_no)
    GROUP BY month_start
), trends AS (
    SELECT month_start, revenue, LAG(revenue) OVER w AS previous_revenue,
           LAG(month_start) OVER w AS previous_month
    FROM monthly
    WINDOW w AS (ORDER BY month_start)
)
SELECT month_start, revenue,
       CASE WHEN month_start = previous_month + INTERVAL '1 month'
            THEN ROUND(100 * (revenue - previous_revenue) / NULLIF(previous_revenue, 0), 2)
       END AS growth_pct
FROM trends
ORDER BY month_start;

-- 5. Who supplies each low-stock product?
SELECT p.sku, p.stock_on_hand, p.reorder_level, s.supplier_name
FROM retail.products AS p
JOIN retail.suppliers AS s USING (supplier_id)
WHERE p.stock_on_hand <= p.reorder_level
ORDER BY p.stock_on_hand, p.sku;

-- 6. What did customer 1 spend on each visit?
SELECT s.sold_on, s.invoice_no, SUM(i.quantity * i.unit_price) AS paid_bdt,
       ROW_NUMBER() OVER (ORDER BY s.sold_on, s.invoice_no) AS visit
FROM retail.sales AS s
JOIN retail.sale_items AS i USING (invoice_no)
WHERE s.customer_id = 1
GROUP BY s.sold_on, s.invoice_no
ORDER BY visit;

-- 7. Who are the top five customers by total spend?
SELECT c.customer_name, SUM(i.quantity * i.unit_price) AS spend_bdt
FROM retail.customers AS c
JOIN retail.sales AS s USING (customer_id)
JOIN retail.sale_items AS i USING (invoice_no)
GROUP BY c.customer_id
ORDER BY spend_bdt DESC, c.customer_id
LIMIT 5;

-- 8. Which products have never sold?
SELECT p.sku, p.product_name, p.stock_on_hand
FROM retail.products AS p
WHERE NOT EXISTS (
    SELECT 1 FROM retail.sale_items AS i WHERE i.product_id = p.product_id
)
ORDER BY p.sku;

-- 9. What revenue came from each category, including inactive categories?
SELECT c.category_name, COALESCE(SUM(i.quantity * i.unit_price), 0) AS revenue_bdt
FROM retail.categories AS c
LEFT JOIN retail.products AS p USING (category_id)
LEFT JOIN retail.sale_items AS i USING (product_id)
GROUP BY c.category_id
ORDER BY revenue_bdt DESC, c.category_name;

-- 10. What is the cumulative revenue at the end of each trading day?
WITH daily AS (
    SELECT s.sold_on, SUM(i.quantity * i.unit_price) AS revenue
    FROM retail.sales AS s
    JOIN retail.sale_items AS i USING (invoice_no)
    GROUP BY s.sold_on
)
SELECT sold_on, revenue, SUM(revenue) OVER (ORDER BY sold_on) AS running_bdt
FROM daily
ORDER BY sold_on;

-- 11. Which customers have made multiple purchases?
SELECT c.customer_name, COUNT(*) AS visits, MAX(s.sold_on) AS last_purchase
FROM retail.customers AS c
JOIN retail.sales AS s USING (customer_id)
GROUP BY c.customer_id
HAVING COUNT(*) > 1
ORDER BY visits DESC, c.customer_name;

-- 12. Which registered customers have yet to place an order?
SELECT c.customer_name, c.city
FROM retail.customers AS c
LEFT JOIN retail.sales AS s USING (customer_id)
WHERE s.invoice_no IS NULL;

-- 13. What is the current retail value of stock by supplier?
SELECT s.supplier_name, SUM(p.stock_on_hand * p.list_price) AS shelf_value_bdt
FROM retail.suppliers AS s
JOIN retail.products AS p USING (supplier_id)
GROUP BY s.supplier_id
ORDER BY shelf_value_bdt DESC;

-- 14. How did rice stock change after each movement?
SELECT moved_on, COALESCE(invoice_no, receipt_ref) AS document, quantity_change,
       SUM(quantity_change) OVER (ORDER BY moved_on, movement_id) AS balance
FROM retail.stock_movements
WHERE product_id = 1
ORDER BY moved_on, movement_id;

-- 15. Which invoices exceeded the average basket value?
WITH baskets AS (
    SELECT invoice_no, SUM(quantity * unit_price) AS amount
    FROM retail.sale_items
    GROUP BY invoice_no
)
SELECT invoice_no, amount
FROM baskets
WHERE amount > (SELECT AVG(amount) FROM baskets)
ORDER BY amount DESC, invoice_no;

-- 16. Demonstrate a temporary customer correction and removal without retaining any changes.
BEGIN;
INSERT INTO retail.customers (customer_id, customer_name, city)
VALUES (90001, 'Training customer', 'Dhaka');
UPDATE retail.customers SET city = 'Gazipur' WHERE customer_id = 90001;
DELETE FROM retail.customers WHERE customer_id = 90001 RETURNING customer_id, city;
ROLLBACK;
