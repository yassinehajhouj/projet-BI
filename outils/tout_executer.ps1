<# Execute toute la chaine Retail Sales : AdventureWorks, CSV, SQL, SSIS, validation, SSAS, projets Visual Studio, Power BI, restitution web, classeur Excel.
   S'arrete a la premiere erreur. Lancement : .\TOUT_EXECUTER.cmd (ou double-clic). #>
$ErrorActionPreference='Stop'
$r=Split-Path $PSScriptRoot; $o=$PSScriptRoot; $script:n=0; $debut=Get-Date

function Invoke-Etape([string]$Nom,[scriptblock]$Action){
  $script:n++; $script:etape="$($script:n)/12 $Nom"; $t=Get-Date
  Write-Host "`n=== $($script:etape)" -ForegroundColor Cyan
  $global:LASTEXITCODE=0
  & $Action | Out-Host
  if($global:LASTEXITCODE -ne 0){ throw "code de retour $($global:LASTEXITCODE)" }
  Write-Host ("    OK ({0:N0} s)" -f ((Get-Date)-$t).TotalSeconds) -ForegroundColor Green
}

Push-Location $r
try {
  Invoke-Etape 'Verification et sauvegarde' {
    foreach($s in 'MSSQLSERVER','MSSQLServerOLAPService'){
      if((Get-Service $s -ErrorAction SilentlyContinue).Status -ne 'Running'){ throw "Le service $s est absent ou arrete : demarrez-le dans services.msc" } }
    if(-not (Get-Command python -ErrorAction SilentlyContinue)){ throw 'Python 3 est introuvable' }
    $ram=[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1024)
    if($ram -lt 1500){ Write-Host "    Attention : $ram Mo de memoire libre. Fermez des applications (navigateur...) si le traitement est lent." -ForegroundColor Yellow }
    # Les fichiers ci-dessous sont regeneres : on garde la version precedente.
    $b="$r\sauvegardes\$(Get-Date -Format 'yyyy-MM-dd_HHmmss')"; New-Item -ItemType Directory -Force $b | Out-Null
    foreach($f in '03_SSIS\Ventes_ETL','03_SSIS\Ventes_ETL.ispac','04_SSAS\Ventes_OLAP','05_PowerBI\Retail_Sales_Dashboard.pbix','05_Restitution_Web','04_SSAS\Exploration_Cube_Excel.xlsx','Retail_Sales_BI.sln'){
      if(Test-Path "$r\$f"){ Copy-Item "$r\$f" $b -Recurse } }
    "Sauvegarde : $b"
  }
  Invoke-Etape 'Base source AdventureWorks2022' { & "$o\restaurer_adventureworks.ps1" }
  Invoke-Etape 'Export des CSV mensuels' { & "$o\preparer_dataset.ps1" }
  Invoke-Etape 'Creation des bases SQL' {
    & "$o\executer_sql.ps1" -Fichiers ('01_creer_staging','02_creer_datawarehouse','03_referentiels','04_procedures_chargement','06_acces_ssas' | ForEach-Object { "$r\02_SQL\$_.sql" }) }
  Invoke-Etape 'Generation des packages SSIS' { & "$o\generer_ssis.ps1" }
  Invoke-Etape 'Execution de l''ETL (SSIS)' { & "$o\executer_ssis.ps1" }
  Invoke-Etape 'Validation des donnees' {
    $v=(& "$o\executer_sql.ps1" -Fichiers "$r\02_SQL\05_validation.sql" | Out-String); $v
    if($v -match '\bECART\b' -or $v -notmatch '\bOK\b'){ throw 'Au moins un controle est en ECART' } }
  Invoke-Etape 'Deploiement et traitement du cube (SSAS)' { & "$o\generer_ssas.ps1" }
  Invoke-Etape 'Projets Visual Studio' { python -X utf8 "$o\assembler_projets_vs.py" }
  Invoke-Etape 'Rapport Power BI' { python -X utf8 "$o\generer_powerbi.py" }
  Invoke-Etape 'Restitution web' { & "$o\generer_restitution.ps1" }
  Invoke-Etape 'Classeur Excel relie au cube' {
    if([Type]::GetTypeFromProgID('Excel.Application')){ & "$o\generer_excel.ps1" } else { 'Excel absent : classeur non regenere' } }
  Write-Host ("`nTERMINE : les 12 etapes ont reussi en {0:N0} s." -f ((Get-Date)-$debut).TotalSeconds) -ForegroundColor Green
}
catch { Write-Host "`nECHEC a l'etape $($script:etape) : $($_.Exception.Message)" -ForegroundColor Red; exit 1 }
finally { Pop-Location }
