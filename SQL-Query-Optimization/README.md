# SQL Query Optimization

This PostgreSQL project starts with six queries a shop might run for customer service, dispatch, or sales reporting. The scripts compare the original and tuned results so the execution plans can be evaluated alongside a correctness check.

## What changed

| Use case | Change examined |
| --- | --- |
| Recent orders for a customer | An index matching the customer and sort keys, with status included. |
| Orders on a calendar day | A half-open timestamp range that can use the chronological index. |
| Oldest pending orders | A partial index containing just the pending queue. |
| Sales for a single product | An index supporting product-first lookups on order lines. |
| Deep pagination | A timestamp and order ID cursor for fetching the next page. |
| Sales totals by city | Aggregating lines to one row per order before the city-level totals. |

## Run locally

Use PostgreSQL 17 and its command-line tools. Run these commands from this project's directory on a local instance where your database user can create a database. Run all four SQL files in the same `psql` session so the temporary views and baseline results stay available.

```sh
createdb query_optimization_demo
psql -X -v ON_ERROR_STOP=1 -d query_optimization_demo -f 01_schema_data.sql -f 02_baseline_queries.sql -f 03_optimized_queries.sql -f 04_performance_analysis.sql
```

| Script | Purpose |
| --- | --- |
| [01_schema_data.sql](01_schema_data.sql) | Generates 5,000 orders and 10,000 order lines with repeatable data and tied timestamps. |
| [02_baseline_queries.sql](02_baseline_queries.sql) | Captures the six baseline plans and saves their results. |
| [03_optimized_queries.sql](03_optimized_queries.sql) | Adds indexes, rewrites selected queries, and collects the new plans. |
| [04_performance_analysis.sql](04_performance_analysis.sql) | Checks result equivalence, validates page boundaries, and inspects maintenance and index statistics. |

## What I verified

On PostgreSQL 17.12, all six baseline and tuned result sets matched. The customer-history plan used its covering index and went from 15 heap fetches to zero after `VACUUM`. In 12 alternating measurements per version on this dataset, the city report's median execution time fell from 46.4 ms to 28.3 ms. Those timings are specific to the local environment and sample data.

The page test uses a cursor from a known position in the generated data. In an application, the client would pass the last timestamp and order ID from the page it just read. For a live system, I'd check the workload and the cost of maintaining each index before carrying the changes over.

The sample generates finite prices. If prices came from an import, I'd add a finite-value constraint so a PostgreSQL `NaN` price cannot propagate into a revenue total.
