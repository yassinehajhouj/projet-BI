/* 04 - Chargement Staging -> Data Warehouse. Appele par le package SSIS. Relancable sans creer de doublons. */
USE Ventes_DW;
GO
CREATE OR ALTER PROCEDURE dbo.ChargerDimensions AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    /* Copie compacte et typee : trier le texte brut du staging exigerait trop de memoire (attente RESOURCE_SEMAPHORE) */
    SELECT CONVERT(int, SalesOrderID) id, CONVERT(int, CustomerID) cu, CONVERT(int, ShipToAddressID) ad, CONVERT(date, OrderDate, 120) jour INTO #cmd FROM Ventes_STG.stg.Commandes;
    CREATE UNIQUE CLUSTERED INDEX ix ON #cmd (id);
    SELECT o.cu, SUM(l.OrderQty * l.UnitPrice * (1 - l.UnitPriceDiscount)) m INTO #ca
    FROM Ventes_STG.stg.LignesCommande l JOIN #cmd o ON o.id = CONVERT(int, l.SalesOrderID) GROUP BY o.cu OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 10);
    BEGIN TRAN;
    /* --- Geographie : adresses de livraison reellement utilisees --- */
    MERGE dbo.DimGeographie AS c
    USING (SELECT DISTINCT a.PostalCode, a.City, CONCAT(t.CodePays, N'-', RTRIM(a.StateProvinceCode)) code, a.StateProvinceName, t.Region, t.Pays, t.PaysEN, t.Zone
           FROM Ventes_STG.stg.Adresses a JOIN dbo.RefTerritoire t ON t.Code = a.TerritoryID
           WHERE a.AddressID IN (SELECT ad FROM #cmd)) AS s
       ON c.CodePostal = s.PostalCode AND c.Ville = s.City AND c.CodeEtat = s.code
    WHEN MATCHED THEN UPDATE SET NomEtat = s.StateProvinceName, Region = s.Region, Pays = s.Pays, PaysEN = s.PaysEN, Zone = s.Zone
    WHEN NOT MATCHED THEN INSERT (CodePostal, Ville, CodeEtat, NomEtat, Region, Pays, PaysEN, Zone) VALUES (s.PostalCode, s.City, s.code, s.StateProvinceName, s.Region, s.Pays, s.PaysEN, s.Zone)
    OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 10);

    /* --- Client : seulement ceux qui ont commande ; adresse de la derniere commande --- */
    WITH cmd AS (
        SELECT cu, ad, COUNT(*) OVER (PARTITION BY cu) nb, ROW_NUMBER() OVER (PARTITION BY cu ORDER BY jour DESC, id DESC) rn FROM #cmd)
    MERGE dbo.DimClient AS c
    USING (SELECT x.cu, k.NomClient, k.EstMagasin, g.GeographieKey, x.nb, COALESCE(ca.m, 0) m
           FROM cmd x JOIN Ventes_STG.stg.Clients k ON k.CustomerID = x.cu
           JOIN Ventes_STG.stg.Adresses a ON a.AddressID = x.ad JOIN dbo.RefTerritoire t ON t.Code = a.TerritoryID
           JOIN dbo.DimGeographie g ON g.CodePostal = a.PostalCode AND g.Ville = a.City AND g.CodeEtat = CONCAT(t.CodePays, N'-', RTRIM(a.StateProvinceCode))
           LEFT JOIN #ca ca ON ca.cu = x.cu WHERE x.rn = 1) AS s
       ON c.CodeClient = s.cu
    WHEN MATCHED THEN UPDATE SET LibelleClient = s.NomClient, GeographieKey = s.GeographieKey, NbCommandes = s.nb, MontantTotal = s.m
    WHEN NOT MATCHED THEN INSERT (CodeClient, LibelleClient, GeographieKey, TypeClient, NbCommandes, MontantTotal, Fidelite, SegmentOrdre, SegmentValeur)
         VALUES (s.cu, s.NomClient, s.GeographieKey, CASE WHEN s.EstMagasin = 1 THEN N'Magasin' ELSE N'Particulier' END, s.nb, s.m, N'', 0, N'')
    OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 10);
    UPDATE dbo.DimClient SET
        Fidelite = CASE WHEN NbCommandes > 1 THEN N'Récurrent' ELSE N'Achat unique' END,
        SegmentOrdre = CASE WHEN MontantTotal < 100 THEN 1 WHEN MontantTotal < 1000 THEN 2 WHEN MontantTotal < 5000 THEN 3 WHEN MontantTotal < 100000 THEN 4 ELSE 5 END,
        SegmentValeur = CASE WHEN MontantTotal < 100 THEN N'Moins de 100 $' WHEN MontantTotal < 1000 THEN N'100 à 1 000 $' WHEN MontantTotal < 5000 THEN N'1 000 à 5 000 $'
                             WHEN MontantTotal < 100000 THEN N'5 000 à 100 000 $' ELSE N'100 000 $ et plus' END;

    /* --- Vendeur : le membre 0 porte les ventes en ligne ; les responsables n'ont pas de territoire, leur zone vient de leur fonction --- */
    MERGE dbo.DimVendeur AS c
    USING (SELECT v.BusinessEntityID id, v.NomVendeur nom,
                  CASE v.JobTitle WHEN N'Sales Representative' THEN N'Commercial' ELSE N'Responsable de zone' END fonction,
                  COALESCE(t.Zone, CASE WHEN v.JobTitle LIKE N'North American%' THEN N'Amérique du Nord' WHEN v.JobTitle LIKE N'European%' THEN N'Europe' WHEN v.JobTitle LIKE N'Pacific%' THEN N'Pacifique' ELSE N'Non précisée' END) zone
           FROM Ventes_STG.stg.Vendeurs v LEFT JOIN dbo.RefTerritoire t ON t.Code = v.TerritoryID
           UNION ALL SELECT 0, N'Vente en ligne', N'Sans vendeur', N'Vente en ligne') AS s ON c.CodeVendeur = s.id
    WHEN MATCHED THEN UPDATE SET NomVendeur = s.nom, Fonction = s.fonction, Zone = s.zone
    WHEN NOT MATCHED THEN INSERT (CodeVendeur, NomVendeur, Fonction, Zone) VALUES (s.id, s.nom, s.fonction, s.zone);

    /* --- Produit : couleur ou gamme vide -> libelle explicite --- */
    MERGE dbo.DimProduit AS c
    USING (SELECT p.ProductID, p.ProductNumber, p.ProductName, r.Code, r.SousCategorieFR, r.SousCategorieEN, r.CategorieFR, r.CategorieEN,
                  COALESCE(k.CouleurFR, p.Color, N'Sans couleur') cfr, COALESCE(p.Color, N'No colour') cen,
                  CASE RTRIM(p.ProductLine) WHEN N'R' THEN N'Route' WHEN N'M' THEN N'Montagne' WHEN N'T' THEN N'Randonnée' WHEN N'S' THEN N'Standard' ELSE N'Non précisée' END gamme, p.ListPrice
           FROM Ventes_STG.stg.Produits p JOIN dbo.RefSousCategorie r ON r.Code = p.ProductSubcategoryID LEFT JOIN dbo.RefCouleur k ON k.CouleurEN = p.Color) AS s
       ON c.CodeProduit = s.ProductID
    WHEN MATCHED THEN UPDATE SET Reference = s.ProductNumber, NomProduit = s.ProductName, SousCategorieCode = s.Code, SousCategorieFR = s.SousCategorieFR, SousCategorieEN = s.SousCategorieEN,
         CategorieFR = s.CategorieFR, CategorieEN = s.CategorieEN, CouleurFR = s.cfr, CouleurEN = s.cen, Gamme = s.gamme, PrixCatalogue = s.ListPrice
    WHEN NOT MATCHED THEN INSERT (CodeProduit, Reference, NomProduit, SousCategorieCode, SousCategorieFR, SousCategorieEN, CategorieFR, CategorieEN, CouleurFR, CouleurEN, Gamme, PrixCatalogue, TranchePrixOrdre, TranchePrix)
         VALUES (s.ProductID, s.ProductNumber, s.ProductName, s.Code, s.SousCategorieFR, s.SousCategorieEN, s.CategorieFR, s.CategorieEN, s.cfr, s.cen, s.gamme, s.ListPrice, 0, N'');
    UPDATE dbo.DimProduit SET
        TranchePrixOrdre = CASE WHEN PrixCatalogue < 50 THEN 1 WHEN PrixCatalogue < 500 THEN 2 WHEN PrixCatalogue < 1500 THEN 3 ELSE 4 END,
        TranchePrix = CASE WHEN PrixCatalogue < 50 THEN N'Moins de 50 $' WHEN PrixCatalogue < 500 THEN N'50 à 500 $' WHEN PrixCatalogue < 1500 THEN N'500 à 1 500 $' ELSE N'1 500 $ et plus' END;

    MERGE dbo.DimPromotion AS c
    USING (SELECT p.SpecialOfferID id, COALESCE(r.Libelle, p.Description) lib, p.DiscountPct tx,
                  CASE p.TypeOffre WHEN N'No Discount' THEN N'Sans remise' WHEN N'Volume Discount' THEN N'Remise sur volume' WHEN N'Discontinued Product' THEN N'Fin de série'
                       WHEN N'Seasonal Discount' THEN N'Remise saisonnière' WHEN N'Excess Inventory' THEN N'Surstock' WHEN N'New Product' THEN N'Nouveau produit' ELSE p.TypeOffre END typ
           FROM Ventes_STG.stg.Promotions p LEFT JOIN dbo.RefPromotion r ON r.Code = p.SpecialOfferID) AS s ON c.PromotionKey = s.id
    WHEN MATCHED THEN UPDATE SET LibellePromotion = s.lib, TypePromotion = s.typ, TauxPrevu = s.tx
    WHEN NOT MATCHED THEN INSERT VALUES (s.id, s.lib, s.typ, s.tx);

    MERGE dbo.DimMotif AS c
    USING (SELECT SalesReasonID id, CASE SalesReasonID WHEN 1 THEN N'Prix' WHEN 2 THEN N'Promotion' WHEN 3 THEN N'Publicité magazine' WHEN 4 THEN N'Publicité télévisée' WHEN 5 THEN N'Fabricant'
                  WHEN 6 THEN N'Avis' WHEN 7 THEN N'Démonstration' WHEN 8 THEN N'Parrainage' WHEN 9 THEN N'Qualité' WHEN 10 THEN N'Autre' ELSE MotifNom END lib,
                  CASE ReasonType WHEN N'Other' THEN N'Autre' ELSE ReasonType END typ FROM Ventes_STG.stg.MotifsVente
           UNION ALL SELECT 0, N'Non précisé', N'Non précisé') AS s ON c.MotifKey = s.id
    WHEN MATCHED THEN UPDATE SET LibelleMotif = s.lib, TypeMotif = s.typ
    WHEN NOT MATCHED THEN INSERT VALUES (s.id, s.lib, s.typ);
    COMMIT;
END;
GO
CREATE OR ALTER PROCEDURE dbo.ChargerFaits AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRAN;
    -- Rechargement complet : DELETE car FactCommandes est referencee par des cles etrangeres
    DELETE dbo.FactQuotas; DELETE dbo.FactMotifs; DELETE dbo.FactVentes; DELETE dbo.FactCommandes;

    WITH nb AS (SELECT SalesOrderID, COUNT(*) n FROM Ventes_STG.stg.LignesCommande GROUP BY SalesOrderID)
    INSERT dbo.FactCommandes (CodeCommande, NumeroCommande, DateCommandeKey, DateExpeditionKey, ClientKey, VendeurKey, CanalKey, NbLignes, TailleOrdre, TailleCommande, MontantFret, MontantTaxes, DelaiExpedition)
    SELECT CONVERT(int, o.SalesOrderID), o.SalesOrderNumber, CONVERT(int, CONVERT(char(8), d.cmd, 112)), CONVERT(int, CONVERT(char(8), d.expe, 112)),
           k.ClientKey, v.VendeurKey, CASE o.OnlineOrderFlag WHEN '1' THEN 1 ELSE 2 END, COALESCE(nb.n, 0),
           CASE WHEN COALESCE(nb.n, 0) <= 1 THEN 1 WHEN nb.n <= 5 THEN 2 WHEN nb.n <= 20 THEN 3 ELSE 4 END,
           CASE WHEN COALESCE(nb.n, 0) <= 1 THEN N'1 ligne' WHEN nb.n <= 5 THEN N'2 à 5 lignes' WHEN nb.n <= 20 THEN N'6 à 20 lignes' ELSE N'Plus de 20 lignes' END,
           CONVERT(decimal(19,4), o.Freight), CONVERT(decimal(19,4), o.TaxAmt), DATEDIFF(DAY, d.cmd, d.expe)
    FROM Ventes_STG.stg.Commandes o
    CROSS APPLY (SELECT CONVERT(date, o.OrderDate, 120) cmd, CONVERT(date, o.ShipDate, 120) expe) d
    JOIN dbo.DimClient k ON k.CodeClient = CONVERT(int, o.CustomerID)
    JOIN dbo.DimVendeur v ON v.CodeVendeur = COALESCE(CONVERT(int, NULLIF(o.SalesPersonID, '')), 0)
    LEFT JOIN nb ON nb.SalesOrderID = o.SalesOrderID
    OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 10);

    /* Cout : cout standard en vigueur a la date de commande ; si le produit n'en a plus, son dernier cout connu */
    INSERT dbo.FactVentes (CommandeKey, NumLigne, DateCommandeKey, DateExpeditionKey, ClientKey, ProduitKey, VendeurKey, CanalKey, PromotionKey, Quantite, MontantBrut, MontantRemise, MontantVente, MontantCout)
    SELECT c.CommandeKey, l.SalesOrderDetailID, c.DateCommandeKey, c.DateExpeditionKey, c.ClientKey, p.ProduitKey, c.VendeurKey, c.CanalKey, CONVERT(int, l.SpecialOfferID), l.OrderQty,
           m.brut, m.brut - m.net, m.net, l.OrderQty * COALESCE(h.StandardCost, s.StandardCost)
    FROM Ventes_STG.stg.LignesCommande l
    CROSS APPLY (SELECT CONVERT(decimal(19,4), l.OrderQty * l.UnitPrice) brut, CONVERT(decimal(19,4), l.OrderQty * l.UnitPrice * (1 - l.UnitPriceDiscount)) net) m
    JOIN dbo.FactCommandes c ON c.CodeCommande = TRY_CONVERT(int, l.SalesOrderID)
    JOIN dbo.DimDate d ON d.DateKey = c.DateCommandeKey
    JOIN dbo.DimProduit p ON p.CodeProduit = CONVERT(int, l.ProductID)
    JOIN Ventes_STG.stg.Produits s ON s.ProductID = p.CodeProduit
    OUTER APPLY (SELECT TOP 1 x.StandardCost FROM Ventes_STG.stg.CoutsProduits x WHERE x.ProductID = p.CodeProduit AND CONVERT(date, x.StartDate) <= d.DateComplete ORDER BY x.StartDate DESC) h
    OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 10);

    INSERT dbo.FactMotifs (CommandeKey, MotifKey)
    SELECT c.CommandeKey, COALESCE(m.SalesReasonID, 0) FROM dbo.FactCommandes c LEFT JOIN Ventes_STG.stg.MotifsCommande m ON m.SalesOrderID = c.CodeCommande;

    /* Quota compare aux ventes de SA periode : les commandes des revendeurs tombent en fin de mois, un decoupage par mois calendaire serait faux */
    WITH q AS (SELECT v.VendeurKey, CONVERT(date, x.QuotaDate) debut, x.SalesQuota,
                      COALESCE(DATEADD(DAY, -1, CONVERT(date, LEAD(x.QuotaDate) OVER (PARTITION BY x.BusinessEntityID ORDER BY x.QuotaDate))), '20141231') fin
               FROM Ventes_STG.stg.QuotasVendeurs x JOIN dbo.DimVendeur v ON v.CodeVendeur = x.BusinessEntityID)
    INSERT dbo.FactQuotas (VendeurKey, DateQuotaKey, MontantQuota, VentesPeriode)
    SELECT q.VendeurKey, CONVERT(int, CONVERT(char(8), q.debut, 112)), q.SalesQuota,
           COALESCE((SELECT SUM(f.MontantVente) FROM dbo.FactVentes f JOIN dbo.DimDate d ON d.DateKey = f.DateCommandeKey WHERE f.VendeurKey = q.VendeurKey AND d.DateComplete BETWEEN q.debut AND q.fin), 0)
    FROM q;

    -- Garde-fou : aucune ligne du staging ne doit disparaitre dans les jointures
    IF (SELECT COUNT(*) FROM dbo.FactCommandes) <> (SELECT COUNT(*) FROM Ventes_STG.stg.Commandes)
       OR (SELECT COUNT(*) FROM dbo.FactVentes) <> (SELECT COUNT(*) FROM Ventes_STG.stg.LignesCommande)
       OR (SELECT COUNT(*) FROM dbo.FactQuotas) <> (SELECT COUNT(*) FROM Ventes_STG.stg.QuotasVendeurs)
        THROW 50001, N'Ecart de lignes entre le staging et les tables de faits : chargement annule.', 1;
    COMMIT;
END;
GO
