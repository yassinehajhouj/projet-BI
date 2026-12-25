/* 01 - Base de staging : donnees brutes, rejets et journal. Relancable. */
USE master;
GO
IF DB_ID(N'Ventes_STG') IS NULL CREATE DATABASE Ventes_STG;
GO
ALTER DATABASE Ventes_STG SET RECOVERY SIMPLE;
GO
USE Ventes_STG;
GO
IF SCHEMA_ID(N'stg') IS NULL EXEC(N'CREATE SCHEMA stg');
IF SCHEMA_ID(N'err') IS NULL EXEC(N'CREATE SCHEMA err');
IF SCHEMA_ID(N'etl') IS NULL EXEC(N'CREATE SCHEMA etl');
GO
DROP TABLE IF EXISTS stg.Clients, stg.Adresses, stg.Produits, stg.CoutsProduits, stg.Vendeurs, stg.QuotasVendeurs,
                     stg.Promotions, stg.MotifsVente, stg.MotifsCommande, stg.Commandes, stg.LignesCommande;
GO
-- Referentiels : lus dans AdventureWorks2022 par une source OLE DB, donc deja types.
CREATE TABLE stg.Clients (CustomerID int NOT NULL, NomClient nvarchar(150) NOT NULL, EstMagasin int NOT NULL);
CREATE TABLE stg.Adresses (AddressID int NOT NULL, PostalCode nvarchar(15) NOT NULL, City nvarchar(30) NOT NULL,
    StateProvinceCode nvarchar(3) NOT NULL, StateProvinceName nvarchar(50) NOT NULL, TerritoryID int NOT NULL);
CREATE TABLE stg.Produits (ProductID int NOT NULL, ProductNumber nvarchar(25) NOT NULL, ProductName nvarchar(50) NOT NULL,
    Color nvarchar(15) NULL, ProductLine nvarchar(2) NULL, ListPrice money NOT NULL, StandardCost money NOT NULL, ProductSubcategoryID int NOT NULL);
CREATE TABLE stg.CoutsProduits (ProductID int NOT NULL, StartDate datetime NOT NULL, EndDate datetime NULL, StandardCost money NOT NULL);
CREATE TABLE stg.Vendeurs (BusinessEntityID int NOT NULL, NomVendeur nvarchar(110) NOT NULL, JobTitle nvarchar(50) NOT NULL, TerritoryID int NULL);
CREATE TABLE stg.QuotasVendeurs (BusinessEntityID int NOT NULL, QuotaDate datetime NOT NULL, SalesQuota money NOT NULL);
CREATE TABLE stg.Promotions (SpecialOfferID int NOT NULL, Description nvarchar(255) NOT NULL, DiscountPct float NOT NULL, TypeOffre nvarchar(50) NOT NULL);
CREATE TABLE stg.MotifsVente (SalesReasonID int NOT NULL, MotifNom nvarchar(50) NOT NULL, ReasonType nvarchar(50) NOT NULL);
CREATE TABLE stg.MotifsCommande (SalesOrderID int NOT NULL, SalesReasonID int NOT NULL);
-- Commandes : texte brut des CSV, converti vers le DW.
CREATE TABLE stg.Commandes (
    SalesOrderID nvarchar(50) NOT NULL, SalesOrderNumber nvarchar(50) NULL, OrderDate nvarchar(50) NULL, ShipDate nvarchar(50) NULL,
    OnlineOrderFlag nvarchar(50) NULL, CustomerID nvarchar(50) NULL, SalesPersonID nvarchar(50) NULL, ShipToAddressID nvarchar(50) NULL,
    TaxAmt nvarchar(50) NULL, Freight nvarchar(50) NULL, FichierSource nvarchar(260) NULL);
-- Lignes de commande : typees par SSIS, seules les lignes valides arrivent ici.
CREATE TABLE stg.LignesCommande (
    SalesOrderID nvarchar(50) NOT NULL, SalesOrderDetailID int NOT NULL, ProductID nvarchar(50) NOT NULL, SpecialOfferID nvarchar(50) NOT NULL,
    OrderQty int NOT NULL, UnitPrice decimal(19,4) NOT NULL, UnitPriceDiscount decimal(10,4) NOT NULL, FichierSource nvarchar(260) NULL);
