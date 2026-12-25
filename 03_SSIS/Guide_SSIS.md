# Guide SSIS : les 4 leçons

Les packages sont déjà générés dans `Ventes_ETL/`. Ce guide explique comment les refaire à la main dans Visual Studio, quoi savoir expliquer au jury et comment les tester.

Le didacticiel Microsoft charge des taux de change depuis des fichiers texte. Le projet suit les mêmes leçons avec les ventes mensuelles d'AdventureWorks.

**Avant de commencer**
- SQL Server 2022 avec Integration Services, base `AdventureWorks2022` restaurée (`outils\restaurer_adventureworks.ps1`), scripts `02_SQL/01` à `04` exécutés.
- Visual Studio 2022 avec l'extension *SQL Server Integration Services Projects 2022+*.
- Projet : `Fichier > Nouveau > Projet > Integration Services Project`, nom `Ventes_ETL`.
- Version cible : clic droit sur le projet `> Propriétés > Configuration Properties > General > TargetServerVersion = SQL Server 2022`.

**Paramètres du projet** (`Project.params`)

| Paramètre | Type | Valeur |
|---|---|---|
| `ServeurSQL` | String | `localhost` |
| `DossierSources` | String | chemin complet de `01_Dataset\sources` |

**Variables** : `FichierCourant` (String), `LignesLues` (Int32), `LignesRejetees` (Int32).

**Connexion** `CM_Ventes_STG` : OLE DB, serveur `localhost`, base `Ventes_STG`, authentification Windows.

---

## Leçon 1 : projet et package ETL de base (`Lecon1_ETL_Base.dtsx`)

**Objectif.** Charger un fichier CSV dans SQL Server en convertissant les types.

```
Control Flow : [SQL - Vider la table] -> [DFT - Lignes de commande]
Data Flow    : Source CSV -> Row Count -> Derived Column -> Data Conversion -> OLE DB Destination
```

1. *Connection Managers > New Flat File Connection*, nom `FF_LignesCommande` :
   - fichier `lignes\lignes_2013-01.csv`, **Locale : English (United States)**, **Code page : 65001 (UTF-8)** ;
   - *Text qualifier* `"`, *Column names in the first data row* coché ;
   - *Advanced* : toutes les colonnes en `DT_WSTR`, longueur 50.
2. *Execute SQL Task* : `TRUNCATE TABLE stg.LignesCommande;`
3. *Data Flow Task*, relié par la flèche verte.
4. *Flat File Source* sur `FF_LignesCommande`.
5. *Row Count* sur `User::LignesLues`.
6. *Derived Column* : `FichierSource` = `(DT_WSTR,260)@[User::FichierCourant]`.
7. *Data Conversion* :

   | Colonne | Type | Alias |
   |---|---|---|
   | SalesOrderDetailID | DT_I4 | SalesOrderDetailID_conv |
   | OrderQty | DT_I4 | OrderQty_conv |
   | UnitPrice | DT_NUMERIC (19,4) | UnitPrice_conv |
   | UnitPriceDiscount | DT_NUMERIC (10,4) | UnitPriceDiscount_conv |

8. *OLE DB Destination* : `stg.LignesCommande`, *fast load*, relier les colonnes `_conv`.

**Test.** `SELECT COUNT(*) FROM Ventes_STG.stg.LignesCommande;` **Attendu :** 1 509 lignes.

| Symptôme | Cause | Solution |
|---|---|---|
| *cannot convert between unicode and non-unicode* | Source en DT_STR, table en `nvarchar` | Colonnes du fichier en DT_WSTR |
| Prix refusés ou multipliés | Paramètre régional français | Locale *English (United States)* |

---

## Leçon 2 : ajouter une boucle (`Lecon2_Boucle.dtsx`)

**Objectif.** Traiter les 38 fichiers mensuels sans intervention.

```
[SQL - Vider la table] -> [Boucle - Lignes de commande : lignes\*.csv [DFT - Lignes de commande]]
```

1. Copier le package de la leçon 1.
2. Ajouter un *Foreach Loop Container* et y déplacer le *Data Flow Task*.
3. *Collection* : *Foreach File Enumerator*, fichiers `*.csv`, nom **Fully qualified**.
4. *Collection > Expressions > Directory* : `@[$Project::DossierSources] + "\\lignes"`.
5. *Variable Mappings* : `User::FichierCourant`, index `0`.
6. Connexion `FF_LignesCommande`, `F4 > Expressions > ConnectionString` = `@[User::FichierCourant]`.
7. `DelayValidation = True` sur la connexion et sur le flux.

**Test**
```sql
SELECT COUNT(DISTINCT FichierSource), COUNT(*) FROM Ventes_STG.stg.LignesCommande;
```
**Attendu :** 38 fichiers, 121 317 lignes.

| Symptôme | Cause | Solution |
|---|---|---|
| Le même fichier est chargé 38 fois | Expression absente sur la connexion | Étape 6 |
| *File not found* à l'ouverture | Validation anticipée | `DelayValidation = True` |

---

## Leçon 3 : ajouter la journalisation (`Lecon3_Journalisation.dtsx`)

**Objectif.** Garder un historique de chaque exécution.

