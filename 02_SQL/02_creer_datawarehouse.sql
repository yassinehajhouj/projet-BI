/* 02 - Data Warehouse Ventes_DW. ATTENTION : recree les tables (les donnees sont rechargees par SSIS). */
USE master;
GO
IF DB_ID(N'Ventes_DW') IS NULL CREATE DATABASE Ventes_DW;
GO
ALTER DATABASE Ventes_DW SET RECOVERY SIMPLE;
GO
USE Ventes_DW;
GO
DROP TABLE IF EXISTS dbo.FactQuotas, dbo.FactMotifs, dbo.FactVentes, dbo.FactCommandes;
DROP TABLE IF EXISTS dbo.DimClient, dbo.DimVendeur, dbo.DimGeographie, dbo.DimProduit, dbo.DimPromotion, dbo.DimCanal, dbo.DimMotif, dbo.DimDate,
                     dbo.RefSousCategorie, dbo.RefTerritoire, dbo.RefCouleur, dbo.RefPromotion;
GO
CREATE TABLE dbo.DimDate (
    DateKey int NOT NULL CONSTRAINT PK_DimDate PRIMARY KEY,              -- aaaammjj
    DateComplete date NOT NULL CONSTRAINT UQ_DimDate UNIQUE, LibelleDate nvarchar(20) NOT NULL,
    Annee smallint NOT NULL, SemestreCle int NOT NULL, LibelleSemestre nvarchar(20) NOT NULL,
    TrimestreCle int NOT NULL, LibelleTrimestre nvarchar(20) NOT NULL, MoisCle int NOT NULL, LibelleMois nvarchar(20) NOT NULL,
    NumMois tinyint NOT NULL, NomMois nvarchar(20) NOT NULL, NumJourSemaine tinyint NOT NULL, NomJour nvarchar(20) NOT NULL,   -- 1 = lundi
    TypeJour nvarchar(20) NOT NULL);
CREATE TABLE dbo.DimGeographie (
    GeographieKey int IDENTITY(1,1) NOT NULL CONSTRAINT PK_DimGeographie PRIMARY KEY,
    CodePostal nvarchar(15) NOT NULL, Ville nvarchar(30) NOT NULL, CodeEtat nvarchar(6) NOT NULL,   -- pays + etat, ex. US-WA
    NomEtat nvarchar(50) NOT NULL, Region nvarchar(30) NOT NULL, Pays nvarchar(30) NOT NULL, PaysEN nvarchar(30) NOT NULL, Zone nvarchar(30) NOT NULL,
    CONSTRAINT UQ_DimGeographie UNIQUE (CodePostal, Ville, CodeEtat));
CREATE TABLE dbo.DimClient (
    ClientKey int IDENTITY(1,1) NOT NULL CONSTRAINT PK_DimClient PRIMARY KEY,
    CodeClient int NOT NULL CONSTRAINT UQ_DimClient UNIQUE,              -- CustomerID
    LibelleClient nvarchar(150) NOT NULL, GeographieKey int NOT NULL CONSTRAINT FK_Client_Geographie REFERENCES dbo.DimGeographie,
    TypeClient nvarchar(30) NOT NULL, NbCommandes int NOT NULL, MontantTotal decimal(19,4) NOT NULL,
    Fidelite nvarchar(30) NOT NULL, SegmentOrdre tinyint NOT NULL, SegmentValeur nvarchar(30) NOT NULL);
CREATE TABLE dbo.DimVendeur (
    VendeurKey int IDENTITY(1,1) NOT NULL CONSTRAINT PK_DimVendeur PRIMARY KEY,
    CodeVendeur int NOT NULL CONSTRAINT UQ_DimVendeur UNIQUE,            -- 0 = vente en ligne, sans vendeur
    NomVendeur nvarchar(110) NOT NULL, Fonction nvarchar(50) NOT NULL, Zone nvarchar(30) NOT NULL);
CREATE TABLE dbo.DimProduit (
    ProduitKey int IDENTITY(1,1) NOT NULL CONSTRAINT PK_DimProduit PRIMARY KEY,
    CodeProduit int NOT NULL CONSTRAINT UQ_DimProduit UNIQUE, Reference nvarchar(25) NOT NULL, NomProduit nvarchar(50) NOT NULL,
    SousCategorieCode int NOT NULL, SousCategorieFR nvarchar(50) NOT NULL, SousCategorieEN nvarchar(50) NOT NULL,
    CategorieFR nvarchar(50) NOT NULL, CategorieEN nvarchar(50) NOT NULL, CouleurFR nvarchar(30) NOT NULL, CouleurEN nvarchar(30) NOT NULL,
    Gamme nvarchar(30) NOT NULL, PrixCatalogue decimal(19,4) NOT NULL, TranchePrixOrdre tinyint NOT NULL, TranchePrix nvarchar(30) NOT NULL);
CREATE TABLE dbo.DimPromotion (
    PromotionKey int NOT NULL CONSTRAINT PK_DimPromotion PRIMARY KEY,    -- SpecialOfferID, stable
    LibellePromotion nvarchar(100) NOT NULL, TypePromotion nvarchar(50) NOT NULL, TauxPrevu decimal(5,4) NOT NULL);