GO
-- Tables conservees d'une execution a l'autre (historique)
IF OBJECT_ID(N'err.RejetsLignesCommande') IS NULL
CREATE TABLE err.RejetsLignesCommande (
    IdRejet int IDENTITY(1,1) CONSTRAINT PK_Rejets PRIMARY KEY,
    SalesOrderID nvarchar(50) NULL, SalesOrderDetailID nvarchar(50) NULL, ProductID nvarchar(50) NULL, SpecialOfferID nvarchar(50) NULL,
    OrderQty nvarchar(50) NULL, UnitPrice nvarchar(50) NULL, UnitPriceDiscount nvarchar(50) NULL,
    FichierSource nvarchar(260) NULL, ErrorCode int NULL, ErrorColumn int NULL,
    ErrorDescription nvarchar(1000) NULL, MotifRejet nvarchar(100) NOT NULL, IdExecution nvarchar(50) NULL,
    DateRejet datetime2(0) NOT NULL CONSTRAINT DF_Rejets_Date DEFAULT SYSDATETIME());
IF OBJECT_ID(N'etl.Execution') IS NULL
CREATE TABLE etl.Execution (
    IdExecution nvarchar(50) NOT NULL CONSTRAINT PK_Execution PRIMARY KEY,
    NomPackage nvarchar(200) NOT NULL, Debut datetime2(0) NOT NULL CONSTRAINT DF_Execution_Debut DEFAULT SYSDATETIME(),
    Fin datetime2(0) NULL, Statut nvarchar(20) NOT NULL CONSTRAINT DF_Execution_Statut DEFAULT N'En cours', MessageErreur nvarchar(4000) NULL);
IF OBJECT_ID(N'etl.FichierTraite') IS NULL
CREATE TABLE etl.FichierTraite (
    IdFichier int IDENTITY(1,1) CONSTRAINT PK_FichierTraite PRIMARY KEY,
    IdExecution nvarchar(50) NOT NULL, Fichier nvarchar(260) NOT NULL, TypeFichier nvarchar(30) NOT NULL,
    LignesLues int NOT NULL, LignesRejetees int NOT NULL, DateTraitement datetime2(0) NOT NULL CONSTRAINT DF_Fichier_Date DEFAULT SYSDATETIME());
GO
/* Traduit un rejet en message lisible : quelle colonne est en cause ? */
CREATE OR ALTER PROCEDURE etl.DecrireRejets @IdExecution nvarchar(50) AS
BEGIN
    SET NOCOUNT ON;
    UPDATE err.RejetsLignesCommande SET ErrorDescription =
        CASE WHEN MotifRejet = N'Quantité ou prix invalide' THEN CONCAT(N'OrderQty=', OrderQty, N' ; UnitPrice=', UnitPrice)
             WHEN MotifRejet = N'Commande inconnue' THEN CONCAT(N'SalesOrderID absent de stg.Commandes : ', SalesOrderID)
             ELSE CONCAT(N'Conversion impossible : ',
                CASE WHEN TRY_CONVERT(int, SalesOrderDetailID) IS NULL THEN CONCAT(N'SalesOrderDetailID=', SalesOrderDetailID, N' ') END,
                CASE WHEN TRY_CONVERT(int, OrderQty) IS NULL THEN CONCAT(N'OrderQty=', OrderQty, N' ') END,
                CASE WHEN TRY_CONVERT(decimal(19,4), UnitPrice) IS NULL THEN CONCAT(N'UnitPrice=', UnitPrice, N' ') END,
                CASE WHEN TRY_CONVERT(decimal(10,4), UnitPriceDiscount) IS NULL THEN CONCAT(N'UnitPriceDiscount=', UnitPriceDiscount) END) END
    WHERE IdExecution = @IdExecution AND ErrorDescription IS NULL;
END;
GO
CREATE OR ALTER PROCEDURE etl.DebuterExecution @IdExecution nvarchar(50), @NomPackage nvarchar(200) AS
BEGIN
    SET NOCOUNT ON;
    INSERT etl.Execution (IdExecution, NomPackage) VALUES (@IdExecution, @NomPackage);
    TRUNCATE TABLE stg.Clients; TRUNCATE TABLE stg.Adresses; TRUNCATE TABLE stg.Produits; TRUNCATE TABLE stg.CoutsProduits;
    TRUNCATE TABLE stg.Vendeurs; TRUNCATE TABLE stg.QuotasVendeurs; TRUNCATE TABLE stg.Promotions; TRUNCATE TABLE stg.MotifsVente;
    TRUNCATE TABLE stg.MotifsCommande; TRUNCATE TABLE stg.Commandes; TRUNCATE TABLE stg.LignesCommande;
END;
GO
CREATE OR ALTER PROCEDURE etl.TerminerExecution @IdExecution nvarchar(50), @Statut nvarchar(20), @Message nvarchar(4000) = NULL AS
BEGIN
    SET NOCOUNT ON;
    UPDATE etl.Execution SET Fin = SYSDATETIME(), Statut = @Statut, MessageErreur = COALESCE(@Message, MessageErreur)
    WHERE IdExecution = @IdExecution;
END;
GO
