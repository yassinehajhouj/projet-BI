// Genere le projet SSIS (4 lecons + package final) avec l'API officielle Microsoft.SqlServer.Dts.
// Usage : GenererSSIS.exe <dossier_sortie> <serveur> <dossier_sources> <fournisseur_oledb>
using System;
using System.Collections.Generic;
using System.IO;
using Microsoft.SqlServer.Dts.Runtime;
using Microsoft.SqlServer.Dts.Pipeline.Wrapper;
using RW = Microsoft.SqlServer.Dts.Runtime.Wrapper;

static class P {
    static string Serveur, Sources, Fournisseur, Sortie;
    static readonly Application App = new Application();
    const string EnTeteLignes = "SalesOrderID,SalesOrderDetailID,ProductID,SpecialOfferID,OrderQty,UnitPrice,UnitPriceDiscount";
    const string EnTeteCmd = "SalesOrderID,SalesOrderNumber,OrderDate,ShipDate,OnlineOrderFlag,CustomerID,SalesPersonID,ShipToAddressID,TaxAmt,Freight";
    // Referentiels lus directement dans AdventureWorks2022 : table de staging, requete
    static readonly string[,] Referentiels = {
        {"Clients", "SELECT c.CustomerID, CONVERT(nvarchar(150), COALESCE(s.Name, CONCAT(p.FirstName, N' ', p.LastName))) AS NomClient, CASE WHEN c.StoreID IS NULL THEN 0 ELSE 1 END AS EstMagasin FROM Sales.Customer c LEFT JOIN Sales.Store s ON s.BusinessEntityID = c.StoreID LEFT JOIN Person.Person p ON p.BusinessEntityID = c.PersonID"},
        {"Adresses", "SELECT a.AddressID, a.PostalCode, a.City, CONVERT(nvarchar(3), sp.StateProvinceCode) AS StateProvinceCode, CONVERT(nvarchar(50), sp.Name) AS StateProvinceName, sp.TerritoryID FROM Person.Address a JOIN Person.StateProvince sp ON sp.StateProvinceID = a.StateProvinceID"},
        {"Produits", "SELECT ProductID, ProductNumber, CONVERT(nvarchar(50), Name) AS ProductName, Color, CONVERT(nvarchar(2), ProductLine) AS ProductLine, ListPrice, StandardCost, ProductSubcategoryID FROM Production.Product WHERE FinishedGoodsFlag = 1"},
        {"CoutsProduits", "SELECT ProductID, StartDate, EndDate, StandardCost FROM Production.ProductCostHistory"},
        {"Vendeurs", "SELECT s.BusinessEntityID, CONVERT(nvarchar(110), CONCAT(p.FirstName, N' ', p.LastName)) AS NomVendeur, e.JobTitle, s.TerritoryID FROM Sales.SalesPerson s JOIN Person.Person p ON p.BusinessEntityID = s.BusinessEntityID JOIN HumanResources.Employee e ON e.BusinessEntityID = s.BusinessEntityID"},
        {"QuotasVendeurs", "SELECT BusinessEntityID, QuotaDate, SalesQuota FROM Sales.SalesPersonQuotaHistory"},
        {"Promotions", "SELECT SpecialOfferID, Description, CONVERT(float, DiscountPct) AS DiscountPct, Type AS TypeOffre FROM Sales.SpecialOffer"},
        {"MotifsVente", "SELECT SalesReasonID, CONVERT(nvarchar(50), Name) AS MotifNom, CONVERT(nvarchar(50), ReasonType) AS ReasonType FROM Sales.SalesReason"},
        {"MotifsCommande", "SELECT SalesOrderID, SalesReasonID FROM Sales.SalesOrderHeaderSalesReason"}};

    static int Main(string[] a) {
        Sortie = a[0]; Serveur = a[1]; Sources = a[2]; Fournisseur = a[3];
        Directory.CreateDirectory(Sortie);
        string ispac = Path.Combine(Sortie, "Ventes_ETL.ispac");
        if (File.Exists(ispac)) File.Delete(ispac);
        using (Project prj = Project.CreateProject(ispac)) {
            prj.Name = "Ventes_ETL"; prj.ProtectionLevel = DTSProtectionLevel.DontSaveSensitive;
            Parameter s = prj.Parameters.Add("ServeurSQL", TypeCode.String); s.Value = Serveur; s.Description = "Instance SQL Server";
            Parameter d = prj.Parameters.Add("DossierSources", TypeCode.String); d.Value = Sources; d.Description = "Dossier 01_Dataset\\sources";
            Lecon(prj, "Lecon1_ETL_Base", false, false, false);
            Lecon(prj, "Lecon2_Boucle", true, false, false);
            Lecon(prj, "Lecon3_Journalisation", true, true, false);
            Lecon(prj, "Lecon4_Redirection_Erreurs", true, true, true);
            Final(prj);
            prj.Save();
        }
        Console.WriteLine("Projet genere : " + ispac); return 0;
    }

