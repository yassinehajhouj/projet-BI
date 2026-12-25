/* 07 - Suivi de l'ETL : journal de la derniere execution, volumes par type de fichier, rejets conserves. */
USE Ventes_STG;
GO
SELECT TOP 1 NomPackage, Debut, Fin, DATEDIFF(second, Debut, Fin) AS Secondes, Statut FROM etl.Execution ORDER BY Debut DESC;
SELECT TypeFichier, COUNT(*) AS Fichiers, SUM(LignesLues) AS LignesLues, SUM(LignesRejetees) AS LignesRejetees
FROM etl.FichierTraite WHERE IdExecution = (SELECT TOP 1 IdExecution FROM etl.Execution ORDER BY Debut DESC) GROUP BY TypeFichier;
GO
SELECT IdRejet, MotifRejet, LEFT(ErrorDescription, 60) AS Detail FROM err.RejetsLignesCommande ORDER BY IdRejet;
GO
