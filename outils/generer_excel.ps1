<# Cree le classeur Exploration_Cube_Excel.xlsx : tableaux croises dynamiques connectes en direct au cube. Excel requis. #>
param([string]$Serveur='localhost',[string]$DossierImages)
$ErrorActionPreference='Stop'; $sortie="$(Split-Path $PSScriptRoot)\04_SSAS\Exploration_Cube_Excel.xlsx"
$x=New-Object -ComObject Excel.Application; $x.Visible=$false; $x.DisplayAlerts=$false; $x.SheetsInNewWorkbook=1
try {
  $wb=$x.Workbooks.Add(); $script:n=0
  function Get-Cx([string]$Nom,[string]$Desc,[string]$Role){
    $cs="OLEDB;Provider=MSOLAP;Integrated Security=SSPI;Persist Security Info=True;Data Source=$Serveur;Initial Catalog=Ventes_OLAP"; if($Role){ $cs+=";Roles=$Role" }
    $wb.Connections.Add2($Nom,$Desc,$cs,'Ventes',1) }
  function Add-Tcd($Cx,[string]$Feuille,[string]$Titre,[string]$Ligne,[string[]]$Mesures,[string]$Colonne,[string]$Tri,[string[]]$Kpi){
    if($script:n){ $f=$wb.Worksheets.Add([Type]::Missing,$wb.Worksheets.Item($wb.Worksheets.Count)) } else { $f=$wb.Worksheets.Item(1) }; $script:n++
    $f.Name=$Feuille; $f.Range('A1').Value2=$Titre; $f.Range('A1').Font.Bold=$true; $f.Range('A1').Font.Size=14
    $t=$wb.PivotCaches().Create(2,$Cx,6).CreatePivotTable($f.Range('A3'),"TCD_$($script:n)")
    $t.CubeFields.Item($Ligne).Orientation=1; if($Colonne){ $t.CubeFields.Item($Colonne).Orientation=2 }
    foreach($m in $Mesures){ [void]$t.AddDataField($t.CubeFields.Item($m)) }
    $t.CompactLayoutRowHeader='Axe'; $t.TableStyle2='PivotStyleMedium2'
    if($Tri){ $t.PivotFields($Tri).AutoSort(2,$Mesures[0]) }
    [void]$f.Columns.AutoFit(); $f.Columns.Item(1).ColumnWidth=[Math]::Max(26,$f.Columns.Item(1).ColumnWidth); $f.Activate(); $x.ActiveWindow.DisplayGridlines=$false
    $f }
  $cx=Get-Cx 'Ventes_OLAP' 'Cube Ventes' ''; $e=Get-Cx 'Ventes_OLAP_Europe' 'Role Responsable Europe' 'Responsable Europe'
  $M='[Measures].'
  $f=Add-Tcd $cx 'Ventes mensuelles' "Chiffre d'affaires par mois et par année" '[Date Commande].[Nom du Mois]' @("$M[CA]") '[Date Commande].[Année]'
  $g=$f.Shapes.AddChart2(201,51,$f.Range('H3').Left,$f.Range('H3').Top,620,300).Chart; $g.SetSourceData($f.PivotTables(1).TableRange1); $g.HasTitle=$true; $g.ChartTitle.Text="Chiffre d'affaires mensuel (USD)"
  [void](Add-Tcd $cx 'Canaux' 'Ventes et marge par canal' '[Canal].[Canal]' @("$M[CA]","$M[Marge Brute]","$M[Taux de Marge]","$M[Nombre de Commandes]","$M[Panier Moyen]"))
  [void](Add-Tcd $cx 'Produits' 'Ventes et marge par catégorie de produits' '[Produit].[Catalogue]' @("$M[CA]","$M[Marge Brute]","$M[Taux de Marge]","$M[Part du CA]","$M[Quantité]") '' '[Produit].[Catalogue].[Catégorie]')
  $r=Add-Tcd $cx 'Régions' 'Ventes et marge par zone et par pays' '[Géographie Client].[Localisation]' @("$M[CA]","$M[Taux de Marge]","$M[Part En Ligne]","$M[Clients Actifs]","$M[Panier Moyen]")
  $r.PivotTables(1).PivotFields('[Géographie Client].[Localisation].[Zone]').DrilledDown=$true
  [void](Add-Tcd $cx 'Vendeurs' 'Ventes et quotas des vendeurs' '[Vendeur].[Vendeur]' @("$M[Ventes sur Quota]","$M[Quota]","$M[Atteinte Quota]") '' '[Vendeur].[Vendeur].[Vendeur]')
  [void](Add-Tcd $cx 'KPI' 'Indicateurs clés : valeur et état' '[Date Commande].[Année]' @("$M[Croissance CA]","$M[KPI Ventes Status]","$M[Taux de Marge]","$M[KPI Marge Status]","$M[Part En Ligne]","$M[KPI Vente en Ligne Status]","$M[Atteinte Quota]","$M[KPI Quotas Vendeurs Status]"))
  # Etats des KPI (-1, 0, 1) affiches en feux tricolores
  $k=$wb.Worksheets.Item('KPI'); $u=$k.PivotTables(1).DataBodyRange
  foreach($i in 2,4,6,8){ $z=$u.Columns.Item($i); $ic=$z.FormatConditions.AddIconSetCondition(); $ic.IconSet=$wb.IconSets.Item(4); $ic.ShowIconOnly=$true
    foreach($n in 2,3){ $ic.IconCriteria.Item($n).Type=0; $ic.IconCriteria.Item($n).Value=$n-2; $ic.IconCriteria.Item($n).Operator=7 }; $z.HorizontalAlignment=-4108 }
  $r=Add-Tcd $e 'Rôle Europe' 'Même analyse avec le rôle Responsable Europe' '[Géographie Client].[Localisation]' @("$M[CA]","$M[Taux de Marge]","$M[Part En Ligne]","$M[Clients Actifs]")
  $r.PivotTables(1).PivotFields('[Géographie Client].[Localisation].[Zone]').DrilledDown=$true
  foreach($f in $wb.Worksheets){ [void]$f.Columns.AutoFit(); $f.Columns.Item(1).ColumnWidth=30 }
  $wb.Worksheets.Item(1).Activate(); $wb.SaveAs($sortie,51); "Classeur genere : $sortie"
  if($DossierImages){ New-Item -ItemType Directory -Force $DossierImages | Out-Null; $x.Visible=$true
    foreach($f in $wb.Worksheets){ for($k=1;$k -le 6;$k++){ try {   # Excel refuse parfois une copie quand il est occupe
      $f.Activate(); $u=$f.PivotTables(1).TableRange2; $z=$f.Range($f.Range('A1'),$f.Cells.Item($u.Row+$u.Rows.Count,$u.Column+$u.Columns.Count-1))
      if($f.Name -eq 'Ventes mensuelles'){ $z=$f.Range('A1:R20') }
      Start-Sleep -Milliseconds (700*$k); [void]$z.CopyPicture(1,2); $co=$f.ChartObjects().Add(0,600,$z.Width*1.6,$z.Height*1.6); [void]$co.Activate(); $co.Chart.ChartArea.Format.Line.Visible=0; Start-Sleep -Milliseconds 500; [void]$co.Chart.Paste()
      $co.Chart.Shapes.Item(1).Width=$z.Width*1.6; [void]$co.Chart.Export("$DossierImages\$($f.Name).png",'PNG'); [void]$co.Delete(); break } catch { if($k -eq 6){ throw }; Start-Sleep 2 } } } }
  $wb.Close($false)
} catch { Write-Host "ERREUR ligne $($_.InvocationInfo.ScriptLineNumber) : $($_.Exception.Message)" -ForegroundColor Red; exit 1 }
finally { try { $x.Quit() } catch {}; [void][Runtime.InteropServices.Marshal]::ReleaseComObject($x) }
