<# Telecharge (si besoin) et restaure la base source AdventureWorks2022. Ne fait rien si elle existe deja. #>
param([string]$Serveur='localhost',[switch]$Forcer)
$ErrorActionPreference='Stop'; $r=Split-Path $PSScriptRoot; $bak="$r\01_Dataset\brut\AdventureWorks2022.bak"
$c=New-Object System.Data.SqlClient.SqlConnection "Server=$Serveur;Integrated Security=true"; $c.Open()
function Get-Table($s){ $q=$c.CreateCommand(); $q.CommandText=$s; $q.CommandTimeout=1200; $d=New-Object System.Data.DataTable; [void](New-Object System.Data.SqlClient.SqlDataAdapter $q).Fill($d); ,$d }
try {
  if((Get-Table "SELECT 1 x WHERE DB_ID('AdventureWorks2022') IS NOT NULL").Rows.Count -and -not $Forcer){ 'AdventureWorks2022 est deja restauree.'; return }
  if(-not (Test-Path $bak)){ New-Item -ItemType Directory -Force (Split-Path $bak) | Out-Null
    curl.exe -sSL --fail -o $bak 'https://github.com/Microsoft/sql-server-samples/releases/download/adventureworks/AdventureWorks2022.bak'; if($LASTEXITCODE){ throw 'Telechargement impossible' } }
  # Le compte de service SQL Server ne peut pas lire le dossier personnel : copie temporaire dans ProgramData
  $t="$env:ProgramData\AdventureWorks_BI"; New-Item -ItemType Directory -Force $t | Out-Null; Copy-Item $bak "$t\aw.bak" -Force
  try {
    $dp=(Get-Table "SELECT CONVERT(nvarchar(400),SERVERPROPERTY('InstanceDefaultDataPath')) p").Rows[0].p
    [void](Get-Table "RESTORE DATABASE AdventureWorks2022 FROM DISK=N'$t\aw.bak' WITH REPLACE, MOVE 'AdventureWorks2022' TO N'${dp}AdventureWorks2022.mdf', MOVE 'AdventureWorks2022_log' TO N'${dp}AdventureWorks2022_log.ldf'")
    'AdventureWorks2022 restauree.' } finally { Remove-Item "$t\aw.bak" -Force }
} finally { $c.Close() }