    static Package Nouveau(Project prj, string nom) {
        Package p = new Package(); prj.PackageItems.Add(p, nom + ".dtsx"); p = prj.PackageItems[nom + ".dtsx"].Package;
        p.Name = nom; p.LocaleID = 1033; p.ProtectionLevel = DTSProtectionLevel.DontSaveSensitive; p.DelayValidation = true;
        ConnectionManager c = p.Connections.Add("OLEDB"); c.Name = "CM_Ventes_STG";
        c.ConnectionString = "Data Source=" + Serveur + ";Initial Catalog=Ventes_STG;Provider=" + Fournisseur + ";Integrated Security=SSPI;Auto Translate=False;";
        c.Properties["ServerName"].SetExpression(c, "@[$Project::ServeurSQL]");
        p.Variables.Add("FichierCourant", false, "User", Path.Combine(Sources, "lignes\\lignes_2013-01.csv"));
        p.Variables.Add("LignesLues", false, "User", 0); p.Variables.Add("LignesRejetees", false, "User", 0);
        return p;
    }

    static void Verifier(Package p) {
        DTSExecResult r = p.Validate(p.Connections, p.Variables, null, null);
        Console.WriteLine(p.Name + " : validation " + r);
        foreach (DtsError e in p.Errors) Console.WriteLine("   ERREUR " + e.Source + " : " + e.Description);
        if (r != DTSExecResult.Success) Environment.ExitCode = 1;
    }

    // ---------- Lecons ----------
    static void Lecon(Project prj, string nom, bool boucle, bool journal, bool erreurs) {
        Package p = Nouveau(prj, nom);
        FichierPlat(p, "FF_LignesCommande", EnTeteLignes, Path.Combine(Sources, "lignes\\lignes_2013-01.csv"),
            boucle ? "@[User::FichierCourant]" : "@[$Project::DossierSources] + \"\\\\lignes\\\\lignes_2013-01.csv\"");
        Executable vider = Sql(p.Executables, "SQL - Vider la table", "TRUNCATE TABLE stg.LignesCommande;");
        Executable dernier = vider;
        if (erreurs) {   // la recherche d'une commande exige le chargement prealable de stg.Commandes
            FichierPlat(p, "FF_Commandes", EnTeteCmd, Path.Combine(Sources, "commandes\\commandes_2013-01.csv"), "@[User::FichierCourant]");
            Sql2(vider, "TRUNCATE TABLE stg.LignesCommande; TRUNCATE TABLE stg.Commandes;");
            ForEachLoop b0 = Boucle(p.Executables, "Boucle - Commandes", "commandes");
            FluxSimple(p, b0.Executables, "DFT - Commandes", "FF_Commandes", "stg.Commandes", true);
            Lier(p.PrecedenceConstraints, dernier, (Executable)b0); dernier = (Executable)b0;
        }
        Executables cible = p.Executables; ForEachLoop b = null;
        if (boucle) { b = Boucle(p.Executables, "Boucle - Lignes de commande", "lignes"); cible = b.Executables; }
        FluxLignes(p, cible, "DFT - Lignes de commande", erreurs);
        Executable suite = boucle ? (Executable)b : p.Executables["DFT - Lignes de commande"];
        Lier(p.PrecedenceConstraints, dernier, suite);
        if (erreurs) {
            Executable dr = SqlExec(p, p.Executables, "SQL - Décrire les rejets", "EXEC etl.DecrireRejets ?;", "System::ExecutionInstanceGUID");
            Lier(p.PrecedenceConstraints, suite, dr);
        }
        if (journal) Journal(p);
        Verifier(p);
    }

