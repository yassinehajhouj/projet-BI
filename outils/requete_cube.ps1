<# Execute une requete MDX/DAX sur le cube. -Roles et -Langue servent a tester la securite et les traductions. #>
param([Parameter(Mandatory)][string]$Requete,[string]$Serveur='localhost',[string]$Roles,[int]$Langue=1036)
[void][Reflection.Assembly]::LoadWithPartialName('Microsoft.AnalysisServices.AdomdClient')
$cs="Data Source=$Serveur;Catalog=Ventes_OLAP;LocaleIdentifier=$Langue"; if($Roles){ $cs+=";Roles=$Roles" }
$c=New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection $cs; $c.Open()
try { $d=New-Object System.Data.DataTable; $q=$c.CreateCommand(); $q.CommandText=$Requete; [void](New-Object Microsoft.AnalysisServices.AdomdClient.AdomdDataAdapter $q).Fill($d)
  foreach($k in $d.Columns){ $k.ColumnName=$k.ColumnName -replace '\.\[MEMBER_CAPTION\]','' -replace '^\[Measures\]\.','' }
  $d | Format-Table -AutoSize | Out-String -Width 260 } finally { $c.Close() }
