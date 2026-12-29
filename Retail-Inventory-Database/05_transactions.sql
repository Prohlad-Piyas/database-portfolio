-- PostgreSQL 17 | 05 of 05 | Run on the original sample after 04, with no other writers.
-- Expected errors are caught by SQLSTATE. Test invoices and receipts are rolled back.
BEGIN;
SAVEPOINT before_delivery;
CALL retail.replenish_stock('TEST-DELIVERY', 1, 3);
DO $$
BEGIN
    IF (SELECT stock_on_hand FROM retail.products WHERE product_id = 1) IS DISTINCT FROM 7 THEN
        RAISE EXCEPTION 'Expected four rice packs plus three received';
    END IF;
END;
$$;
ROLLBACK TO SAVEPOINT before_delivery;
RELEASE SAVEPOINT before_delivery;
COMMIT;

BEGIN;
CALL retail.process_sale('TEST-1', 1, ARRAY[3, 1], ARRAY[1, 2]);
UPDATE retail.products SET list_price = 500 WHERE product_id = 1;

DO $$
BEGIN
    IF (SELECT revenue_bdt FROM retail.sales_summary WHERE invoice_no = 'TEST-1')
       IS DISTINCT FROM 1035.00 THEN
        RAISE EXCEPTION 'Invoice changed after repricing';
    END IF;

    BEGIN
        CALL retail.process_sale('TEST-1', 1, ARRAY[1], ARRAY[1]);
        RAISE EXCEPTION 'Duplicate invoice accepted';
    EXCEPTION WHEN unique_violation THEN
        NULL;
    END;

    -- The first line can be filled. Failure of the second must undo the entire invoice.
    BEGIN
        CALL retail.process_sale('TEST-2', 1, ARRAY[1, 3], ARRAY[1, 999]);
        RAISE EXCEPTION 'Overselling accepted';
    EXCEPTION WHEN SQLSTATE 'P1001' THEN
        NULL;
    END;

    IF EXISTS (SELECT 1 FROM retail.sales WHERE invoice_no = 'TEST-2')
       OR (SELECT stock_on_hand FROM retail.products WHERE product_id = 1) IS DISTINCT FROM 2
       OR (SELECT stock_on_hand FROM retail.products WHERE product_id = 3) IS DISTINCT FROM 3
       OR (SELECT COUNT(*) FROM retail.stock_movements WHERE invoice_no = 'TEST-1') <> 2 THEN
        RAISE EXCEPTION 'Unexpected partial or duplicate deduction';
    END IF;

    BEGIN
        UPDATE retail.products SET stock_on_hand = -1 WHERE product_id = 1;
        RAISE EXCEPTION 'Negative balance accepted';
    EXCEPTION WHEN check_violation THEN
        NULL;
    END;
END;
$$;
ROLLBACK;

-- Check independent balances and the one-to-one relationship between items and issues.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM retail.products
        WHERE stock_on_hand <> retail.stock_as_of(product_id, DATE 'infinity')
    ) OR EXISTS (
        SELECT 1 FROM retail.sale_items AS i
        LEFT JOIN retail.stock_movements AS m USING (invoice_no, product_id)
        WHERE m.quantity_change IS DISTINCT FROM -i.quantity
    ) THEN
        RAISE EXCEPTION 'Stock reconciliation failed';
    END IF;

    IF (SELECT SUM(spend_bdt) FROM retail.customer_purchase_summary)
       IS DISTINCT FROM (SELECT SUM(quantity * unit_price) FROM retail.sale_items)
       OR EXISTS (SELECT 1 FROM retail.sales WHERE invoice_no = 'TEST-1')
       OR (SELECT list_price FROM retail.products WHERE product_id = 1) IS DISTINCT FROM 425.00 THEN
        RAISE EXCEPTION 'Revenue or rollback mismatch';
    END IF;
END;
$$;
