<# Execute des scripts .sql (gere GO). Ex. : .\outils\executer_sql.ps1 -Serveur localhost -Fichiers 02_SQL\05_validation.sql #>
param([string]$Serveur='localhost',[Parameter(Mandatory)][string[]]$Fichiers)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Data
$c=New-Object System.Data.SqlClient.SqlConnection "Server=$Serveur;Integrated Security=true;Connect Timeout=60"
$c.Open()
try { foreach($f in $Fichiers){
  Write-Output "== $f"
  $t=[IO.File]::ReadAllText((Resolve-Path $f),[Text.Encoding]::UTF8)
  foreach($b in [regex]::Split($t,'(?im)^\s*GO\s*$')){ if($b.Trim()){
    $q=$c.CreateCommand(); $q.CommandText=$b; $q.CommandTimeout=1200
    $d=New-Object System.Data.DataSet; [void](New-Object System.Data.SqlClient.SqlDataAdapter $q).Fill($d)
    foreach($x in $d.Tables){ $x | Format-Table -AutoSize | Out-String -Width 200 } } } } }
finally { $c.Close() }