    // ---------- Package final ----------
    static void Final(Project prj) {
        Package p = Nouveau(prj, "Ventes_ETL_Complet");
        FichierPlat(p, "FF_Commandes", EnTeteCmd, Path.Combine(Sources, "commandes\\commandes_2013-01.csv"), "@[User::FichierCourant]");
        FichierPlat(p, "FF_LignesCommande", EnTeteLignes, Path.Combine(Sources, "lignes\\lignes_2013-01.csv"), "@[User::FichierCourant]");
        Executable debut = SqlExec(p, p.Executables, "SQL - Démarrer l'exécution", "EXEC etl.DebuterExecution ?, ?;", "System::ExecutionInstanceGUID", "System::PackageName");
        Sequence seq = (Sequence)p.Executables.Add("STOCK:SEQUENCE"); seq.Name = "Séquence - Référentiels";
        ConnectionManager aw = p.Connections.Add("OLEDB"); aw.Name = "CM_AdventureWorks";
        aw.ConnectionString = "Data Source=" + Serveur + ";Initial Catalog=AdventureWorks2022;Provider=" + Fournisseur + ";Integrated Security=SSPI;Auto Translate=False;";
        aw.Properties["ServerName"].SetExpression(aw, "@[$Project::ServeurSQL]");
        for (int i = 0; i < Referentiels.GetLength(0); i++) {
            string t = Referentiels[i, 0]; MainPipe m = Flux(seq.Executables, "DFT - " + t);
            Destination(p, m, SourceSql(p, m, Referentiels[i, 1]), "Destination - stg." + t, "stg." + t, null);
        }
        ForEachLoop b1 = Boucle(p.Executables, "Boucle - Commandes", "commandes");
        FluxSimple(p, b1.Executables, "DFT - Commandes", "FF_Commandes", "stg.Commandes", true);
        Suivi(p, b1, "DFT - Commandes", "commandes");
        ForEachLoop b2 = Boucle(p.Executables, "Boucle - Lignes de commande", "lignes");
        FluxLignes(p, b2.Executables, "DFT - Lignes de commande", true);
        Suivi(p, b2, "DFT - Lignes de commande", "lignes");
        Executable rej = SqlExec(p, p.Executables, "SQL - Décrire les rejets", "EXEC etl.DecrireRejets ?;", "System::ExecutionInstanceGUID");
        Executable dim = Sql(p.Executables, "SQL - Charger les dimensions", "EXEC Ventes_DW.dbo.ChargerDimensions;");
        Executable fai = Sql(p.Executables, "SQL - Charger les faits", "EXEC Ventes_DW.dbo.ChargerFaits;");
        Executable fin = SqlExec(p, p.Executables, "SQL - Terminer l'exécution", "EXEC etl.TerminerExecution ?, N'Succès';", "System::ExecutionInstanceGUID");
        Executable[] ordre = { debut, (Executable)seq, (Executable)b1, (Executable)b2, rej, dim, fai, fin };
        for (int i = 1; i < ordre.Length; i++) Lier(p.PrecedenceConstraints, ordre[i - 1], ordre[i]);
        DtsEventHandler h = (DtsEventHandler)p.EventHandlers.Add("OnError");
        SqlExec(p, h.Executables, "SQL - Marquer l'échec", "EXEC etl.TerminerExecution ?, N'Échec', ?;", "System::ExecutionInstanceGUID", "System::ErrorDescription");
        Journal(p);
        Verifier(p);
    }

