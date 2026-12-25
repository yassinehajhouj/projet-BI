<# Execute un package du projet SSIS. Ex. : .\outils\executer_ssis.ps1 -Package Ventes_ETL_Complet
   Serveur et dossier : valeurs par defaut des parametres du projet (relancer generer_ssis.ps1 si le dossier est deplace). #>
param([string]$Package='Ventes_ETL_Complet')
& 'C:\Program Files\Microsoft SQL Server\160\DTS\Binn\dtexec.exe' /Project "$(Split-Path $PSScriptRoot)\03_SSIS\Ventes_ETL.ispac" /Package "$Package.dtsx" /Reporting E
