-- SQL Server 2022+ | 03 of 05 | Optional, after 01 and 02 on an isolated development instance.
-- Run as a lab administrator in one batch, outside transactions, with no other writers or backup jobs.
-- Enabling backups changes the recovery model and adds orders 201-203. Use a fresh sample each time.
-- Set both flags to 1 for full -> differential -> log -> separate point-in-time restore.
USE [RetailAdminDemo];
IF DB_NAME() <> N'RetailAdminDemo'
   OR NOT EXISTS (
       SELECT 1 FROM sys.extended_properties
       WHERE class = 0 AND name = N'PortfolioLab' AND CONVERT(NVARCHAR(40), value) = N'RetailAdmin-v1'
   )
    THROW 51000, 'Expected the database created by 01_database_setup.sql.', 1;
DECLARE @RunBackups BIT = 0, @RunRestore BIT = 0;
-- Override with an existing server directory writable by the SQL Server service account.
DECLARE @BackupDirectory NVARCHAR(260) = NULL;

IF @RunBackups = 0
BEGIN
    PRINT 'Backup and restore examples are disabled.';
    RETURN;
END;

IF @@TRANCOUNT <> 0 OR (@@OPTIONS & 2) = 2
    THROW 51100, 'Use autocommit mode for backup and restore.', 1;
IF EXISTS (SELECT 1 FROM dbo.Orders WHERE OrderID IN (201, 202, 203))
    THROW 51101, 'Recovery examples require unused demonstration order IDs.', 1;

SET @BackupDirectory = COALESCE(@BackupDirectory,
    CONVERT(NVARCHAR(260), SERVERPROPERTY('InstanceDefaultBackupPath')));
DECLARE @DataDirectory NVARCHAR(260) = CONVERT(NVARCHAR(260), SERVERPROPERTY('InstanceDefaultDataPath'));
DECLARE @LogDirectory NVARCHAR(260) = CONVERT(NVARCHAR(260), SERVERPROPERTY('InstanceDefaultLogPath'));
DECLARE @Separator NCHAR(1) = CASE WHEN LEFT(@DataDirectory, 1) = N'/' THEN N'/' ELSE N'\' END;
IF NULLIF(@BackupDirectory, N'') IS NULL
    THROW 51102, 'Configure the server backup directory.', 1;
