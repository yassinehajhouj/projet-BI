<# Exporte les ventes d'AdventureWorks2022 en CSV mensuels : simule l'export mensuel d'un systeme de vente.
   Les referentiels (clients, produits...) sont lus directement dans la base par SSIS.
   Le fichier de test contient des lignes volontairement invalides, PRODUITES POUR LE TEST. #>
param([string]$Serveur='localhost')
$ErrorActionPreference='Stop'; $d="$(Split-Path $PSScriptRoot)\01_Dataset"; $utf=New-Object Text.UTF8Encoding $false
# Boucle compilee : beaucoup plus rapide qu'une boucle PowerShell sur 150 000 lignes
Add-Type -ReferencedAssemblies System.Data,System.Xml -TypeDefinition @'
using System; using System.Collections.Generic; using System.Data.SqlClient; using System.IO; using System.Linq; using System.Text;
public static class ExportCsv {
    public static string Executer(string connexion, string requete, string dossier, string type, string requeteMois) {
        // Le mois de chaque commande est lu a part : pas de jointure, donc aucune reserve de memoire demandee a SQL Server
        var moisDe = new Dictionary<int, string>();
        using (var c = new SqlConnection(connexion)) { c.Open(); using (var q = new SqlCommand(requeteMois, c)) using (var l = q.ExecuteReader()) while (l.Read()) moisDe[l.GetInt32(0)] = l.GetDateTime(1).ToString("yyyy-MM"); }
        var sorties = new Dictionary<string, StreamWriter>(); int lignes = 0;   // un fichier ouvert par mois : aucun tri demande a SQL Server
        using (var c = new SqlConnection(connexion)) { c.Open();
            using (var q = new SqlCommand(requete, c) { CommandTimeout = 600 }) using (var l = q.ExecuteReader()) try {
                string entete = string.Join(",", Enumerable.Range(0, l.FieldCount).Select(i => "\"" + l.GetName(i) + "\""));
                while (l.Read()) {
                    StreamWriter w; string mois = moisDe[l.GetInt32(0)];
                    if (!sorties.TryGetValue(mois, out w)) { w = new StreamWriter(Path.Combine(dossier, type + "_" + mois + ".csv"), false, new UTF8Encoding(false)); w.NewLine = "\r\n"; w.WriteLine(entete); sorties[mois] = w; }
                    w.WriteLine(string.Join(",", Enumerable.Range(0, l.FieldCount).Select(i => "\"" + Convert.ToString(l.GetValue(i), System.Globalization.CultureInfo.InvariantCulture).Replace("\"", "\"\"") + "\""))); lignes++;
                } } finally { foreach (var f in sorties.Values) f.Dispose(); } }
        return type + " : " + lignes + " lignes en " + sorties.Count + " fichiers";
    }
}
'@
function Export-Mois([string]$Type,[string]$Requete){
  $dos="$d\sources\$Type"; New-Item -ItemType Directory -Force $dos | Out-Null; Get-ChildItem $dos -Filter "${Type}_*.csv" | Remove-Item
  [ExportCsv]::Executer("Server=$Serveur;Database=AdventureWorks2022;Integrated Security=true",$Requete,$dos,$Type,'SELECT SalesOrderID, OrderDate FROM Sales.SalesOrderHeader')
}
Export-Mois 'commandes' "SELECT SalesOrderID, SalesOrderNumber, CONVERT(char(10),OrderDate,120) OrderDate, CONVERT(char(10),ShipDate,120) ShipDate, CONVERT(int,OnlineOrderFlag) OnlineOrderFlag, CustomerID, SalesPersonID, ShipToAddressID, TaxAmt, Freight FROM Sales.SalesOrderHeader ORDER BY SalesOrderID"
Export-Mois 'lignes' "SELECT SalesOrderID, SalesOrderDetailID, ProductID, SpecialOfferID, OrderQty, UnitPrice, UnitPriceDiscount FROM Sales.SalesOrderDetail ORDER BY SalesOrderID, SalesOrderDetailID OPTION (MAXDOP 1)"
New-Item -ItemType Directory -Force "$d\test_erreurs" | Out-Null
$t='"SalesOrderID","SalesOrderDetailID","ProductID","SpecialOfferID","OrderQty","UnitPrice","UnitPriceDiscount"',
   '"43659","un","776","1","1","2024.994","0"','"43659","900002","776","1","deux","2024.994","0"','"43659","900003","776","1","1","abc","0"','"43659","900004","776","1","1","2024.994","N/A"',
   '"43659","900005","776","1","1","-10.00","0"','"TEST_INCONNUE","900006","776","1","1","2024.994","0"'
[IO.File]::WriteAllText("$d\test_erreurs\lignes_9999-99_TEST.csv",($t -join "`r`n")+"`r`n",$utf); 'fichier de test : 6 lignes invalides'
