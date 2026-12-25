# Guide SSAS : les 10 leçons

La base OLAP `Ventes_OLAP` et son cube `Ventes` sont déjà déployés sur `localhost`. Ce guide explique comment refaire chaque leçon et la tester.

**Avant de commencer**
- Analysis Services en mode **multidimensionnel**.
- `Ventes_DW` chargé par SSIS et `02_SQL/06_acces_ssas.sql` exécuté.
- Visual Studio 2022 avec l'extension *Microsoft Analysis Services Projects 2022+*.
- Projet : *Analysis Services Multidimensional and Data Mining Project*.

**Déployer :** clic droit sur le projet `> Deploy`. **Traiter :** `Process > Run`.
**Tester sans interface :** `.\outils\requete_cube.ps1 "<requête MDX>"`

---

## Leçon 1 : vue de source de données

1. *Data Sources > New Data Source* : `localhost`, base `Ventes_DW`, **Use the service account**. Nom `DS_Ventes_DW`.
2. *Data Source Views > New Data Source View* : les 8 tables `Dim*` et les 4 tables `Fact*`. Nom `DSV_Ventes`.
3. Vérifier les flèches, issues des clés étrangères.

**Attendu.** 12 tables reliées, `FactVentes` au centre.
**Erreur fréquente.** *Login failed* pour le service : exécuter `06_acces_ssas.sql`.

## Leçon 2 : définir et déployer le cube

1. *Dimensions > New Dimension > Use an existing table* :

   | Dimension | Table | Clé | Nom affiché |
   |---|---|---|---|
   | Date | DimDate | DateKey | LibelleDate |
   | Géographie Client | DimGeographie | GeographieKey | CodePostal |
   | Client | DimClient | ClientKey | LibelleClient |
   | Produit | DimProduit | ProduitKey | NomProduit |
   | Vendeur | DimVendeur | VendeurKey | NomVendeur |
   | Promotion | DimPromotion | PromotionKey | LibellePromotion |
   | Canal | DimCanal | CanalKey | LibelleCanal |
   | Motif Achat | DimMotif | MotifKey | LibelleMotif |
   | Commande | FactCommandes | CommandeKey | NumeroCommande |

2. *Cubes > New Cube > Use existing tables* : `FactVentes`, `FactCommandes`, `FactMotifs`, `FactQuotas`. Nom `Ventes`.
3. Propriétés du projet `> Deployment` : `Server = localhost`, `Database = Ventes_OLAP`. Puis *Deploy*.

**Test.** Onglet *Browser*, glisser *CA*. **Attendu :** 109 846 381 USD.
**Erreur fréquente.** *The attribute key cannot be found* : traiter les dimensions avant le cube.

## Leçon 3 : mesures, attributs et hiérarchies

| Dimension | Hiérarchie | Niveaux |
|---|---|---|
| Date | Calendrier | Année > Semestre > Trimestre > Mois > Date |
| Géographie Client | Localisation | Zone > Pays > Région > État > Ville > Code Postal |
| Produit | Catalogue | Catégorie > Sous-Catégorie > Produit |
| Vendeur | Équipe | Zone Vendeur > Vendeur |
| Promotion | Offres | Type de Promotion > Promotion |

- Format des montants : `#,##0 "USD"`. Comptages : `#,##0`.
- *New Measure > Distinct count* sur `CommandeKey`, puis sur `ClientKey`. Chacun crée son propre groupe de mesures.

**Test.** Ouvrir *Calendrier*. **Attendu :** 2013 = 43,62 millions USD.

## Leçon 4 : propriétés avancées des attributs

- *Attribute Relationships* : `Date -> Mois -> Trimestre -> Semestre -> Année` en **Rigid**, car le calendrier ne change pas. Les autres relations sont **Flexible**.
- `KeyColumns` et `NameColumn` : clé `MoisCle` (201301), nom « Janvier 2013 », `OrderBy = Key`. Les mois se trient par date et non par ordre alphabétique.
- Clé composée pour *Ville* : `Ville` + `CodeEtat`, car des villes portent le même nom dans plusieurs États.
- Types : dimension *Time*, attributs *Years*, *Months*, *Date* ; géographie *Country*, *StateOrProvince*, *City*.
- `AttributeHierarchyVisible = False` pour *Clé Géographie*, purement technique.

**Erreur fréquente.** *Duplicate attribute key* : il faut une clé composée.

## Leçon 5 : relations entre dimensions et groupes de mesures

Onglet *Dimension Usage*.

| Type | Où | Pourquoi |
|---|---|---|
| **Regular** | Date, Client, Produit, Vendeur, Canal, Promotion | Clé étrangère directe |
| **Role-playing** | Date Commande et Date Expédition | Une table, deux rôles |
| **Referenced** | Géographie Client, via Client | La géographie dépend du client (flocon) |
| **Fact** | Commande, pour le groupe Commandes | La dimension vient de la table de faits |
| **Many-to-many** | Motif Achat, via Motifs | Une commande peut avoir plusieurs motifs |

