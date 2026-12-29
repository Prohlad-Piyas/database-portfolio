-- PostgreSQL 17 | 04 of 04 | Keep the session from 02 and 03. Run in autocommit mode.
-- EXCEPT ALL preserves duplicate counts. Both directions must be empty for every case.
DO $$
BEGIN
    IF (SELECT COUNT(DISTINCT scenario) FROM baseline_rows) <> 6 THEN
        RAISE EXCEPTION 'Missing baseline rows';
    END IF;
    IF EXISTS (
        (SELECT * FROM baseline_rows EXCEPT ALL SELECT * FROM comparison_rows)
        UNION ALL
        (SELECT * FROM comparison_rows EXCEPT ALL SELECT * FROM baseline_rows)
    ) THEN
        RAISE EXCEPTION 'Results changed after tuning';
    END IF;
    IF (SELECT ARRAY_AGG(order_id ORDER BY ordered_at DESC, order_id DESC) FROM order_page)
       IS DISTINCT FROM ARRAY(SELECT GENERATE_SERIES(2000, 1976, -1)) THEN
        RAISE EXCEPTION 'Unexpected page boundaries or ordering keys';
    END IF;
END;
$$;

SELECT scenario, COUNT(*) AS matching_rows
FROM comparison_rows
GROUP BY scenario
ORDER BY scenario;

-- A sequential scan can be cheaper for small tables or broad filters.
-- Compare estimates with actual rows, scan type, sort method, shared hits and reads.
ANALYZE shop.orders;
EXPLAIN (ANALYZE, BUFFERS)
SELECT status, COUNT(*) FROM shop.orders GROUP BY status;

-- One-off post-load maintenance. VACUUM can improve visibility for index-only scans.
-- Recheck Heap Fetches against case 1. Index payload also adds storage and write costs.
VACUUM (ANALYZE) shop.orders;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM customer_history;

SELECT relname, indexrelname, idx_scan, idx_tup_read, idx_tup_fetch,
       PG_SIZE_PRETTY(PG_RELATION_SIZE(indexrelid)) AS index_size
FROM pg_stat_user_indexes
WHERE schemaname = 'shop'
ORDER BY relname, indexrelname;

SELECT relname, seq_scan, idx_scan, n_live_tup, n_dead_tup, last_analyze,
       PG_SIZE_PRETTY(PG_TOTAL_RELATION_SIZE(relid)) AS table_with_indexes
FROM pg_stat_user_tables
WHERE schemaname = 'shop'
ORDER BY relname;

SELECT CURRENT_DATABASE() AS database_name,
       PG_SIZE_PRETTY(PG_DATABASE_SIZE(CURRENT_DATABASE())) AS database_size;

-- Statistics are cumulative. A buffer read may still be served by the operating system cache.
SELECT pid, state, wait_event_type, wait_event, query_start
FROM pg_stat_activity
WHERE datname = CURRENT_DATABASE() AND backend_type = 'client backend'
ORDER BY query_start;
