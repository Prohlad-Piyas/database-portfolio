-- SQL Server 2022+ | 05 of 05 | After 01, as database owner. Review before any maintenance.
-- Run integrity checks in a quiet period. The small sample should need no index reorganization.
USE [RetailAdminDemo];
IF DB_NAME() <> N'RetailAdminDemo'
   OR NOT EXISTS (
       SELECT 1 FROM sys.extended_properties
       WHERE class = 0 AND name = N'PortfolioLab' AND CONVERT(NVARCHAR(40), value) = N'RetailAdmin-v1'
   )
    THROW 51000, 'Expected the database created by 01_database_setup.sql.', 1;
SELECT name, state_desc, recovery_model_desc, page_verify_option_desc,
       is_auto_create_stats_on, is_auto_update_stats_on, log_reuse_wait_desc
FROM sys.databases
WHERE database_id = DB_ID();

DBCC CHECKDB ([RetailAdminDemo]) WITH NO_INFOMSGS, ALL_ERRORMSGS;

-- Refresh the order statistics after a batch load. Keep automatic statistics enabled.
SELECT s.name, p.last_updated, p.rows, p.modification_counter
FROM sys.stats AS s
CROSS APPLY sys.dm_db_stats_properties(s.object_id, s.stats_id) AS p
WHERE s.object_id = OBJECT_ID(N'dbo.Orders');

UPDATE STATISTICS dbo.Orders;

SELECT OBJECT_NAME(i.object_id) AS TableName, i.name AS IndexName,
       f.page_count, f.avg_fragmentation_in_percent
FROM sys.dm_db_index_physical_stats(DB_ID(), NULL, NULL, NULL, 'LIMITED') AS f
JOIN sys.indexes AS i ON i.object_id = f.object_id AND i.index_id = f.index_id
WHERE i.type IN (1, 2) AND f.index_level = 0
ORDER BY f.page_count DESC;

-- Only consider the named index after confirming a scan-heavy workload and a maintenance window.
DECLARE @AllowReorganize BIT = 0;
IF @AllowReorganize = 1 AND EXISTS (
    SELECT 1
    FROM sys.dm_db_index_physical_stats(DB_ID(), OBJECT_ID(N'dbo.Orders'), NULL, NULL, 'LIMITED') AS f
    JOIN sys.indexes AS i ON i.object_id = f.object_id AND i.index_id = f.index_id
    WHERE i.name = N'IX_Orders_CustomerDate' AND f.index_level = 0
      AND f.page_count >= 1000 AND f.avg_fragmentation_in_percent >= 15
)
    ALTER INDEX IX_Orders_CustomerDate ON dbo.Orders REORGANIZE;
