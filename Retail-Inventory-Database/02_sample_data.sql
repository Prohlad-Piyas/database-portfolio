-- PostgreSQL 17 | 02 of 05 | Load a historical snapshot once after 01, before installing 04.
-- The opening receipts and completed invoices determine the initial balance of each SKU.
BEGIN;
INSERT INTO retail.categories (category_id, category_name) VALUES
    (1, 'Grains and pulses'), (2, 'Cooking essentials'), (3, 'Tea and snacks'), (4, 'Household');

INSERT INTO retail.suppliers (supplier_id, supplier_name, city) VALUES
    (1, 'Padma Grain Traders', 'Kushtia'),
    (2, 'Meghna Wholesale', 'Narayanganj'),
    (3, 'Surma Consumer Goods', 'Sylhet');

INSERT INTO retail.customers (customer_id, customer_name, city) VALUES
    (1, 'Nusrat Jahan', 'Dhaka'), (2, 'Tanvir Ahmed', 'Gazipur'),
    (3, 'Farhana Akter', 'Dhaka'), (4, 'Arif Hossain', 'Narayanganj'),
    (5, 'Sadia Rahman', 'Dhaka'), (6, 'Imran Kabir', 'Gazipur'),
    (7, 'Rumana Islam', 'Dhaka'), (8, 'Faisal Karim', 'Dhaka');

INSERT INTO retail.products
    (product_id, sku, product_name, category_id, supplier_id, list_price, reorder_level)
VALUES
    (1, 'RICE-5', 'Miniket rice 5 kg', 1, 1, 425.00, 5),
    (2, 'DAL-1', 'Masoor dal 1 kg', 1, 1, 145.00, 4),
    (3, 'OIL-1', 'Soybean oil 1 L', 2, 2, 185.00, 5),
    (4, 'SALT-1', 'Iodised salt 1 kg', 2, 2, 42.00, 3),
    (5, 'TEA-200', 'Sylhet black tea 200 g', 3, 3, 135.00, 3),
    (6, 'BIS-100', 'Butter biscuits 100 g', 3, 3, 35.00, 5),
    (7, 'SOAP-125', 'Bath soap 125 g', 4, 3, 65.00, 4),
    (8, 'DET-500', 'Laundry powder 500 g', 4, 3, 92.50, 3),
    (9, 'ATTA-2', 'Whole wheat atta 2 kg', 1, 1, 130.00, 3),
    (10, 'CUMIN-50', 'Ground cumin 50 g', 2, 2, 85.00, 2);

INSERT INTO retail.stock_movements (product_id, moved_on, quantity_change, receipt_ref)
SELECT product_id, DATE '2025-12-31', units, 'OPEN-' || product_id
FROM (VALUES (1, 12), (2, 15), (3, 11), (4, 9), (5, 9),
             (6, 15), (7, 12), (8, 10), (9, 9), (10, 5)) AS opening(product_id, units);

INSERT INTO retail.sales (invoice_no, customer_id, sold_on) VALUES
    ('S-101', 1, '2026-01-05'), ('S-102', 2, '2026-01-13'), ('S-103', 3, '2026-01-24'),
    ('S-104', 4, '2026-02-03'), ('S-105', 1, '2026-02-11'), ('S-106', 5, '2026-02-22'),
    ('S-107', 6, '2026-03-02'), ('S-108', 3, '2026-03-15'), ('S-109', 7, '2026-03-15'),
    ('S-110', 2, '2026-04-04'), ('S-111', 1, '2026-04-18');

-- Earlier invoices intentionally use previous rice and oil prices.
INSERT INTO retail.sale_items (invoice_no, product_id, quantity, unit_price) VALUES
    ('S-101', 1, 2, 410), ('S-101', 2, 1, 145),
    ('S-102', 5, 2, 135), ('S-102', 6, 4, 35),
    ('S-103', 3, 2, 178), ('S-103', 4, 1, 42),
    ('S-104', 7, 3, 65),  ('S-104', 8, 2, 92.50),
    ('S-105', 1, 2, 410), ('S-105', 3, 2, 178),
    ('S-106', 9, 2, 130),
    ('S-107', 6, 4, 35),  ('S-107', 5, 2, 135),
    ('S-108', 1, 2, 425), ('S-108', 2, 3, 145),
    ('S-109', 3, 3, 185),
    ('S-110', 5, 2, 135), ('S-110', 6, 3, 35),
    ('S-111', 1, 2, 425), ('S-111', 7, 2, 65);

INSERT INTO retail.stock_movements (product_id, moved_on, quantity_change, invoice_no)
SELECT i.product_id, s.sold_on, -i.quantity, s.invoice_no
FROM retail.sales AS s
JOIN retail.sale_items AS i USING (invoice_no)
ORDER BY s.sold_on, s.invoice_no, i.product_id;

UPDATE retail.products AS p
SET stock_on_hand = b.units
FROM (
    SELECT product_id, SUM(quantity_change) AS units
    FROM retail.stock_movements
    GROUP BY product_id
) AS b
WHERE p.product_id = b.product_id;
COMMIT;