    // ---------- Flux de controle ----------
    static Executable Sql(Executables e, string nom, string requete) {
        TaskHost t = (TaskHost)e.Add("STOCK:SQLTask"); t.Name = nom; t.DelayValidation = true;
        t.Properties["Connection"].SetValue(t, "CM_Ventes_STG"); Sql2(t, requete); return t;
    }
    static void Sql2(Executable e, string requete) { TaskHost t = (TaskHost)e; t.Properties["SqlStatementSource"].SetValue(t, requete); }
    static Executable SqlExec(Package p, Executables e, string nom, string requete, params string[] vars) {
        Executable x = Sql(e, nom, requete);
        var t = (Microsoft.SqlServer.Dts.Tasks.ExecuteSQLTask.ExecuteSQLTask)((TaskHost)x).InnerObject;
        for (int i = 0; i < vars.Length; i++) {
            var b = t.ParameterBindings.Add();
            b.DtsVariableName = vars[i]; b.ParameterName = i; b.ParameterDirection = Microsoft.SqlServer.Dts.Tasks.ExecuteSQLTask.ParameterDirections.Input;
            bool n = vars[i].StartsWith("User::Lignes"); b.DataType = n ? 3 : 130; b.ParameterSize = n ? -1 : 4000;
        }
        return x;
    }
    static void Suivi(Package p, ForEachLoop b, string flux, string type) {
        Executable s = SqlExec(p, b.Executables, "SQL - Tracer le fichier " + type,
            "INSERT etl.FichierTraite (IdExecution, Fichier, TypeFichier, LignesLues, LignesRejetees) VALUES (?, ?, N'" + type + "', ?, " + (type == "commandes" ? "0" : "?") + ");",
            type == "commandes" ? new[] { "System::ExecutionInstanceGUID", "User::FichierCourant", "User::LignesLues" }
                             : new[] { "System::ExecutionInstanceGUID", "User::FichierCourant", "User::LignesLues", "User::LignesRejetees" });
        Lier(b.PrecedenceConstraints, b.Executables[flux], s);
    }
    static void Lier(PrecedenceConstraints pc, Executable de, Executable vers) { pc.Add(de, vers).Value = DTSExecResult.Success; }
    static ForEachLoop Boucle(Executables e, string nom, string sousDossier) {
        ForEachLoop l = (ForEachLoop)e.Add("STOCK:FOREACHLOOP"); l.Name = nom; l.DelayValidation = true;
        ForEachEnumeratorInfo inf = App.ForEachEnumeratorInfos["Foreach File Enumerator"];
        ForEachEnumeratorHost h = inf.CreateNew(); h.CollectionEnumerator = false;
        h.Properties["Directory"].SetValue(h, Path.Combine(Sources, sousDossier)); h.Properties["FileSpec"].SetValue(h, "*.csv");
        h.Properties["FileNameRetrieval"].SetValue(h, 0); h.Properties["Recurse"].SetValue(h, false);   // 0 = chemin complet
        h.Properties["Directory"].SetExpression(h, "@[$Project::DossierSources] + \"\\\\" + sousDossier + "\"");
        l.ForEachEnumerator = h;
        ForEachVariableMapping m = l.VariableMappings.Add(); m.VariableName = "User::FichierCourant"; m.ValueIndex = 0;
        return l;
    }
    static void Journal(Package p) {
        LogProvider lp = p.LogProviders.Add("DTS.LogProviderSQLServer"); lp.Name = "Journal SQL Server"; lp.ConfigString = "CM_Ventes_STG";
        p.LoggingOptions.SelectedLogProviders.Add(lp); p.LoggingOptions.EventFilterKind = DTSEventFilterKind.Inclusion;
        p.LoggingOptions.EventFilter = new[] { "OnError", "OnWarning", "OnTaskFailed", "OnPreExecute", "OnPostExecute" };
        p.LoggingMode = DTSLoggingMode.Enabled;
    }

    // ---------- Connexions fichier plat ----------
    static void FichierPlat(Package p, string nom, string entete, string chemin, string expression) {
        ConnectionManager c = p.Connections.Add("FLATFILE"); c.Name = nom; c.ConnectionString = chemin; c.DelayValidation = true;
        c.Properties["Format"].SetValue(c, "Delimited"); c.Properties["ColumnNamesInFirstDataRow"].SetValue(c, true);
        c.Properties["TextQualifier"].SetValue(c, "\""); c.Properties["CodePage"].SetValue(c, 65001);
        c.Properties["Unicode"].SetValue(c, false); c.Properties["LocaleID"].SetValue(c, 1033);
        c.Properties["HeaderRowDelimiter"].SetValue(c, "\r\n"); c.Properties["RowDelimiter"].SetValue(c, "\r\n");
        var ff = (RW.IDTSConnectionManagerFlatFile100)c.InnerObject; string[] cols = entete.Split(',');
        for (int i = 0; i < cols.Length; i++) {
            var k = ff.Columns.Add(); k.ColumnType = "Delimited"; k.ColumnDelimiter = i == cols.Length - 1 ? "\r\n" : ",";
            k.DataType = RW.DataType.DT_WSTR; k.MaximumWidth = 50; k.TextQualified = true; ((RW.IDTSName100)k).Name = cols[i];
        }
        c.Properties["ConnectionString"].SetExpression(c, expression);
    }
    // ---------- Flux de donnees ----------
    static MainPipe Flux(Executables e, string nom) {
        TaskHost t = (TaskHost)e.Add("STOCK:PipelineTask"); t.Name = nom; t.DelayValidation = true; return (MainPipe)t.InnerObject;
    }
    static IDTSComponentMetaData100 Comp(MainPipe m, string type, string nom, out CManagedComponentWrapper w) {
        IDTSComponentMetaData100 c = m.ComponentMetaDataCollection.New(); c.ComponentClassID = App.PipelineComponentInfos[type].CreationName;
        w = c.Instantiate(); w.ProvideComponentProperties(); c.Name = nom.Replace(".", "_"); return c;
    }
    static void Connecter(Package p, IDTSComponentMetaData100 c, string cm) {
        c.RuntimeConnectionCollection[0].ConnectionManager = DtsConvert.GetExtendedInterface(p.Connections[cm]);
        c.RuntimeConnectionCollection[0].ConnectionManagerID = p.Connections[cm].ID;
    }
    static void Chemin(MainPipe m, IDTSOutput100 o, IDTSInput100 i) { m.PathCollection.New().AttachPathAndPropagateNotifications(o, i); }
    static IDTSOutput100 SortieErreur(IDTSComponentMetaData100 c) { foreach (IDTSOutput100 o in c.OutputCollection) if (o.IsErrorOut) return o; return null; }

