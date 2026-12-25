<# Petit serveur local : ouvre l'explorateur et exécute ses requêtes MDX dans le cube réel.
   Accessible seulement depuis cet ordinateur, en lecture seule, avec les droits d'un rôle du cube. Ctrl+C pour arrêter. #>
param([int]$Port=8090,[string]$Serveur='localhost',[switch]$SansNavigateur)
$ErrorActionPreference='Stop'
$page="$(Split-Path $PSScriptRoot)\05_Restitution_Web\Explorateur_du_Cube.html"
if(-not (Test-Path $page)){ throw 'Page absente : lancez d''abord outils\generer_restitution.ps1' }
[void][Reflection.Assembly]::LoadWithPartialName('Microsoft.AnalysisServices.AdomdClient')
$roles='Lecteurs','Responsable Europe'; $cnx=@{}
function Get-Connexion([string]$role){
  if(-not $cnx[$role] -or $cnx[$role].State -ne 'Open'){
    $cnx[$role]=New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection "Data Source=$Serveur;Catalog=Ventes_OLAP;LocaleIdentifier=1036;Roles=$role"; $cnx[$role].Open() }
  $cnx[$role] }
function Invoke-Mdx([string]$mdx,[string]$role){
  if($roles -notcontains $role){ throw 'Rôle inconnu' }
  if($mdx.Length -gt 20000 -or $mdx -notmatch '^\s*(SELECT|DRILLTHROUGH)\b'){ throw 'Seules les requêtes SELECT et DRILLTHROUGH sont acceptées' }
  $val=New-Object Collections.ArrayList; $ul=@(); $uc=@()
  $q=(Get-Connexion $role).CreateCommand(); $q.CommandText=$mdx; $q.CommandTimeout=60; $t=[Diagnostics.Stopwatch]::StartNew()
  $l=New-Object Collections.ArrayList
  if($mdx -match '^\s*DRILLTHROUGH'){
    $x=$q.ExecuteReader(); try { $cols=@(for($i=0;$i -lt $x.FieldCount;$i++){ ($x.GetName($i) -replace '^.*\.\[([^\]]+)\]$','$1') -replace '[\[\]$]','' })
      while($x.Read()){ [void]$l.Add(@(for($i=0;$i -lt $x.FieldCount;$i++){ if($x.IsDBNull($i)){''}else{ [string]$x.GetValue($i) } })) } } finally { $x.Close() }
  } else {
    $cs=$q.ExecuteCellSet(); $cols=@('')+@($cs.Axes[0].Positions | ForEach-Object { ($_.Members | ForEach-Object Caption) -join ' / ' }); $uc=@($cs.Axes[0].Positions | ForEach-Object { $_.Members[0].UniqueName }); $ul=@($cs.Axes[1].Positions | ForEach-Object { $_.Members[0].UniqueName })
    for($k=0;$k -lt $cs.Axes[1].Positions.Count;$k++){ $n=($cs.Axes[1].Positions[$k].Members | ForEach-Object Caption) -join ' / '
      [void]$l.Add(@($n)+@(for($i=0;$i -lt $cs.Axes[0].Positions.Count;$i++){ [string]$cs.Cells[$i,$k].FormattedValue }))
      [void]$val.Add(@(for($i=0;$i -lt $cs.Axes[0].Positions.Count;$i++){ $cs.Cells[$i,$k].Value })) } }
  [ordered]@{ colonnes=$cols; lignes=$l; entetes=$uc; membres=$ul; valeurs=$val; ms=$t.ElapsedMilliseconds; role=$role } }

$h=New-Object Net.HttpListener; $h.Prefixes.Add("http://localhost:$Port/"); $h.Start()
Write-Host "Explorateur du cube : http://localhost:$Port/   (Ctrl+C pour arrêter)" -ForegroundColor Green
if(-not $SansNavigateur){ Start-Process "http://localhost:$Port/" }
try { while($h.IsListening){
  $a=$h.BeginGetContext($null,$null); while(-not $a.AsyncWaitHandle.WaitOne(300)){}   # laisse passer Ctrl+C
  $x=$h.EndGetContext($a); $q=$x.Request; $s=$x.Response; $type='application/json; charset=utf-8'
  try {
    if($q.Headers['Host'] -ne "localhost:$Port"){ $s.StatusCode=403; $o='{}' }
    elseif($q.Url.AbsolutePath -eq '/' -and $q.HttpMethod -eq 'GET'){ $type='text/html; charset=utf-8'; $o=[IO.File]::ReadAllText($page,[Text.Encoding]::UTF8) }
    elseif($q.Url.AbsolutePath -eq '/api/etat'){ $o='{"cube":"Ventes"}' }
    # L'en-tête maison empêche un autre site ouvert dans le navigateur d'interroger le cube
    elseif($q.Url.AbsolutePath -eq '/api/mdx' -and $q.HttpMethod -eq 'POST' -and $q.Headers['X-Explorateur'] -eq '1'){
      $corps=(New-Object IO.StreamReader $q.InputStream,([Text.Encoding]::UTF8)).ReadToEnd() | ConvertFrom-Json
      $o=Invoke-Mdx $corps.mdx $corps.role | ConvertTo-Json -Depth 5 -Compress }
    else { $s.StatusCode=404; $o='{}' }
  } catch { $s.StatusCode=400; $e=$_.Exception; while($e.InnerException){ $e=$e.InnerException }; $o=@{ erreur=$e.Message } | ConvertTo-Json -Compress }
  try { $b=[Text.Encoding]::UTF8.GetBytes($o); $s.ContentType=$type; $s.ContentLength64=$b.Length; $s.OutputStream.Write($b,0,$b.Length); $s.Close() } catch {}
} } finally { $h.Stop(); $cnx.Values | ForEach-Object { $_.Close() } }
