/* 03 - Referentiels et dimensions statiques (idempotent apres le script 02).
   Les libelles francais sont une traduction du projet : AdventureWorks2022 les fournit en anglais. */
USE Ventes_DW;
GO
DROP TABLE IF EXISTS dbo.RefSousCategorie, dbo.RefTerritoire, dbo.RefCouleur, dbo.RefPromotion;
CREATE TABLE dbo.RefSousCategorie (Code int NOT NULL CONSTRAINT PK_RefSousCategorie PRIMARY KEY, SousCategorieFR nvarchar(50) NOT NULL, SousCategorieEN nvarchar(50) NOT NULL,
    CategorieFR nvarchar(50) NOT NULL, CategorieEN nvarchar(50) NOT NULL);
CREATE TABLE dbo.RefTerritoire (Code int NOT NULL CONSTRAINT PK_RefTerritoire PRIMARY KEY, CodePays nvarchar(3) NOT NULL, Region nvarchar(30) NOT NULL, Pays nvarchar(30) NOT NULL, PaysEN nvarchar(30) NOT NULL, Zone nvarchar(30) NOT NULL);
CREATE TABLE dbo.RefCouleur (CouleurEN nvarchar(30) NOT NULL CONSTRAINT PK_RefCouleur PRIMARY KEY, CouleurFR nvarchar(30) NOT NULL);
CREATE TABLE dbo.RefPromotion (Code int NOT NULL CONSTRAINT PK_RefPromotion PRIMARY KEY, Libelle nvarchar(100) NOT NULL);
GO
INSERT dbo.RefSousCategorie VALUES
(1,N'VTT',N'Mountain Bikes',N'Vélos',N'Bikes'),(2,N'Vélos de route',N'Road Bikes',N'Vélos',N'Bikes'),(3,N'Vélos de randonnée',N'Touring Bikes',N'Vélos',N'Bikes'),
(4,N'Guidons',N'Handlebars',N'Composants',N'Components'),(5,N'Boîtiers de pédalier',N'Bottom Brackets',N'Composants',N'Components'),(6,N'Freins',N'Brakes',N'Composants',N'Components'),
(7,N'Chaînes',N'Chains',N'Composants',N'Components'),(8,N'Pédaliers',N'Cranksets',N'Composants',N'Components'),(9,N'Dérailleurs',N'Derailleurs',N'Composants',N'Components'),
(10,N'Fourches',N'Forks',N'Composants',N'Components'),(11,N'Jeux de direction',N'Headsets',N'Composants',N'Components'),(12,N'Cadres de VTT',N'Mountain Frames',N'Composants',N'Components'),
(13,N'Pédales',N'Pedals',N'Composants',N'Components'),(14,N'Cadres de route',N'Road Frames',N'Composants',N'Components'),(15,N'Selles',N'Saddles',N'Composants',N'Components'),
(16,N'Cadres de randonnée',N'Touring Frames',N'Composants',N'Components'),(17,N'Roues',N'Wheels',N'Composants',N'Components'),
(18,N'Cuissards à bretelles',N'Bib-Shorts',N'Vêtements',N'Clothing'),(19,N'Casquettes',N'Caps',N'Vêtements',N'Clothing'),(20,N'Gants',N'Gloves',N'Vêtements',N'Clothing'),
(21,N'Maillots',N'Jerseys',N'Vêtements',N'Clothing'),(22,N'Cuissards courts',N'Shorts',N'Vêtements',N'Clothing'),(23,N'Chaussettes',N'Socks',N'Vêtements',N'Clothing'),
(24,N'Collants',N'Tights',N'Vêtements',N'Clothing'),(25,N'Gilets',N'Vests',N'Vêtements',N'Clothing'),
(26,N'Porte-vélos',N'Bike Racks',N'Accessoires',N'Accessories'),(27,N'Supports de vélo',N'Bike Stands',N'Accessoires',N'Accessories'),(28,N'Bidons et porte-bidons',N'Bottles and Cages',N'Accessoires',N'Accessories'),
(29,N'Produits d''entretien',N'Cleaners',N'Accessoires',N'Accessories'),(30,N'Garde-boue',N'Fenders',N'Accessoires',N'Accessories'),(31,N'Casques',N'Helmets',N'Accessoires',N'Accessories'),
(32,N'Sacs d''hydratation',N'Hydration Packs',N'Accessoires',N'Accessories'),(33,N'Éclairages',N'Lights',N'Accessoires',N'Accessories'),(34,N'Antivols',N'Locks',N'Accessoires',N'Accessories'),
(35,N'Sacoches',N'Panniers',N'Accessoires',N'Accessories'),(36,N'Pompes',N'Pumps',N'Accessoires',N'Accessories'),(37,N'Pneus et chambres à air',N'Tires and Tubes',N'Accessoires',N'Accessories');
INSERT dbo.RefTerritoire VALUES
(1,N'US',N'Nord-Ouest',N'États-Unis',N'United States',N'Amérique du Nord'),(2,N'US',N'Nord-Est',N'États-Unis',N'United States',N'Amérique du Nord'),(3,N'US',N'Centre',N'États-Unis',N'United States',N'Amérique du Nord'),
(4,N'US',N'Sud-Ouest',N'États-Unis',N'United States',N'Amérique du Nord'),(5,N'US',N'Sud-Est',N'États-Unis',N'United States',N'Amérique du Nord'),(6,N'CA',N'Canada',N'Canada',N'Canada',N'Amérique du Nord'),
(7,N'FR',N'France',N'France',N'France',N'Europe'),(8,N'DE',N'Allemagne',N'Allemagne',N'Germany',N'Europe'),(9,N'AU',N'Australie',N'Australie',N'Australia',N'Pacifique'),(10,N'GB',N'Royaume-Uni',N'Royaume-Uni',N'United Kingdom',N'Europe');
INSERT dbo.RefCouleur VALUES (N'Black',N'Noir'),(N'Blue',N'Bleu'),(N'Grey',N'Gris'),(N'Multi',N'Multicolore'),(N'Red',N'Rouge'),(N'Silver',N'Argent'),(N'Silver/Black',N'Argent et noir'),(N'White',N'Blanc'),(N'Yellow',N'Jaune');
INSERT dbo.RefPromotion VALUES (1,N'Sans remise'),(2,N'Volume 11 à 14'),(3,N'Volume 15 à 24'),(4,N'Volume 25 à 40'),(5,N'Volume 41 à 60'),(6,N'Volume plus de 60'),(7,N'Liquidation Mountain-100'),
(8,N'Casque Sport, saison 1'),(9,N'Surstock Road-650'),(10,N'Pneus VTT'),(11,N'Casque Sport, saison 2'),(12,N'Cadres LL Road'),(13,N'Lancement Touring-3000'),(14,N'Lancement Touring-1000'),(15,N'Pédales à moitié prix'),(16,N'Liquidation Mountain-500 Silver');
GO
IF NOT EXISTS (SELECT 1 FROM dbo.DimCanal) INSERT dbo.DimCanal VALUES (1,N'En ligne',N'Online'),(2,N'Revendeurs',N'Resellers');
GO
/* Calendrier 2011-2014 complet, exige par l'intelligence temporelle de SSAS */
IF NOT EXISTS (SELECT 1 FROM dbo.DimDate)
BEGIN
    WITH n AS (SELECT TOP (DATEDIFF(DAY,'20110101','20150101')) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS i FROM sys.all_objects a CROSS JOIN sys.all_objects b),
    d AS (SELECT DATEADD(DAY, i, CONVERT(date,'20110101')) AS j FROM n),
    x AS (SELECT j, YEAR(j) a, MONTH(j) m, DATEPART(QUARTER, j) t, DATEDIFF(DAY,'19000101',j) % 7 + 1 AS js,
                 CHOOSE(MONTH(j),N'Janvier',N'Février',N'Mars',N'Avril',N'Mai',N'Juin',N'Juillet',N'Août',N'Septembre',N'Octobre',N'Novembre',N'Décembre') nm FROM d)
    INSERT dbo.DimDate
    SELECT a*10000 + m*100 + DAY(j), j, CONVERT(nvarchar(10), j, 103), a,
           a*10 + (m+5)/6, CONCAT(N'S', (m+5)/6, N' ', a), a*10 + t, CONCAT(N'T', t, N' ', a), a*100 + m, CONCAT(nm, N' ', a), m, nm, js,
           CHOOSE(js,N'Lundi',N'Mardi',N'Mercredi',N'Jeudi',N'Vendredi',N'Samedi',N'Dimanche'), CASE WHEN js >= 6 THEN N'Week-end' ELSE N'Semaine' END
    FROM x;
END;
GO