    static IDTSOutput100 Source(Package p, MainPipe m, string cm) {
        CManagedComponentWrapper w; var c = Comp(m, "Flat File Source", "Source - Fichier CSV", out w); Connecter(p, c, cm);
        w.AcquireConnections(null); w.ReinitializeMetaData(); w.ReleaseConnections(); return c.OutputCollection[0];
    }
    static IDTSOutput100 SourceSql(Package p, MainPipe m, string requete) {
        CManagedComponentWrapper w; var c = Comp(m, "OLE DB Source", "Source - AdventureWorks", out w); Connecter(p, c, "CM_AdventureWorks");
        w.SetComponentProperty("AccessMode", 2); w.SetComponentProperty("SqlCommand", requete);   // 2 = requete SQL
        w.AcquireConnections(null); w.ReinitializeMetaData(); w.ReleaseConnections(); return c.OutputCollection[0];
    }
    static IDTSOutput100 Compter(MainPipe m, IDTSOutput100 o, string variable, string nom) {
        CManagedComponentWrapper w; var c = Comp(m, "Row Count", nom, out w); w.SetComponentProperty("VariableName", variable);
        Chemin(m, o, c.InputCollection[0]); return c.OutputCollection[0];
    }
    // colonnes : nom|expression|longueur
    static IDTSOutput100 Deriver(MainPipe m, IDTSOutput100 o, string nom, params string[] cols) {
        CManagedComponentWrapper w; var c = Comp(m, "Derived Column", nom, out w); Chemin(m, o, c.InputCollection[0]);
        foreach (string s in cols) {
            string[] x = s.Split('|');
            var k = w.InsertOutputColumnAt(c.OutputCollection[0].ID, c.OutputCollection[0].OutputColumnCollection.Count, x[0], "");
            k.SetDataTypeProperties(RW.DataType.DT_WSTR, int.Parse(x[2]), 0, 0, 0);
            k.ErrorRowDisposition = DTSRowDisposition.RD_FailComponent; k.TruncationRowDisposition = DTSRowDisposition.RD_FailComponent;
            w.SetOutputColumnProperty(c.OutputCollection[0].ID, k.ID, "Expression", x[1]);
            w.SetOutputColumnProperty(c.OutputCollection[0].ID, k.ID, "FriendlyExpression", x[1]);
        }
        return c.OutputCollection[0];
    }
    static void Destination(Package p, MainPipe m, IDTSOutput100 o, string nom, string table, Dictionary<string, string> renommer) {
        CManagedComponentWrapper w; var c = Comp(m, "OLE DB Destination", nom, out w); Connecter(p, c, "CM_Ventes_STG");
        w.SetComponentProperty("AccessMode", 3); w.SetComponentProperty("OpenRowset", "[" + table.Replace(".", "].[") + "]");
        w.SetComponentProperty("FastLoadOptions", "CHECK_CONSTRAINTS");
        w.AcquireConnections(null); w.ReinitializeMetaData(); w.ReleaseConnections();
        var inp = c.InputCollection[0]; Chemin(m, o, inp); var v = inp.GetVirtualInput();
        foreach (IDTSExternalMetadataColumn100 x in inp.ExternalMetadataColumnCollection) {
            string cherche = renommer != null && renommer.ContainsKey(x.Name) ? renommer[x.Name] : x.Name;
            foreach (IDTSVirtualInputColumn100 vc in v.VirtualInputColumnCollection) if (vc.Name == cherche) {
                var ic = w.SetUsageType(inp.ID, v, vc.LineageID, DTSUsageType.UT_READONLY);
                w.MapInputColumn(inp.ID, ic.ID, x.ID); break;
            }
        }
    }
    static void FluxSimple(Package p, Executables e, string nom, string cm, string table, bool fichier) {
        MainPipe m = Flux(e, nom); IDTSOutput100 o = Source(p, m, cm);
        if (fichier) { o = Compter(m, o, "User::LignesLues", "Compter les lignes lues"); o = Deriver(m, o, "Ajouter le fichier source", "FichierSource|(DT_WSTR,260)@[User::FichierCourant]|260"); }
        Destination(p, m, o, "Destination - " + table, table, null);
    }

