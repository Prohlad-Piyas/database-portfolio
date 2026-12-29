-- SQL Server 2022+ | 02 of 05 | Run once as database owner after 01.
-- Users have no logins. Permission checks impersonate each user and roll back test orders.
USE [RetailAdminDemo];
IF DB_NAME() <> N'RetailAdminDemo'
   OR NOT EXISTS (
       SELECT 1 FROM sys.extended_properties
       WHERE class = 0 AND name = N'PortfolioLab' AND CONVERT(NVARCHAR(40), value) = N'RetailAdmin-v1'
   )
    THROW 51000, 'Expected the database created by 01_database_setup.sql.', 1;

IF @@TRANCOUNT <> 0 OR (@@OPTIONS & 2) = 2
    THROW 51009, 'Run access control outside any existing transaction.', 1;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
CREATE ROLE ReadOnlyUser;
CREATE ROLE DataEntryOperator;
CREATE ROLE FinanceOfficer;
CREATE USER ReportDemo WITHOUT LOGIN;
CREATE USER EntryDemo WITHOUT LOGIN;
CREATE USER FinanceDemo WITHOUT LOGIN;
ALTER ROLE ReadOnlyUser ADD MEMBER ReportDemo;
ALTER ROLE DataEntryOperator ADD MEMBER EntryDemo;
ALTER ROLE FinanceOfficer ADD MEMBER FinanceDemo;

GRANT SELECT ON dbo.Products TO ReadOnlyUser;
GRANT SELECT ON dbo.Orders TO ReadOnlyUser;
DENY INSERT, UPDATE, DELETE ON dbo.Orders TO ReadOnlyUser;
GRANT SELECT ON dbo.Customers TO ReadOnlyUser;
REVOKE SELECT ON dbo.Customers FROM ReadOnlyUser;

GRANT SELECT ON dbo.Customers TO DataEntryOperator;
GRANT SELECT ON dbo.Products TO DataEntryOperator;
GRANT INSERT ON dbo.Orders TO DataEntryOperator;
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.Payments TO DataEntryOperator;

-- Keep settlement logic under the same owner as the tables. No direct payment writes are granted.
EXEC (N'CREATE PROCEDURE dbo.SettleOrder @OrderID INT
AS
BEGIN
    INSERT INTO dbo.Payments (OrderID, Amount)
    SELECT OrderID, Quantity * UnitPrice FROM dbo.Orders WHERE OrderID = @OrderID;
    IF @@ROWCOUNT = 0 THROW 51003, ''Unknown order.'', 1;
END;');
GRANT SELECT ON dbo.Payments TO FinanceOfficer;
GRANT EXECUTE ON dbo.SettleOrder TO FinanceOfficer;
COMMIT;

-- A nested batch makes permission error 229 catchable. Any other error fails the test.
SET XACT_ABORT OFF;
DECLARE @ErrorNumber INT = 0;
BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = 'ReportDemo';
    SELECT USER_NAME() AS ActingUser, COUNT(*) AS VisibleOrders FROM dbo.Orders;
    IF HAS_PERMS_BY_NAME(N'dbo.Customers', N'OBJECT', N'SELECT') = 1
        THROW 51004, 'Customer access was not revoked.', 1;
    BEGIN TRY
        EXEC (N'UPDATE dbo.Orders SET Quantity = 1 WHERE OrderID = 101;');
    END TRY
    BEGIN CATCH
        SET @ErrorNumber = ERROR_NUMBER();
    END CATCH;
    REVERT;
    IF @ErrorNumber <> 229 THROW 51005, 'Expected a denied order update.', 1;

    SET @ErrorNumber = 0;
    EXECUTE AS USER = 'EntryDemo';
    INSERT INTO dbo.Orders (OrderID, CustomerID, ProductID, Quantity, UnitPrice)
    VALUES (9001, 1, 2, 2, 120);
    BEGIN TRY
        EXEC (N'SELECT Amount FROM dbo.Payments;');
    END TRY
    BEGIN CATCH
        SET @ErrorNumber = ERROR_NUMBER();
    END CATCH;
    REVERT;
    IF @ErrorNumber <> 229 THROW 51006, 'Expected a denied payment read.', 1;

    EXECUTE AS USER = 'FinanceDemo';
    EXEC dbo.SettleOrder @OrderID = 9001;
    IF NOT EXISTS (SELECT 1 FROM dbo.Payments WHERE OrderID = 9001 AND Amount = 240)
        THROW 51007, 'Incorrect settlement.', 1;
    IF HAS_PERMS_BY_NAME(N'dbo.Payments', N'OBJECT', N'UPDATE') = 1
        THROW 51008, 'Unexpected direct payment update access.', 1;
    REVERT;
    ROLLBACK;
END TRY
BEGIN CATCH
    IF USER_NAME() IN (N'ReportDemo', N'EntryDemo', N'FinanceDemo') REVERT;
    IF XACT_STATE() <> 0 ROLLBACK;
    THROW;
END CATCH;
