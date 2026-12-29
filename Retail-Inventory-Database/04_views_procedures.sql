-- PostgreSQL 17 | 04 of 05 | After importing 02, install reporting and posting routines.
-- Post new business through the procedures. Each statement participates in its caller's transaction.
BEGIN;
CREATE VIEW retail.sales_summary AS
SELECT s.invoice_no, s.customer_id, s.sold_on,
       SUM(i.quantity) AS units, SUM(i.quantity * i.unit_price) AS revenue_bdt
FROM retail.sales AS s
JOIN retail.sale_items AS i USING (invoice_no)
GROUP BY s.invoice_no;

CREATE VIEW retail.low_stock AS
SELECT product_id, sku, product_name, stock_on_hand, reorder_level, supplier_id
FROM retail.products
WHERE stock_on_hand <= reorder_level;

CREATE VIEW retail.customer_purchase_summary AS
SELECT c.customer_id, c.customer_name, COUNT(s.invoice_no) AS invoices,
       MAX(s.sold_on) AS last_purchase, COALESCE(SUM(s.revenue_bdt), 0) AS spend_bdt
FROM retail.customers AS c
LEFT JOIN retail.sales_summary AS s USING (customer_id)
GROUP BY c.customer_id;

-- Independent ledger balance for stock checks on a specified date.
CREATE FUNCTION retail.stock_as_of(p_product_id INTEGER, p_day DATE)
RETURNS BIGINT LANGUAGE SQL STABLE STRICT AS $$
    SELECT COALESCE(SUM(quantity_change), 0)
    FROM retail.stock_movements
    WHERE product_id = p_product_id AND moved_on <= p_day;
$$;

-- One trigger keeps the deduction and its audit entry together, even for a multi-line sale.
CREATE FUNCTION retail.record_sale_issue() RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    UPDATE retail.products
    SET stock_on_hand = stock_on_hand - NEW.quantity
    WHERE product_id = NEW.product_id AND stock_on_hand >= NEW.quantity;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Insufficient stock for product %', NEW.product_id USING ERRCODE = 'P1001';
    END IF;

    INSERT INTO retail.stock_movements (product_id, moved_on, quantity_change, invoice_no)
    SELECT NEW.product_id, sold_on, -NEW.quantity, NEW.invoice_no
    FROM retail.sales WHERE invoice_no = NEW.invoice_no;
    RETURN NEW;
END;
$$;

CREATE TRIGGER audit_sale_issue
AFTER INSERT ON retail.sale_items
FOR EACH ROW EXECUTE FUNCTION retail.record_sale_issue();

-- Parallel arrays describe a basket. For example, ARRAY[1,3] and ARRAY[2,1].
CREATE PROCEDURE retail.process_sale(
    p_invoice TEXT, p_customer INTEGER, p_products INTEGER[], p_quantities INTEGER[]
)
LANGUAGE plpgsql AS $$
DECLARE
    line RECORD;
    price NUMERIC(12, 2);
BEGIN
    IF COALESCE(CARDINALITY(p_products), 0) = 0
       OR CARDINALITY(p_products) IS DISTINCT FROM CARDINALITY(p_quantities) THEN
        RAISE EXCEPTION 'Provide one quantity per product' USING ERRCODE = '22023';
    END IF;

    -- A repeated invoice fails before stock changes. Lock baskets in product order.
    INSERT INTO retail.sales (invoice_no, customer_id) VALUES (p_invoice, p_customer);
    FOR line IN
        SELECT product_id, quantity
        FROM UNNEST(p_products, p_quantities) AS basket(product_id, quantity)
        ORDER BY product_id
    LOOP
        SELECT list_price INTO STRICT price
        FROM retail.products WHERE product_id = line.product_id FOR UPDATE;

        INSERT INTO retail.sale_items (invoice_no, product_id, quantity, unit_price)
        VALUES (p_invoice, line.product_id, line.quantity, price);
    END LOOP;
END;
$$;

CREATE PROCEDURE retail.replenish_stock(p_receipt TEXT, p_product INTEGER, p_units INTEGER)
LANGUAGE plpgsql AS $$
BEGIN
    IF p_units IS NULL OR p_units <= 0 THEN
        RAISE EXCEPTION 'Receipt quantity must be positive' USING ERRCODE = '22023';
    END IF;

    -- The unique receipt reference protects retries before the balance changes.
    INSERT INTO retail.stock_movements (product_id, quantity_change, receipt_ref)
    VALUES (p_product, p_units, p_receipt);
    UPDATE retail.products SET stock_on_hand = stock_on_hand + p_units
    WHERE product_id = p_product;
END;
$$;
COMMIT;