1. Clic dans le *Control Flow*, puis `Extensions > SSIS > Logging`.
2. Cocher le package. *Provider type* : **SSIS log provider for SQL Server**, `Add`, *Configuration* `CM_Ventes_STG`. Cocher le journal.
3. *Details* : `OnError`, `OnWarning`, `OnTaskFailed`, `OnPreExecute`, `OnPostExecute`.

SSIS crée la table `dbo.sysssislog`. Le didacticiel Microsoft écrit dans un fichier texte ; nous avons choisi SQL Server car le journal se consulte par requête.

Le package final ajoute deux tables plus lisibles : `etl.Execution` (début, fin, statut) et `etl.FichierTraite` (lignes lues et rejetées par fichier).

**Test.** `SELECT event, source, starttime, message FROM Ventes_STG.dbo.sysssislog ORDER BY id DESC;`
**Attendu :** `PackageStart`, `OnPreExecute`, `OnPostExecute`, `PackageEnd`.

Si le journal est vide, le fournisseur a été ajouté mais pas coché (étape 2).

---

## Leçon 4 : redirection des erreurs (`Lecon4_Redirection_Erreurs.dtsx`)

**Objectif.** Isoler les lignes invalides sans arrêter le traitement.

```
Data Conversion ----(erreur)-------> Motif "Conversion impossible" ------+
      |                                                                  |
Conditional Split --(invalide)-----> Motif "Quantité ou prix invalide" --+-> Union All -> Row Count
      |                                                                  |   -> IdExecution
   Lookup ----------(no match)-----> Motif "Commande inconnue" ----------+   -> err.RejetsLignesCommande
      |
stg.LignesCommande
```

1. Charger d'abord `stg.Commandes` avec une boucle sur `commandes\*.csv` : le Lookup en a besoin.
2. *Data Conversion > Configure Error Output* : *Error* et *Truncation* sur **Redirect row** pour les quatre colonnes.
3. *Conditional Split* : `UnitPrice_conv < 0 || OrderQty_conv <= 0`.
4. *Lookup* : *Redirect rows to no match output*, requête `SELECT SalesOrderID FROM stg.Commandes`.
5. Sur chaque branche de rejet, *Derived Column* `MotifRejet` (DT_WSTR 100).
6. *Union All*, puis *Row Count* sur `User::LignesRejetees`.
7. *Derived Column* : `IdExecution` = `(DT_WSTR,50)@[System::ExecutionInstanceGUID]`.
8. *OLE DB Destination* : `err.RejetsLignesCommande`.
9. Après la boucle, *Execute SQL Task* : `EXEC etl.DecrireRejets ?;` avec `System::ExecutionInstanceGUID`.

Le didacticiel Microsoft lit le message d'erreur avec un *Script Component*. Ici, une procédure SQL joue ce rôle et nomme aussi la valeur en cause.

**Test**
1. Copier `01_Dataset\test_erreurs\lignes_9999-99_TEST.csv` dans `sources\lignes`.
2. Exécuter le package, puis la requête.
3. **Retirer le fichier de test.**
```sql
SELECT SalesOrderID, MotifRejet, ErrorDescription FROM Ventes_STG.err.RejetsLignesCommande;
```
**Attendu :** 6 rejets (4 conversions, 1 valeur invalide, 1 commande inconnue) et toujours 121 317 lignes valides.

| Symptôme | Cause | Solution |
|---|---|---|
| Le package s'arrête à la première erreur | *Fail component* | *Redirect row* |
| Toutes les lignes sont rejetées par le Lookup | `stg.Commandes` vide | Ordre des boucles |

---

## Package final (`Ventes_ETL_Complet.dtsx`)

```
Démarrer l'exécution
  -> Séquence : 9 référentiels lus dans AdventureWorks2022
  -> Boucle : 38 fichiers de commandes        -> trace par fichier
  -> Boucle : 38 fichiers de lignes           -> trace par fichier, rejets
  -> Décrire les rejets
  -> Charger les dimensions  (Ventes_DW.dbo.ChargerDimensions)
  -> Charger les faits       (Ventes_DW.dbo.ChargerFaits)
  -> Terminer l'exécution
OnError : statut « Échec » et message dans etl.Execution
```

- Dans Visual Studio : clic droit sur le package `> Execute Package`.
- En ligne de commande : `.\outils\executer_ssis.ps1`

**Contrôle.** `02_SQL/05_validation.sql` doit afficher 21 fois `OK`.

**Relancer.** Le package vide le staging et recharge les faits : une seconde exécution ne crée aucun doublon.

## Questions probables du jury

| Question | Réponse courte |
|---|---|
| Pourquoi une zone de staging ? | Isoler la source, contrôler les données et pouvoir recharger sans la solliciter |
| Pourquoi des CSV alors que la base existe ? | Simuler l'export mensuel d'un système de vente, nécessaire à la leçon 2 |
| Quel type de SCD ? | Type 1 : la valeur la plus récente remplace l'ancienne. Le coût, lui, est pris à la date de la vente |
| Chargement complet ou incrémental ? | Complet, car le volume est faible. L'incrémental est une évolution possible |
