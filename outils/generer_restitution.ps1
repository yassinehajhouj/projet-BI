<# Extrait du cube les données de la restitution web et les insère dans modele_restitution.html.
   Résultat : 05_Restitution_Web\Explorateur_du_Cube.html, un fichier unique qui s'ouvre sans serveur ni Internet.
   Toutes les valeurs viennent du cube ; les totaux extraits sont recontrôlés avant l'écriture. #>
param([string]$Serveur='localhost')
$ErrorActionPreference='Stop'
$r=Split-Path $PSScriptRoot; $inv=[Globalization.CultureInfo]::InvariantCulture
[void][Reflection.Assembly]::LoadWithPartialName('Microsoft.AnalysisServices.AdomdClient')
$c=New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection "Data Source=$Serveur;Catalog=Ventes_OLAP;LocaleIdentifier=1036"
$c.Open()
function Get-Cellules([string]$mdx){ $q=$c.CreateCommand(); $q.CommandText=$mdx; ,$q.ExecuteCellSet() }
function Get-Nombre($v){ if($null -eq $v){ 0 } else { [math]::Round([double]$v,2) } }
try {
  # 1. Membres des hiérarchies, avec leur parent
  $dims=@(
    @{ id='temps';   h='[Date Commande].[Calendrier]';       n='Temps';         niv='Année','Semestre','Trimestre','Mois' },
    @{ id='canal';   h='[Canal].[Canal]';                    n='Canal';         niv=,'Canal' },
    @{ id='lieu';    h='[Géographie Client].[Localisation]'; n='Localisation';  niv='Zone','Pays','Région' },
    @{ id='produit'; h='[Produit].[Catalogue]';              n='Produit';       niv='Catégorie','Sous-Catégorie' })
  $index=@{}; $sortie=@()
  foreach($d in $dims){
    $membres=@(); $rang=@{}
    for($i=0;$i -lt $d.niv.Count;$i++){
      $cs=Get-Cellules "WITH MEMBER [Measures].[Parent_] AS $($d.h).CurrentMember.Parent.UniqueName SELECT {[Measures].[Parent_]} ON 0, NONEMPTY($($d.h).[$($d.niv[$i])].Members,[Measures].[CA]) ON 1 FROM [Ventes]"
      for($k=0;$k -lt $cs.Axes[1].Positions.Count;$k++){
        $m=$cs.Axes[1].Positions[$k].Members[0]; $p=[string]$cs.Cells[0,$k].Value
        $rang[$m.UniqueName]=$membres.Count
        $membres+=,@($m.Caption,$m.UniqueName,$(if($i -eq 0){-1}else{$rang[$p]}),$i)
        if($i -gt 0 -and $null -eq $rang[$p]){ throw "Parent introuvable pour $($m.UniqueName)" }
      } }
    $index[$d.id]=$rang
    $sortie+=[ordered]@{ id=$d.id; nom=$d.n; hierarchie=$d.h; niveaux=@($d.niv); membres=$membres }
  }
  # 2. Cellules au grain mois x canal x région x sous-catégorie : mesures additives uniquement
  $jeu='CROSSJOIN([Date Commande].[Calendrier].[Mois].Members,[Canal].[Canal].[Canal].Members,[Géographie Client].[Localisation].[Région].Members'
  $cs=Get-Cellules "SELECT {[Measures].[CA],[Measures].[Marge Brute],[Measures].[Remises],[Measures].[Quantité]} ON 0, NON EMPTY $jeu,[Produit].[Catalogue].[Sous-Catégorie].Members) ON 1 FROM [Ventes]"
  $t=0.0,0.0,0.0,0.0
  $lignes=for($k=0;$k -lt $cs.Axes[1].Positions.Count;$k++){ $m=$cs.Axes[1].Positions[$k].Members
    $v=for($j=0;$j -lt 4;$j++){ $x=Get-Nombre $cs.Cells[$j,$k].Value; $t[$j]+=$x; $x.ToString($inv) }
    '['+((@($index.temps[$m[0].UniqueName],$index.canal[$m[1].UniqueName],$index.lieu[$m[2].UniqueName],$index.produit[$m[3].UniqueName])+$v) -join ',')+']' }
  # 3. Commandes au grain mois x canal x région : une commande a un seul mois, canal et client, mais plusieurs produits
  $cs=Get-Cellules "SELECT {[Measures].[Nombre de Commandes]} ON 0, NON EMPTY $jeu) ON 1 FROM [Ventes]"
  $nb=0; $cmd=for($k=0;$k -lt $cs.Axes[1].Positions.Count;$k++){ $m=$cs.Axes[1].Positions[$k].Members; $x=[int]$cs.Cells[0,$k].Value; $nb+=$x
    '['+(@($index.temps[$m[0].UniqueName],$index.canal[$m[1].UniqueName],$index.lieu[$m[2].UniqueName],$x) -join ',')+']' }
  # 4. Quotas par année, mois comparables et totaux de contrôle
  $cs=Get-Cellules 'SELECT {[Measures].[Ventes sur Quota],[Measures].[Quota]} ON 0, NONEMPTY([Date Commande].[Calendrier].[Année].Members,[Measures].[Quota]) ON 1 FROM [Ventes]'
  $quotas=@(for($k=0;$k -lt $cs.Axes[1].Positions.Count;$k++){ ,@($index.temps[$cs.Axes[1].Positions[$k].Members[0].UniqueName],(Get-Nombre $cs.Cells[0,$k].Value),(Get-Nombre $cs.Cells[1,$k].Value)) })
  $cs=Get-Cellules 'SELECT {[Measures].[CA]} ON 0, [Mois Comparables] ON 1 FROM [Ventes]'
  $comparables=@($cs.Axes[1].Positions | ForEach-Object { $index.temps[$_.Members[0].UniqueName] })
  $cs=Get-Cellules 'SELECT {[Measures].[CA],[Measures].[Marge Brute],[Measures].[Remises],[Measures].[Quantité],[Measures].[Nombre de Commandes],[Measures].[Clients Actifs]} ON 0 FROM [Ventes]'
  $attendu=0..5 | ForEach-Object { Get-Nombre $cs.Cells[$_].Value }
  for($j=0;$j -lt 4;$j++){ if([math]::Abs($t[$j]-$attendu[$j]) -gt 100){ throw "Écart entre l'extraction ($($t[$j])) et le cube ($($attendu[$j]))" } }
  if($nb -ne $attendu[4]){ throw "Écart sur les commandes : $nb au lieu de $($attendu[4])" }
  # 5. Fraîcheur et qualité, lues dans le journal de l'ETL
  $s=New-Object System.Data.SqlClient.SqlConnection "Server=$Serveur;Integrated Security=true;Database=Ventes_STG"; $s.Open()
  try { $q=$s.CreateCommand(); $q.CommandText='SELECT TOP 1 e.Fin, e.Statut, DATEDIFF(second,e.Debut,e.Fin), (SELECT COUNT(*) FROM etl.FichierTraite f WHERE f.IdExecution=e.IdExecution), (SELECT SUM(LignesRejetees) FROM etl.FichierTraite f WHERE f.IdExecution=e.IdExecution), (SELECT MAX(d.DateComplete) FROM Ventes_DW.dbo.FactVentes v JOIN Ventes_DW.dbo.DimDate d ON d.DateKey=v.DateCommandeKey) FROM etl.Execution e ORDER BY e.Debut DESC'
    $l=$q.ExecuteReader(); [void]$l.Read(); $etl=[ordered]@{ fin=([datetime]$l[0]).ToString('dd/MM/yyyy HH:mm',$inv); statut=[string]$l[1]; secondes=[int]$l[2]; fichiers=[int]$l[3]; rejets=[int]$l[4]; dernier=([datetime]$l[5]).ToString('dd/MM/yyyy',$inv) } } finally { $s.Close() }
  $meta=[ordered]@{ dims=$sortie; quotas=$quotas; comparables=$comparables; totaux=$attendu; etl=$etl; cube=$c.Cubes['Ventes'].LastProcessed.ToString('dd/MM/yyyy HH:mm',$inv) } | ConvertTo-Json -Depth 8 -Compress
  $json='{"meta":'+$meta+',"cellules":['+($lignes -join ',')+'],"commandes":['+($cmd -join ',')+']}'
  $html=[IO.File]::ReadAllText("$PSScriptRoot\modele_restitution.html",[Text.Encoding]::UTF8)
  if(-not $html.Contains('/*DONNEES*/')){ throw 'Repère /*DONNEES*/ absent du modèle' }
  $dossier="$r\05_Restitution_Web"; New-Item -ItemType Directory -Force $dossier | Out-Null
  [IO.File]::WriteAllText("$dossier\Explorateur_du_Cube.html",$html.Replace('/*DONNEES*/',$json.Replace('</','<\/')),(New-Object Text.UTF8Encoding $false))
  "Restitution web : $($lignes.Count) cellules, $nb commandes, totaux identiques au cube, $([int]((Get-Item "$dossier\Explorateur_du_Cube.html").Length/1KB)) Ko"
} finally { $c.Close() }