`IgnoreUnrelatedDimensions = False` pour les groupes sans détail produit (*Commandes*, *Quotas*). Sinon, le fret total serait répété devant chaque produit.

**Test**
```
SELECT [Measures].[Nombre de Commandes] ON 0, [Motif Achat].[Motif].Members ON 1 FROM [Ventes]
```
**Attendu.** Le total (31 465) est inférieur à la somme des lignes : une commande avec deux motifs compte dans les deux lignes, mais une seule fois dans le total.

## Leçon 6 : calculs MDX

Onglet *Calculations > Script View* : coller `calculs.mdx`.

| Mesure | Principe |
|---|---|
| Taux de Marge | Marge Brute / CA, recalculé à chaque niveau |
| Panier Moyen | CA / Nombre de Commandes |
| Part En Ligne | CA en ligne / CA de tous les canaux |
| CA N-1 | `ParallelPeriod` sur les **mois comparables** |
| Croissance CA | CA Comparable / CA N-1 - 1 |
| CA Cumulé | `PeriodsToDate` depuis janvier |
| Atteinte Quota | Ventes de la période du quota / quota |

**Mois comparables.** Mai 2011 ne contient qu'une journée et juin 2014 presque rien. Le jeu `[Mois Comparables]` garde les mois d'au moins 100 commandes et 100 000 USD, ainsi que leur équivalent un an plus tôt : juin 2012 à mai 2014.

**Test.** *Croissance CA* par année. **Attendu :** +68,0 % (2012), +30,1 % (2013), +47,2 % (2014).

## Leçon 7 : indicateurs clés (KPI)

| KPI | Objectif | Vert | Orange | Rouge |
|---|---|---|---|---|
| KPI Ventes | N-1 + 10 % * | ≥ 100 % | ≥ 90 % | < 90 % |
| KPI Marge | 12 % * | ≥ 12 % | ≥ 8 % | < 8 % |
| KPI Vente en Ligne | 30 % * | ≥ 30 % | ≥ 20 % | < 20 % |
| KPI Quotas Vendeurs | Quotas réels d'AdventureWorks | ≥ 100 % | ≥ 85 % | < 85 % |

\* Hypothèses du projet : AdventureWorks ne fournit pas ces objectifs.

**Test.** *KPIs > Browser View*, filtre 2014. **Attendu :** ventes, marge et vente en ligne au vert ; quotas à l'orange (86,3 %).

## Leçon 8 : actions

- **Drillthrough** « Détail des ventes », groupe *Ventes*, 1 000 lignes au maximum.
- **URL** « Voir sur la carte » sur l'attribut *État*.

Les rôles de lecture ont besoin du droit `ReadSourceData = Allowed` (onglet *Cubes* du rôle, *Drillthrough*). Sans lui, SSAS répond « L'autorisation requise n'a pas été accordée ».

**Test.** Dans Excel, double-clic sur une valeur, ou :
```
DRILLTHROUGH MAXROWS 10 SELECT ([Measures].[CA],[Date Commande].[Calendrier].[Mois].&[201301]) ON 0 FROM [Ventes]
```

## Leçon 9 : perspectives et traductions

- *Perspectives* : **Direction** (ventes, marge, KPI) et **Équipe de Vente** (commandes, vendeurs, quotas).
- *Translations* : anglais. Pays, catégories et canaux sont traduits avec `CaptionColumn`.

**Test**
```powershell
.\outils\requete_cube.ps1 "SELECT [Measures].[CA] ON 0, [Produit].[Catégorie].Members ON 1 FROM [Ventes]" -Langue 1033
```
**Attendu.** « Bikes » au lieu de « Vélos ».
**À savoir.** Une perspective simplifie l'affichage. Ce n'est pas une sécurité.

## Leçon 10 : rôles

| Rôle | Droits |
|---|---|
| Administrateurs | Contrôle total |
| Operateurs Traitement | Traiter le cube, sans lire les données |
| Lecteurs | Lire tout le cube |
| Responsable Europe | Lire uniquement les clients européens |

Restriction : *Dimension Data > Géographie Client > Zone > Advanced*, *Allowed member set* = `{[Géographie Client].[Zone].&[Europe]}`, **Enable Visual Totals** coché.

Les rôles sont livrés **sans membre** : ajouter les comptes Windows dans *Membership*.

**Test**
```powershell
.\outils\requete_cube.ps1 "SELECT [Measures].[CA] ON 0, [Géographie Client].[Pays].Members ON 1 FROM [Ventes]" -Roles "Responsable Europe"
```
**Attendu.** Allemagne, France, Royaume-Uni, et un total de 19 837 684 USD.

## Questions probables du jury

| Question | Réponse courte |
|---|---|
| MOLAP, ROLAP ou HOLAP ? | MOLAP : données et agrégats stockés dans le cube, donc lecture rapide |
| Étoile, flocon ou constellation ? | Constellation : 4 tables de faits partagent des dimensions. La géographie, reliée au client, forme un petit flocon |
| Pourquoi ne pas additionner les taux ? | Un ratio se recalcule après agrégation. L'explorateur web montre l'écart |