    static void FluxLignes(Package p, Executables e, string nom, bool erreurs) {
        MainPipe m = Flux(e, nom); CManagedComponentWrapper w;
        IDTSOutput100 o = Compter(m, Source(p, m, "FF_LignesCommande"), "User::LignesLues", "Compter les lignes lues");
        o = Deriver(m, o, "Ajouter le fichier source", "FichierSource|(DT_WSTR,260)@[User::FichierCourant]|260");

        var conv = Comp(m, "Data Conversion", "Convertir les types", out w); Chemin(m, o, conv.InputCollection[0]);
        var inp = conv.InputCollection[0]; var v = inp.GetVirtualInput(); conv.LocaleID = 1033;
        DTSRowDisposition d = erreurs ? DTSRowDisposition.RD_RedirectRow : DTSRowDisposition.RD_FailComponent;
        foreach (string n in new[] { "SalesOrderDetailID", "OrderQty", "UnitPrice", "UnitPriceDiscount" }) {
            int lin = 0; foreach (IDTSVirtualInputColumn100 vc in v.VirtualInputColumnCollection) if (vc.Name == n) lin = vc.LineageID;
            w.SetUsageType(inp.ID, v, lin, DTSUsageType.UT_READONLY);
            var k = w.InsertOutputColumnAt(conv.OutputCollection[0].ID, conv.OutputCollection[0].OutputColumnCollection.Count, n + "_conv", "");
            if (n == "UnitPrice") k.SetDataTypeProperties(RW.DataType.DT_NUMERIC, 0, 19, 4, 0);
            else if (n == "UnitPriceDiscount") k.SetDataTypeProperties(RW.DataType.DT_NUMERIC, 0, 10, 4, 0);
            else k.SetDataTypeProperties(RW.DataType.DT_I4, 0, 0, 0, 0);
            k.ErrorRowDisposition = d; k.TruncationRowDisposition = d;
            w.SetOutputColumnProperty(conv.OutputCollection[0].ID, k.ID, "SourceInputColumnLineageID", lin);
        }
        o = conv.OutputCollection[0];
var ren = new Dictionary<string, string>(); foreach (string n in new[] { "SalesOrderDetailID", "OrderQty", "UnitPrice", "UnitPriceDiscount" }) ren[n] = n + "_conv";
        if (!erreurs) { Destination(p, m, o, "Destination - stg.LignesCommande", "stg.LignesCommande", ren); return; }

        var rejets = new List<IDTSOutput100>();
        rejets.Add(Deriver(m, SortieErreur(conv), "Motif - Conversion", "MotifRejet|\"Conversion impossible\"|100"));

        var cs = Comp(m, "Conditional Split", "Écarter les valeurs invalides", out w); Chemin(m, o, cs.InputCollection[0]);
        inp = cs.InputCollection[0]; v = inp.GetVirtualInput(); int lp = 0, lf = 0;
        foreach (IDTSVirtualInputColumn100 vc in v.VirtualInputColumnCollection) { if (vc.Name == "UnitPrice_conv") lp = vc.LineageID; if (vc.Name == "OrderQty_conv") lf = vc.LineageID; }
        w.SetUsageType(inp.ID, v, lp, DTSUsageType.UT_READONLY); w.SetUsageType(inp.ID, v, lf, DTSUsageType.UT_READONLY);
        var neg = w.InsertOutput(DTSInsertPlacement.IP_BEFORE, cs.OutputCollection[0].ID); neg.Name = "Valeur invalide"; neg.IsErrorOut = false;
        w.SetOutputProperty(neg.ID, "EvaluationOrder", 0);
        w.SetOutputProperty(neg.ID, "Expression", "#" + lp + " < 0 || #" + lf + " <= 0");
        w.SetOutputProperty(neg.ID, "FriendlyExpression", "UnitPrice_conv < 0 || OrderQty_conv <= 0");
        IDTSOutput100 bon = null; foreach (IDTSOutput100 x in cs.OutputCollection) if (!x.IsErrorOut && x.ID != neg.ID) bon = x;
        bon.Name = "Valeurs correctes";
        rejets.Add(Deriver(m, neg, "Motif - Valeur", "MotifRejet|\"Quantité ou prix invalide\"|100"));

        var lk = Comp(m, "Lookup", "Rechercher la commande", out w); Connecter(p, lk, "CM_Ventes_STG");
        w.SetComponentProperty("SqlCommand", "SELECT SalesOrderID FROM stg.Commandes"); w.SetComponentProperty("NoMatchBehavior", 1);
        w.AcquireConnections(null); w.ReinitializeMetaData(); w.ReleaseConnections();
        Chemin(m, bon, lk.InputCollection[0]); inp = lk.InputCollection[0]; v = inp.GetVirtualInput();
        foreach (IDTSVirtualInputColumn100 vc in v.VirtualInputColumnCollection) if (vc.Name == "SalesOrderID") {
            var ic = w.SetUsageType(inp.ID, v, vc.LineageID, DTSUsageType.UT_READONLY);
            w.SetInputColumnProperty(inp.ID, ic.ID, "JoinToReferenceColumn", "SalesOrderID"); break;
        }
        IDTSOutput100 match = null, sans = null;
        foreach (IDTSOutput100 x in lk.OutputCollection) { if (x.IsErrorOut) continue; if (x.Name.Contains("No Match")) sans = x; else match = x; }
        rejets.Add(Deriver(m, sans, "Motif - Commande inconnue", "MotifRejet|\"Commande inconnue\"|100"));
        Destination(p, m, match, "Destination - stg.LignesCommande", "stg.LignesCommande", ren);

        o = Union(m, rejets);
        o = Compter(m, o, "User::LignesRejetees", "Compter les rejets");
        o = Deriver(m, o, "Ajouter l'exécution", "IdExecution|(DT_WSTR,50)@[System::ExecutionInstanceGUID]|50");
        Destination(p, m, o, "Destination - err.RejetsLignesCommande", "err.RejetsLignesCommande", null);
    }
    static IDTSOutput100 Union(MainPipe m, List<IDTSOutput100> entrees) {
        CManagedComponentWrapper w; var c = Comp(m, "Union All", "Réunir les rejets", out w); var sortie = c.OutputCollection[0];
        var ids = new Dictionary<string, int>(); string garde = "," + EnTeteLignes + ",FichierSource,ErrorCode,ErrorColumn,MotifRejet,";
        for (int i = 0; i < entrees.Count; i++) {
            IDTSInput100 inp = c.InputCollection[i];
            Chemin(m, entrees[i], inp);   // un nouvel input libre est cree automatiquement a chaque connexion
            // Union All peut creer et associer lui-meme les colonnes : on reutilise l'existant
            foreach (IDTSOutputColumn100 oc in sortie.OutputColumnCollection) ids[oc.Name] = oc.LineageID;
            var v = inp.GetVirtualInput();
            foreach (IDTSVirtualInputColumn100 vc in v.VirtualInputColumnCollection) {
                if (vc.UsageType != DTSUsageType.UT_IGNORED || !garde.Contains("," + vc.Name + ",")) continue;
                if (!ids.ContainsKey(vc.Name)) {
                    var k = sortie.OutputColumnCollection.New(); k.Name = vc.Name;
                    k.SetDataTypeProperties(vc.DataType, vc.Length, vc.Precision, vc.Scale, vc.CodePage); ids[vc.Name] = k.LineageID;
                }
                var ic = w.SetUsageType(inp.ID, v, vc.LineageID, DTSUsageType.UT_READONLY);
                w.SetInputColumnProperty(inp.ID, ic.ID, "OutputColumnLineageID", ids[vc.Name]);
            }
        }
        return sortie;
    }
}
