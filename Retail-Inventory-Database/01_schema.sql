-- PostgreSQL 17 | 01 of 05 | Create the retail model in a fresh database.
-- One outlet, one primary supplier per product. Prices are BDT per whole unit.
BEGIN;
CREATE SCHEMA retail;

CREATE TABLE retail.categories (
    category_id INTEGER PRIMARY KEY,
    category_name TEXT NOT NULL UNIQUE
);

CREATE TABLE retail.suppliers (
    supplier_id INTEGER PRIMARY KEY,
    supplier_name TEXT NOT NULL UNIQUE,
    city TEXT NOT NULL
);

CREATE TABLE retail.customers (
    customer_id INTEGER PRIMARY KEY,
    customer_name TEXT NOT NULL,
    city TEXT NOT NULL
);

CREATE TABLE retail.products (
    product_id INTEGER PRIMARY KEY,
    sku TEXT NOT NULL UNIQUE,
    product_name TEXT NOT NULL,
    category_id INTEGER NOT NULL REFERENCES retail.categories,
    supplier_id INTEGER NOT NULL REFERENCES retail.suppliers,
    list_price NUMERIC(12, 2) NOT NULL CHECK (list_price > 0 AND list_price < 'Infinity'::NUMERIC),
    stock_on_hand INTEGER NOT NULL DEFAULT 0 CHECK (stock_on_hand >= 0),
    reorder_level INTEGER NOT NULL DEFAULT 5 CHECK (reorder_level >= 0)
);

-- The external invoice number doubles as the retry key for a complete sale.
CREATE TABLE retail.sales (
    invoice_no TEXT PRIMARY KEY CHECK (invoice_no ~ '^[A-Z0-9-]+$'),
    customer_id INTEGER NOT NULL REFERENCES retail.customers,
    sold_on DATE NOT NULL DEFAULT (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Dhaka')::DATE
);

CREATE TABLE retail.sale_items (
    invoice_no TEXT REFERENCES retail.sales,
    product_id INTEGER REFERENCES retail.products,
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    unit_price NUMERIC(12, 2) NOT NULL CHECK (unit_price > 0 AND unit_price < 'Infinity'::NUMERIC),
    PRIMARY KEY (invoice_no, product_id)
);

-- A receipt reference identifies one delivery line. Each sale line has at most one issue.
CREATE TABLE retail.stock_movements (
    movement_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id INTEGER NOT NULL REFERENCES retail.products,
    moved_on DATE NOT NULL DEFAULT (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Dhaka')::DATE,
    quantity_change INTEGER NOT NULL,
    receipt_ref TEXT UNIQUE CHECK (receipt_ref ~ '^[A-Z0-9-]+$'),
    invoice_no TEXT,
    FOREIGN KEY (invoice_no, product_id) REFERENCES retail.sale_items,
    UNIQUE (invoice_no, product_id),
    CHECK ((quantity_change > 0 AND receipt_ref IS NOT NULL AND invoice_no IS NULL)
        OR (quantity_change < 0 AND invoice_no IS NOT NULL AND receipt_ref IS NULL))
);

CREATE INDEX sales_customer_date ON retail.sales (customer_id, sold_on DESC);
CREATE INDEX sales_date ON retail.sales (sold_on);
CREATE INDEX sale_items_product ON retail.sale_items (product_id);
CREATE INDEX movements_product_date ON retail.stock_movements (product_id, moved_on, movement_id);
COMMIT;
