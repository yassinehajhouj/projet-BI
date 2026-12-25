# Guide Power BI

`Retail_Sales_Dashboard.pbix` contient 4 pages reliées au cube en connexion directe. Il ne stocke aucune donnée : Analysis Services doit être démarré.

## Ouvrir ou refaire la connexion
1. `Obtenir les données > Base de données SQL Server Analysis Services`.
2. Serveur `localhost`, base `Ventes_OLAP`, mode **Connexion en direct**.
3. Choisir le cube `Ventes`.

Dans ce mode, le cube étant multidimensionnel, tous les calculs se font dans `04_SSAS/calculs.mdx`. Les actions et les jeux nommés ne sont pas visibles.

## Les pages

| Page | Question | Visuels |
|---|---|---|
| Vue d'ensemble | Où en est l'activité ? | 5 cartes, évolution trimestrielle, canaux (CA puis marge), catégories, pays |
| Produits | Qu'est-ce qui se vend, et avec quelle marge ? | Top 10, tableau des sous-catégories, marge par catégorie et par promotion |
| Clients | Qui achète, et pourquoi ? | Top 12 des États, segments de valeur, top 10, motifs d'achat |
| Performance | Atteint-on les objectifs ? | 4 KPI, ventes et N-1, marge et objectif, quotas des vendeurs |

## Palette

| Rôle | Couleur |
|---|---|
| Chiffre d'affaires | `#257DE0` |
| Marge | `#00B894` |
| Promotions | `#F47230` |
| En-tête, navigation | `#14304F` |
| Référence (N-1, objectif) | `#B4BAC4` |

Le vert, l'orange et le rouge d'état sont réservés aux KPI.

## Points à expliquer au jury
- **Mai 2011 et juin 2014** sont incomplets : ils sont écartés des courbes, pas des totaux.
- **Les pics de fin de mois** viennent des commandes des revendeurs, enregistrées à date fixe.
- **Trois objectifs sur quatre** sont des hypothèses du projet. Les quotas, eux, viennent d'AdventureWorks.

La restitution originale du projet est l'explorateur web : voir `05_Restitution_Web/Guide_Explorateur.md`.
