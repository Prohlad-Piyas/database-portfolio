-- SQL Server 2022+ | 01 of 05 | Run once in SSMS on a local development instance.
-- Requires CREATE DATABASE. Use instance defaults for file locations. Never replace an existing database.
USE [master];
IF DB_ID(N'RetailAdminDemo') IS NOT NULL
    THROW 51001, 'Database already exists. Choose a fresh training environment.', 1;

BEGIN TRY
    EXEC (N'CREATE DATABASE [RetailAdminDemo];');
    EXEC [RetailAdminDemo].sys.sp_addextendedproperty
        @name = N'PortfolioLab', @value = N'RetailAdmin-v1';
END TRY
BEGIN CATCH
    THROW;
END CATCH;
GO

USE [RetailAdminDemo];
IF DB_NAME() <> N'RetailAdminDemo'
   OR NOT EXISTS (
       SELECT 1 FROM sys.extended_properties
       WHERE class = 0 AND name = N'PortfolioLab' AND CONVERT(NVARCHAR(40), value) = N'RetailAdmin-v1'
   )
    THROW 51000, 'Expected the database created by 01_database_setup.sql.', 1;
IF OBJECT_ID(N'dbo.Customers', N'U') IS NOT NULL
    THROW 51002, 'The sample has already been loaded.', 1;

SET XACT_ABORT ON;
BEGIN TRANSACTION;
CREATE TABLE dbo.Customers (
    CustomerID INT PRIMARY KEY,
    CustomerName NVARCHAR(80) NOT NULL,
    City NVARCHAR(40) NOT NULL
);

CREATE TABLE dbo.Products (
    ProductID INT PRIMARY KEY,
    ProductName NVARCHAR(80) NOT NULL UNIQUE,
    ListPrice DECIMAL(12, 2) NOT NULL CHECK (ListPrice > 0)
);

-- Each order is one product line. Preserve the agreed BDT unit price.
CREATE TABLE dbo.Orders (
    OrderID INT PRIMARY KEY,
    CustomerID INT NOT NULL REFERENCES dbo.Customers (CustomerID),
    ProductID INT NOT NULL REFERENCES dbo.Products (ProductID),
    Quantity INT NOT NULL CHECK (Quantity BETWEEN 1 AND 1000),
    UnitPrice DECIMAL(12, 2) NOT NULL CHECK (UnitPrice > 0),
    OrderedOn DATE NOT NULL DEFAULT CONVERT(DATE, SYSDATETIME())
);

-- An order can have one settlement. The FinanceOfficer procedure derives its amount.
CREATE TABLE dbo.Payments (
    PaymentID INT IDENTITY(1, 1) PRIMARY KEY,
    OrderID INT NOT NULL UNIQUE REFERENCES dbo.Orders (OrderID),
    Amount DECIMAL(16, 2) NOT NULL CHECK (Amount > 0),
    PaidOn DATE NOT NULL DEFAULT CONVERT(DATE, SYSDATETIME())
);

CREATE INDEX IX_Orders_CustomerDate ON dbo.Orders (CustomerID, OrderedOn DESC);

INSERT INTO dbo.Customers (CustomerID, CustomerName, City) VALUES
    (1, N'Ayesha Akter', N'Dhaka'), (2, N'Hasan Mahmud', N'Khulna'),
    (3, N'Tania Islam', N'Sylhet'), (4, N'Sabbir Ahmed', N'Rajshahi'),
    (5, N'Rafiq Uddin', N'Dhaka'), (6, N'Maliha Khan', N'Barishal');

INSERT INTO dbo.Products (ProductID, ProductName, ListPrice) VALUES
    (1, N'A4 paper ream', 530), (2, N'Blue pen set', 120),
    (3, N'Exercise book', 75), (4, N'Stapler', 250),
    (5, N'Whiteboard marker', 65), (6, N'Document folder', 35);

INSERT INTO dbo.Orders (OrderID, CustomerID, ProductID, Quantity, UnitPrice, OrderedOn) VALUES
    (101, 1, 1, 2, 510, '20260103'), (102, 2, 3, 5, 75, '20260105'),
    (103, 3, 5, 3, 65,  '20260112'), (104, 4, 2, 2, 120, '20260118'),
    (105, 5, 6, 8, 35,  '20260124'), (106, 1, 4, 1, 250, '20260201'),
    (107, 6, 1, 1, 530, '20260205'), (108, 3, 3, 6, 75, '20260209'),
    (109, 2, 2, 1, 120, '20260215'), (110, 5, 4, 2, 250, '20260221'),
    (111, 1, 5, 4, 65,  '20260301'), (112, 6, 6, 6, 35, '20260303'),
    (113, 4, 1, 2, 530, '20260305'), (114, 3, 2, 1, 120, '20260307');

INSERT INTO dbo.Payments (OrderID, Amount, PaidOn)
SELECT OrderID, Quantity * UnitPrice, DATEADD(DAY, 1, OrderedOn)
FROM dbo.Orders
WHERE OrderID <= 110;
COMMIT;

SELECT name, state_desc, recovery_model_desc, page_verify_option_desc, compatibility_level
FROM sys.databases
WHERE database_id = DB_ID();

SELECT name, type_desc, size / 128.0 AS SizeMB, growth, is_percent_growth
FROM sys.database_files;
