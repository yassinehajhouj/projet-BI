# Plan de tests

État au 25 décembre 2026. PC de test : Windows 10, 8 Go de mémoire, SQL Server 2022 Developer.

## Tests réussis

| Test | Comment le refaire | Résultat obtenu |
|---|---|---|
| Chaîne complète | `.\TOUT_EXECUTER.cmd` | 12 étapes sur 12, en 581 s |
| Qualité des données | `02_SQL/05_validation.sql` | 21 contrôles conformes sur 21 |
| Leçon 1 SSIS | Package de base | 1 509 lignes chargées |
| Leçon 2 SSIS | Package avec boucle | 38 fichiers, 121 317 lignes |
| Leçon 3 SSIS | `02_SQL/07_suivi_etl.sql` | Début, fin et statut enregistrés |
| Leçon 4 SSIS | Fichier de test invalide | 6 lignes rejetées sur 6, avec motif |
| Rechargement | Lancer deux fois la chaîne | Aucun doublon |
| Totaux du cube | Comparaison avec la base source | Identiques, à moins de 1 USD d'arrondi |
| Rôle Responsable Europe | Explorateur, liste des rôles | Allemagne, France et Royaume-Uni : 19 837 684 USD |
| Explorateur web | 60 vues tirées au hasard | 637 valeurs identiques au cube |
| Protection du serveur web | Envoi d'une requête `ALTER` | Refusée |
| Drill-through | Clic sur une valeur, mode connecté | 25 lignes de détail affichées |
| Power BI Desktop | Ouvrir `05_PowerBI/Retail_Sales_Dashboard.pbix` | 4 pages affichées sans erreur, totaux du cube retrouvés |

Le fichier Power BI a reçu deux retouches après l'exécution complète (courbe par trimestre, tableau des vendeurs sans la vente en ligne). Il a été régénéré et rouvert, mais la chaîne entière n'a pas été relancée.

## Tests restant à faire

| Test | Pourquoi | Résultat attendu |
|---|---|---|
| Ouvrir `Retail_Sales_BI.sln` dans Visual Studio | Visual Studio n'est pas installé ; lancer `INSTALLER_OUTILS.cmd` | Les projets SSIS et SSAS s'ouvrent et se compilent |
| Changer un filtre dans Power BI | Affichage testé sans filtre seulement | Les cartes et graphiques changent ensemble |
| Lancer une action du cube depuis Excel | Non testé | Détail des lignes, puis carte dans le navigateur |