IF RIGHT(@BackupDirectory, 1) NOT IN (N'/', N'\') SET @BackupDirectory += @Separator;

DECLARE @RunID NVARCHAR(36) = CONVERT(NVARCHAR(36), NEWID());
DECLARE @Prefix NVARCHAR(350) = @BackupDirectory + N'RetailAdminDemo_' + @RunID;
DECLARE @Full NVARCHAR(400) = @Prefix + N'_full.bak';
DECLARE @Diff NVARCHAR(400) = @Prefix + N'_diff.bak';
DECLARE @Log NVARCHAR(400) = @Prefix + N'_log.trn';
DECLARE @Destination SYSNAME = N'RetailAdminDemo_PITR';
DECLARE @DataFile NVARCHAR(400), @LogFile NVARCHAR(400), @DataName SYSNAME, @LogName SYSNAME;

IF @RunRestore = 1
BEGIN
    IF DB_ID(@Destination) IS NOT NULL OR (SELECT COUNT(*) FROM sys.database_files) <> 2
       OR NULLIF(@DataDirectory, N'') IS NULL OR NULLIF(@LogDirectory, N'') IS NULL
        THROW 51103, 'Require a new destination and one data file plus one log file.', 1;
    IF RIGHT(@DataDirectory, 1) NOT IN (N'/', N'\') SET @DataDirectory += @Separator;
    IF RIGHT(@LogDirectory, 1) NOT IN (N'/', N'\') SET @LogDirectory += @Separator;
    SET @DataFile = @DataDirectory + @Destination + N'_' + @RunID + N'.mdf';
    SET @LogFile = @LogDirectory + @Destination + N'_' + @RunID + N'.ldf';
    SELECT @DataName = name FROM sys.database_files WHERE type = 0;
    SELECT @LogName = name FROM sys.database_files WHERE type = 1;
    IF @DataName IS NULL OR @LogName IS NULL
        THROW 51104, 'Check the logical file names.', 1;
END;

IF EXISTS (
    SELECT 1
    FROM (VALUES (@Full), (@Diff), (@Log), (COALESCE(@DataFile, @Full)), (COALESCE(@LogFile, @Log))) AS paths(file_name)
    CROSS APPLY sys.dm_os_file_exists(paths.file_name) AS f
    WHERE f.file_exists = 1 OR f.file_is_a_directory = 1 OR f.parent_directory_exists = 0
)
    THROW 51105, 'Check destination directories and file collisions.', 1;

-- Stop the sequence at the first failed backup, verification or restore.
BEGIN TRY
    -- The non-copy-only full backup establishes the differential base and starts the log chain.
    ALTER DATABASE [RetailAdminDemo] SET RECOVERY FULL;
    BACKUP DATABASE [RetailAdminDemo] TO DISK = @Full WITH CHECKSUM;
    INSERT INTO dbo.Orders (OrderID, CustomerID, ProductID, Quantity, UnitPrice)
    VALUES (201, 1, 3, 2, 75);
    BACKUP DATABASE [RetailAdminDemo] TO DISK = @Diff WITH DIFFERENTIAL, CHECKSUM;

    -- Order 202 must survive. Order 203 is a harmless marker after the server-local target.
    INSERT INTO dbo.Orders (OrderID, CustomerID, ProductID, Quantity, UnitPrice)
    VALUES (202, 2, 1, 1, 530);
    WAITFOR DELAY '00:00:02';
    DECLARE @TargetTime DATETIME = GETDATE();
    WAITFOR DELAY '00:00:02';
    INSERT INTO dbo.Orders (OrderID, CustomerID, ProductID, Quantity, UnitPrice)
    VALUES (203, 3, 4, 2, 250);
    BACKUP LOG [RetailAdminDemo] TO DISK = @Log WITH CHECKSUM;

    SELECT @Full AS FullBackup, @Diff AS DifferentialBackup, @Log AS LogBackup, @TargetTime AS StopAt;
    RESTORE FILELISTONLY FROM DISK = @Full;
    RESTORE VERIFYONLY FROM DISK = @Full WITH CHECKSUM;
    RESTORE VERIFYONLY FROM DISK = @Diff WITH CHECKSUM;
    RESTORE VERIFYONLY FROM DISK = @Log WITH CHECKSUM;

    -- VERIFYONLY checks readability. The restore below tests whether the chain can actually be used.
    IF @RunRestore = 0 RETURN;
    IF DB_ID(@Destination) IS NOT NULL OR @Destination = DB_NAME()
        THROW 51106, 'Restore destination must be a new database.', 1;

    RESTORE DATABASE @Destination FROM DISK = @Full
        WITH NORECOVERY, CHECKSUM, MOVE @DataName TO @DataFile, MOVE @LogName TO @LogFile;
    RESTORE DATABASE @Destination FROM DISK = @Diff WITH NORECOVERY, CHECKSUM;
    RESTORE LOG @Destination FROM DISK = @Log WITH STOPAT = @TargetTime, RECOVERY, CHECKSUM;

    EXEC (N'IF (SELECT COUNT(*) FROM [RetailAdminDemo_PITR].dbo.Orders WHERE OrderID IN (201, 202)) <> 2
               OR EXISTS (SELECT 1 FROM [RetailAdminDemo_PITR].dbo.Orders WHERE OrderID = 203)
                THROW 51107, ''Recovery boundary mismatch.'', 1;');
    DBCC CHECKDB ([RetailAdminDemo_PITR]) WITH NO_INFOMSGS;
END TRY
BEGIN CATCH
    THROW;
END CATCH;
