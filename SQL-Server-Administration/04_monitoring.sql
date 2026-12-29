-- SQL Server 2022+ | 04 of 05 | After 01. Connect as a lab administrator for server DMVs and msdb.
-- Inspect the connection first when diagnosing the wrong instance, protocol or database.
USE [RetailAdminDemo];
IF DB_NAME() <> N'RetailAdminDemo'
   OR NOT EXISTS (
       SELECT 1 FROM sys.extended_properties
       WHERE class = 0 AND name = N'PortfolioLab' AND CONVERT(NVARCHAR(40), value) = N'RetailAdmin-v1'
   )
    THROW 51000, 'Expected the database created by 01_database_setup.sql.', 1;
SELECT SERVERPROPERTY('ServerName') AS ServerName, SERVERPROPERTY('ProductVersion') AS Version,
       DB_NAME() AS DatabaseName, @@SPID AS SessionID,
       CONNECTIONPROPERTY('net_transport') AS Transport,
       CONNECTIONPROPERTY('auth_scheme') AS Authentication,
       CONNECTIONPROPERTY('local_tcp_port') AS TcpPort;

-- A sleeping connection may still own an open transaction that blocks a writer.
SELECT s.session_id, s.status, s.open_transaction_count, s.last_request_end_time,
       c.connect_time, c.net_transport, c.encrypt_option
FROM sys.dm_exec_sessions AS s
JOIN sys.dm_exec_connections AS c ON c.session_id = s.session_id
WHERE s.is_user_process = 1 AND s.database_id = DB_ID()
ORDER BY s.session_id;

-- Show active requests, including waits and their blocker IDs. The 5-second threshold is illustrative.
SELECT r.session_id, r.command, r.status, r.total_elapsed_time AS ElapsedMs, r.cpu_time AS CpuMs,
       r.logical_reads, r.wait_type, r.wait_resource, r.blocking_session_id,
       CASE WHEN r.blocking_session_id > 0 THEN 'Blocked'
            WHEN r.total_elapsed_time >= 5000 THEN 'Long running'
            ELSE 'Active' END AS RequestState
FROM sys.dm_exec_requests AS r
WHERE r.database_id = DB_ID() AND r.session_id <> @@SPID
ORDER BY r.total_elapsed_time DESC;

SELECT request_session_id, resource_type, request_mode, request_status
FROM sys.dm_tran_locks
WHERE resource_database_id = DB_ID()
ORDER BY request_session_id;

SELECT type_desc, SUM(CONVERT(BIGINT, size)) / 128.0 AS AllocatedMB
FROM sys.database_files
GROUP BY type_desc;

SELECT total_log_size_in_bytes / 1048576.0 AS LogMB, used_log_space_in_percent
FROM sys.dm_db_log_space_usage;

-- Usage counters can reset on restart. Review a representative workload before removing an index.
SELECT t.name AS TableName, i.name AS IndexName, u.user_seeks, u.user_scans,
       u.user_lookups, u.user_updates
FROM sys.tables AS t
JOIN sys.indexes AS i ON i.object_id = t.object_id
LEFT JOIN sys.dm_db_index_usage_stats AS u
    ON u.object_id = i.object_id AND u.index_id = i.index_id AND u.database_id = DB_ID()
WHERE t.is_ms_shipped = 0 AND i.index_id > 0
ORDER BY t.name, i.index_id;

-- Empty until a backup has completed. D = full, I = differential, L = log.
SELECT TOP (12) type, backup_start_date, backup_finish_date, backup_size,
       first_lsn, last_lsn, database_backup_lsn, has_backup_checksums
FROM msdb.dbo.backupset
WHERE database_name = DB_NAME()
ORDER BY backup_set_id DESC;
