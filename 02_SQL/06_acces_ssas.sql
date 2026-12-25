/* 06 - Autorise le service SSAS a lire Ventes_DW (compte de service par defaut de l'instance MSSQLSERVER). */
USE master;
GO
IF SUSER_ID(N'NT Service\MSSQLServerOLAPService') IS NULL CREATE LOGIN [NT Service\MSSQLServerOLAPService] FROM WINDOWS;
GO
USE Ventes_DW;
GO
IF USER_ID(N'NT Service\MSSQLServerOLAPService') IS NULL CREATE USER [NT Service\MSSQLServerOLAPService] FOR LOGIN [NT Service\MSSQLServerOLAPService];
ALTER ROLE db_datareader ADD MEMBER [NT Service\MSSQLServerOLAPService];
GO
