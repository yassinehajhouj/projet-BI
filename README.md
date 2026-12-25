# Retail Sales Analytics : analyse des ventes

Chaîne décisionnelle complète sur les données AdventureWorks 2022 : CSV et SQL Server, SSIS, Data Warehouse, cube SSAS multidimensionnel, Power BI, Excel et explorateur web.

**Résultat principal.** Les revendeurs réalisent 73 % du chiffre d'affaires, mais la vente en ligne apporte 96 % de la marge.

## Consignes et réalisation

| Consigne | Livrable |
|---|---|
| Étape 1 : SSIS, 4 leçons | `03_SSIS/` : un package par leçon et un package final |
| Étape 2 : SSAS multidimensionnel, 10 leçons | `04_SSAS/` : projet, calculs MDX et classeur Excel relié au cube |
| Étape 3 : restitution libre et originale | `05_Restitution_Web/` (explorateur du cube) et `05_PowerBI/` |
| Rapport et soutenance | `06_Rapport/`, `07_Presentation/` |

## Tout exécuter

Prérequis : SQL Server 2022 Developer (moteur, Integration Services, Analysis Services **multidimensionnel**) et Python 3. Excel est facultatif.

```
.\TOUT_EXECUTER.cmd
```

Les 12 étapes s'enchaînent et s'arrêtent à la première erreur : source, CSV, bases, SSIS, 21 contrôles, cube, projets Visual Studio, Power BI, explorateur, Excel. Les fichiers régénérés sont d'abord copiés dans `sauvegardes/`.

Fermer les applications lourdes si le PC a 8 Go de mémoire ou moins.

Après un clonage depuis GitHub, la première exécution télécharge la sauvegarde AdventureWorks (environ 200 Mo), absente du dépôt.

## Explorer le cube

```
.\EXPLORER_LE_CUBE.cmd
```

## Installer Visual Studio, SSMS et Power BI

Double-clic sur `INSTALLER_OUTILS.cmd`, puis **Oui** à la demande de Windows. Prévoir plusieurs Go de téléchargement. Ouvrir ensuite `Retail_Sales_BI.sln`.

## Autres dossiers

| Dossier | Contenu |
|---|---|
| `01_Dataset/` | Sauvegarde AdventureWorks, CSV mensuels, fichier de test |
| `02_SQL/` | Scripts 01 à 07 |
| `outils/` | Scripts appelés par la commande unique |

Tests : `Plan_de_tests.md`. Si le dossier est déplacé, relancer `TOUT_EXECUTER.cmd` : le chemin des sources est un paramètre du projet SSIS.

Source des données : Microsoft, base d'exemple AdventureWorks, https://learn.microsoft.com/sql/samples/adventureworks-install-configure