CREATE TABLE dbo.DimCanal (CanalKey int NOT NULL CONSTRAINT PK_DimCanal PRIMARY KEY, LibelleCanal nvarchar(30) NOT NULL, LibelleCanalEN nvarchar(30) NOT NULL);
CREATE TABLE dbo.DimMotif (MotifKey int NOT NULL CONSTRAINT PK_DimMotif PRIMARY KEY, LibelleMotif nvarchar(50) NOT NULL, TypeMotif nvarchar(50) NOT NULL);
GO
/* Grain : une ligne par commande (fret et taxes, connus seulement a ce niveau) */
CREATE TABLE dbo.FactCommandes (
    CommandeKey int IDENTITY(1,1) NOT NULL CONSTRAINT PK_FactCommandes PRIMARY KEY,
    CodeCommande int NOT NULL CONSTRAINT UQ_FactCommandes UNIQUE, NumeroCommande nvarchar(25) NOT NULL,
    DateCommandeKey int NOT NULL CONSTRAINT FK_FC_DateCommande REFERENCES dbo.DimDate,
    DateExpeditionKey int NOT NULL CONSTRAINT FK_FC_DateExpedition REFERENCES dbo.DimDate,
    ClientKey int NOT NULL CONSTRAINT FK_FC_Client REFERENCES dbo.DimClient, VendeurKey int NOT NULL CONSTRAINT FK_FC_Vendeur REFERENCES dbo.DimVendeur,
    CanalKey int NOT NULL CONSTRAINT FK_FC_Canal REFERENCES dbo.DimCanal,
    NbLignes int NOT NULL, TailleOrdre tinyint NOT NULL, TailleCommande nvarchar(30) NOT NULL,
    MontantFret decimal(19,4) NOT NULL, MontantTaxes decimal(19,4) NOT NULL, DelaiExpedition int NOT NULL,
    CONSTRAINT CK_FC_Delai CHECK (DelaiExpedition >= 0));
/* Grain : un produit d'une commande (table de faits principale) */
CREATE TABLE dbo.FactVentes (
    VenteKey int IDENTITY(1,1) NOT NULL CONSTRAINT PK_FactVentes PRIMARY KEY,
    CommandeKey int NOT NULL CONSTRAINT FK_FV_Commande REFERENCES dbo.FactCommandes, NumLigne int NOT NULL CONSTRAINT UQ_FactVentes UNIQUE,
    DateCommandeKey int NOT NULL CONSTRAINT FK_FV_DateCommande REFERENCES dbo.DimDate, DateExpeditionKey int NOT NULL CONSTRAINT FK_FV_DateExpedition REFERENCES dbo.DimDate,
    ClientKey int NOT NULL CONSTRAINT FK_FV_Client REFERENCES dbo.DimClient, ProduitKey int NOT NULL CONSTRAINT FK_FV_Produit REFERENCES dbo.DimProduit,
    VendeurKey int NOT NULL CONSTRAINT FK_FV_Vendeur REFERENCES dbo.DimVendeur, CanalKey int NOT NULL CONSTRAINT FK_FV_Canal REFERENCES dbo.DimCanal,
    PromotionKey int NOT NULL CONSTRAINT FK_FV_Promotion REFERENCES dbo.DimPromotion,
    Quantite int NOT NULL CONSTRAINT CK_FV_Quantite CHECK (Quantite > 0),
    MontantBrut decimal(19,4) NOT NULL, MontantRemise decimal(19,4) NOT NULL, MontantVente decimal(19,4) NOT NULL CONSTRAINT CK_FV_Montant CHECK (MontantVente >= 0),
    MontantCout decimal(19,4) NOT NULL CONSTRAINT CK_FV_Cout CHECK (MontantCout > 0),
    MontantMarge AS CONVERT(decimal(19,4), MontantVente - MontantCout) PERSISTED NOT NULL);
/* Grain : un motif d'achat d'une commande (table de liaison, relation plusieurs-a-plusieurs) */
CREATE TABLE dbo.FactMotifs (
    CommandeKey int NOT NULL CONSTRAINT FK_FM_Commande REFERENCES dbo.FactCommandes, MotifKey int NOT NULL CONSTRAINT FK_FM_Motif REFERENCES dbo.DimMotif,
    CONSTRAINT PK_FactMotifs PRIMARY KEY (CommandeKey, MotifKey));
/* Grain : un vendeur et une periode de quota (environ un trimestre a partir de DateQuota) */
CREATE TABLE dbo.FactQuotas (
    VendeurKey int NOT NULL CONSTRAINT FK_FQ_Vendeur REFERENCES dbo.DimVendeur, DateQuotaKey int NOT NULL CONSTRAINT FK_FQ_Date REFERENCES dbo.DimDate,
    MontantQuota decimal(19,4) NOT NULL, VentesPeriode decimal(19,4) NOT NULL,   -- ventes du vendeur jusqu'au quota suivant
    CONSTRAINT PK_FactQuotas PRIMARY KEY (VendeurKey, DateQuotaKey));
GO
