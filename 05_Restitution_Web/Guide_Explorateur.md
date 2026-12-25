# Explorateur du cube : la restitution originale

Un tableau de bord classique montre des résultats. L'explorateur montre aussi **comment le cube les produit** et **ce qu'une décision changerait**.

## Deux façons de l'ouvrir

| Mode | Comment | Ce qu'il permet |
|---|---|---|
| Autonome | Double-clic sur `Explorateur_du_Cube.html` | Tout, sauf l'exécution MDX. Fonctionne sans serveur ni Internet |
| Connecté | Double-clic sur `EXPLORER_LE_CUBE.cmd`, à la racine | Exécute chaque requête dans Analysis Services et compare le résultat à la page |

## Les quatre onglets

| Onglet | Contenu |
|---|---|
| **Piloter** | 5 indicateurs avec objectif, écart et état ; phrases de synthèse recalculées à chaque filtre |
| **Explorer** | Tableau croisé : chaque clic est nommé (drill-down, roll-up, slice, dice, pivot, drill-through) et traduit en MDX |
| **Simuler** | Effet d'une hausse des prix aux revendeurs, d'une baisse des remises et d'une perte de volume |
| **Comprendre** | Fiche de chaque indicateur, fraîcheur des données, contrôles et rôles |

## Démonstration en 3 minutes

1. **Piloter** : les revendeurs font 73 % du CA, mais la vente en ligne apporte 96 % de la marge.
2. **Explorer > Où perd-on de l'argent ?** : les vélos de route et de randonnée sont vendus à perte aux revendeurs.
3. Montrer l'encadré sur le ratio : la moyenne simple des lignes donne un résultat faux.
4. **Exécuter dans le cube** : la page et le cube donnent les mêmes valeurs.
5. Choisir le rôle **Responsable Europe** et exécuter de nouveau : le cube ne renvoie plus que l'Europe.
6. Cliquer sur `-4,0 %`, puis **Lire les lignes de vente** : on arrive aux commandes réelles.
7. **Simuler > Arrêter la perte** : une hausse de 1,5 % suffit sur les 12 derniers mois complets.

## Fonctionnement

- `outils\generer_restitution.ps1` lit le cube, contrôle les totaux et écrit la page.
- `outils\serveur_restitution.ps1` relie la page au cube. Il n'écoute que sur cet ordinateur, refuse toute requête autre que `SELECT` et `DRILLTHROUGH`, et utilise les droits d'un rôle de lecture.

## Limites

- La page contient les données de toutes les zones. La restriction du rôle Europe s'applique au cube, pas à ce fichier.
- Le simulateur compare des scénarios. Il ne prévoit pas la réaction des revendeurs, que les données ne permettent pas d'estimer.
- Le nombre de commandes par produit n'est calculé qu'en mode connecté : un comptage distinct ne s'additionne pas.
