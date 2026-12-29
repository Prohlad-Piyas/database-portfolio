# SQL Server Administration

This lab follows a small order database through the tasks a database administrator may need to handle. It shows how to give reporting, order entry, and finance different permissions, then inspect the database and rehearse recovering it to a specific point in time.

## What the lab covers

- A reporting user can read assigned tables. An order entry user can create orders and is denied access to payment details. A finance user can settle an order through a stored procedure that calculates the amount from the original order.
- The backup exercise uses a full backup, differential backup, and transaction log backup. It restores to a separate database and checks that the restored order history ends at the intended point.
- The monitoring and maintenance scripts inspect active requests, locks, database and log space, index use, and backup history. They also demonstrate integrity checks and statistics updates.

## Run locally

Use a SQL Server 2022 or newer development instance and SQL Server Management Studio. Use a login with database creation rights for setup, a database owner for the permission and maintenance exercises, and a lab administrator for backup, restore, and server monitoring.

| Script | How to run it |
| --- | --- |
| [01_database_setup.sql](01_database_setup.sql) | Run once to create `RetailAdminDemo` and load 14 orders and 10 payments. |
| [02_access_control.sql](02_access_control.sql) | Run after setup. The script impersonates the three demo users and rolls back the test order. |
| [03_backup_recovery.sql](03_backup_recovery.sql) | Backups and restores start disabled. To rehearse recovery, enable both flags on an isolated instance. Use a fresh sample and a server directory writable by the SQL Server service account. |
| [04_monitoring.sql](04_monitoring.sql) | Run after setup to review the current connection, active requests, locks, and backup history. |
| [05_maintenance.sql](05_maintenance.sql) | Run after setup to check database integrity and statistics. Index reorganization is opt-in. |

## What to verify

The permission checks expect the reporting user to be denied updates and the order entry user to be denied reads of the payments table. The finance demonstration should produce a BDT 240 payment inside the test transaction. In the recovery exercise, orders 201 and 202 should appear in `RetailAdminDemo_PITR`, with order 203 serving as the marker beyond the recovery point.

All five scripts passed SQL Server 2022 syntax validation. The permission checks, backup and restore sequence, monitoring, and maintenance still require execution on a live instance. When investigating a blocker, use the lock output alongside the session list because a connection can hold locks while its current database is elsewhere.
