# Retail Inventory Database

This project models a small retail outlet that sells groceries and household supplies in Bangladesh. A storekeeper can use it to check which products need reordering, trace changes in stock, and report sales in BDT using the price charged on each invoice.

## Database design

- Products belong to a category and have one primary supplier. A sale links a customer to one or more item lines, each with its own quantity and recorded unit price.
- The stock movement ledger records receipts and sale deductions. A sale line triggers a stock deduction and a matching movement in the same transaction.
- The posting procedures handle complete baskets and incoming deliveries. Unique invoice and receipt references prevent a retry from recording the same transaction twice.
- The reporting script includes monthly revenue trends, low-stock suppliers, unsold products, repeat customers, and a running stock balance for rice.

## Run locally

Use PostgreSQL 17 and its command-line tools. Run these commands from this project's directory on a local instance where your database user can create a database.

```sh
createdb retail_inventory_demo
psql -X -v ON_ERROR_STOP=1 -d retail_inventory_demo -f 01_schema.sql -f 02_sample_data.sql -f 03_queries.sql -f 04_views_procedures.sql -f 05_transactions.sql
```

| Script | Purpose |
| --- | --- |
| [01_schema.sql](01_schema.sql) | Creates the tables, relationships, constraints, and indexes. |
| [02_sample_data.sql](02_sample_data.sql) | Loads opening stock and historical invoices, then derives the current balances from the ledger. |
| [03_queries.sql](03_queries.sql) | Runs 15 business reports and a rolled-back customer data exercise. |
| [04_views_procedures.sql](04_views_procedures.sql) | Creates reporting views, a stock lookup function, and posting routines. |
| [05_transactions.sql](05_transactions.sql) | Checks duplicate invoices, insufficient stock, price history, rollback, and reconciliation. |

## Check the result

The sample contains 11 invoices totaling BDT 7,194.00. The transaction script checks that a failed basket leaves inventory unchanged and that changing a product's current price preserves earlier invoice totals.

A two-session check on PostgreSQL 17.12 had each session try to sell three of the last four rice packs. One sale posted, the second raised an insufficient-stock error, and the product balance and ledger both showed one pack left.

## Scope

The lab models one outlet and whole-unit quantities. It assumes sales and deliveries are posted through the procedures. Direct edits to the tables can bypass reconciliation. With a shared application, I'd restrict table writes to the posting path and record corrections as explicit reversal movements.
