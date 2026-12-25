/* 05 - Controles automatiques : le Data Warehouse est compare a la base source AdventureWorks2022.
   Chaque ligne doit afficher OK. Tolerance de 1 $ sur les montants (arrondi a 4 decimales par ligne). */
USE Ventes_DW;
GO
SET NOCOUNT ON;
DECLARE @t TABLE (Num int IDENTITY, Controle nvarchar(100), Obtenu decimal(19,2), Attendu decimal(19,2), Tolerance decimal(9,2) DEFAULT 0);
INSERT @t (Controle, Obtenu, Attendu)
SELECT N'Commandes en staging', (SELECT COUNT(*) FROM Ventes_STG.stg.Commandes), (SELECT COUNT(*) FROM AdventureWorks2022.Sales.SalesOrderHeader) UNION ALL
SELECT N'Lignes de commande en staging', (SELECT COUNT(*) FROM Ventes_STG.stg.LignesCommande), (SELECT COUNT(*) FROM AdventureWorks2022.Sales.SalesOrderDetail) UNION ALL
SELECT N'DimDate (4 annees)', (SELECT COUNT(*) FROM dbo.DimDate), 1461 UNION ALL
SELECT N'DimClient', (SELECT COUNT(*) FROM dbo.DimClient), (SELECT COUNT(DISTINCT CustomerID) FROM AdventureWorks2022.Sales.SalesOrderHeader) UNION ALL
SELECT N'Clients magasins', (SELECT COUNT(*) FROM dbo.DimClient WHERE TypeClient = N'Magasin'), (SELECT COUNT(DISTINCT CustomerID) FROM AdventureWorks2022.Sales.SalesOrderHeader WHERE OnlineOrderFlag = 0) UNION ALL
SELECT N'DimProduit', (SELECT COUNT(*) FROM dbo.DimProduit), (SELECT COUNT(*) FROM AdventureWorks2022.Production.Product WHERE FinishedGoodsFlag = 1) UNION ALL
SELECT N'DimVendeur (17 + vente en ligne)', (SELECT COUNT(*) FROM dbo.DimVendeur), (SELECT COUNT(*) + 1 FROM AdventureWorks2022.Sales.SalesPerson) UNION ALL
SELECT N'DimPromotion', (SELECT COUNT(*) FROM dbo.DimPromotion), (SELECT COUNT(*) FROM AdventureWorks2022.Sales.SpecialOffer) UNION ALL
SELECT N'FactCommandes', (SELECT COUNT(*) FROM dbo.FactCommandes), (SELECT COUNT(*) FROM AdventureWorks2022.Sales.SalesOrderHeader) UNION ALL
SELECT N'FactVentes', (SELECT COUNT(*) FROM dbo.FactVentes), (SELECT COUNT(*) FROM AdventureWorks2022.Sales.SalesOrderDetail) UNION ALL
SELECT N'FactQuotas', (SELECT COUNT(*) FROM dbo.FactQuotas), (SELECT COUNT(*) FROM AdventureWorks2022.Sales.SalesPersonQuotaHistory) UNION ALL
SELECT N'Motifs renseignes', (SELECT COUNT(*) FROM dbo.FactMotifs WHERE MotifKey > 0), (SELECT COUNT(*) FROM AdventureWorks2022.Sales.SalesOrderHeaderSalesReason) UNION ALL
SELECT N'Commandes sans motif', (SELECT COUNT(*) FROM dbo.FactMotifs WHERE MotifKey = 0), (SELECT COUNT(*) FROM AdventureWorks2022.Sales.SalesOrderHeader h WHERE NOT EXISTS (SELECT 1 FROM AdventureWorks2022.Sales.SalesOrderHeaderSalesReason r WHERE r.SalesOrderID = h.SalesOrderID)) UNION ALL
SELECT N'Quantite vendue', (SELECT SUM(Quantite) FROM dbo.FactVentes), (SELECT SUM(CONVERT(int, OrderQty)) FROM AdventureWorks2022.Sales.SalesOrderDetail) UNION ALL
SELECT N'Rejets de la derniere execution', (SELECT COUNT(*) FROM Ventes_STG.err.RejetsLignesCommande WHERE IdExecution = (SELECT TOP 1 IdExecution FROM Ventes_STG.etl.Execution ORDER BY Debut DESC)), 0;
INSERT @t (Controle, Obtenu, Attendu, Tolerance)
SELECT N'Chiffre d''affaires', (SELECT SUM(MontantVente) FROM dbo.FactVentes), (SELECT SUM(LineTotal) FROM AdventureWorks2022.Sales.SalesOrderDetail), 1 UNION ALL
SELECT N'CA en ligne', (SELECT SUM(MontantVente) FROM dbo.FactVentes WHERE CanalKey = 1), (SELECT SUM(d.LineTotal) FROM AdventureWorks2022.Sales.SalesOrderDetail d JOIN AdventureWorks2022.Sales.SalesOrderHeader h ON h.SalesOrderID = d.SalesOrderID WHERE h.OnlineOrderFlag = 1), 1 UNION ALL
SELECT N'Remises', (SELECT SUM(MontantRemise) FROM dbo.FactVentes), (SELECT SUM(OrderQty * UnitPrice) - SUM(LineTotal) FROM AdventureWorks2022.Sales.SalesOrderDetail), 1 UNION ALL
SELECT N'Fret', (SELECT SUM(MontantFret) FROM dbo.FactCommandes), (SELECT SUM(Freight) FROM AdventureWorks2022.Sales.SalesOrderHeader), 1 UNION ALL
SELECT N'Quotas des vendeurs', (SELECT SUM(MontantQuota) FROM dbo.FactQuotas), (SELECT SUM(SalesQuota) FROM AdventureWorks2022.Sales.SalesPersonQuotaHistory), 0 UNION ALL
SELECT N'Ventes rattachees a un quota', (SELECT SUM(VentesPeriode) FROM dbo.FactQuotas), (SELECT SUM(MontantVente) FROM dbo.FactVentes WHERE CanalKey = 2), 0;
SELECT Num, Controle, Obtenu, Attendu, CASE WHEN ABS(Obtenu - Attendu) <= Tolerance THEN 'OK' ELSE 'ECART' END AS Resultat FROM @t ORDER BY Num;
GO
