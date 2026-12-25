// Construit, deploie et traite le cube multidimensionnel avec AMO, puis exporte les fichiers du projet Visual Studio.
// Usage : GenererSSAS.exe <serveur_ssas> <serveur_sql> <fournisseur_oledb> <calculs.mdx> <dossier_projet>
using System; using System.Collections.Generic; using System.Data; using System.Data.OleDb; using System.Data.SqlClient;
using System.IO; using System.Linq; using System.Text; using System.Xml; using Microsoft.AnalysisServices;

static class P {
    static Database db; static DataSourceView dsv; static Cube cube;
    // francais -> anglais, utilise pour les traductions (lecon 9)
    static readonly Dictionary<string, string> EN = new Dictionary<string, string>();
    static void T(string s) { foreach (var x in s.Split(';')) { var k = x.Split('='); EN[k[0].Trim()] = k[1].Trim(); } }
    static string En(string fr) { string e; if (!EN.TryGetValue(fr, out e)) throw new Exception("Traduction manquante : " + fr); return e; }

    static int Main(string[] a) {
        T("Date=Date;Mois=Month;Trimestre=Quarter;Semestre=Half Year;Année=Year;Nom du Mois=Month Name;Jour de Semaine=Weekday;Type de Jour=Day Type;Calendrier=Calendar;Date Commande=Order Date;Date Expédition=Ship Date");
        T("Client=Customer;Clé Géographie=Geography Key;Type de Client=Customer Type;Fidélité=Loyalty;Segment de Valeur=Value Segment;Commandes du Client=Customer Orders;Géographie Client=Customer Geography;Code Postal=Postal Code;Ville=City;État=State;Région=Region;Pays=Country;Zone=Area;Localisation=Location");
        T("Produit=Product;Catégorie=Category;Sous-Catégorie=Subcategory;Couleur=Color;Gamme=Product Line;Tranche de Prix=Price Range;Catalogue=Catalog;Vendeur=Salesperson;Fonction=Job Title;Zone Vendeur=Sales Area;Équipe=Sales Team");
        T("Canal=Channel;Promotion=Promotion;Type de Promotion=Promotion Type;Offres=Offers;Motif Achat=Purchase Reason;Motif=Reason;Type de Motif=Reason Type;Commande=Order;Taille de Commande=Order Size");
        T("Ventes=Sales;Commandes=Orders;Quotas=Quotas;Motifs=Reasons;Comptage Commandes=Order Count;Comptage Clients=Customer Count;CA=Sales Amount;Montant Brut=Gross Amount;Remises=Discounts;Coût des Ventes=Cost of Sales;Marge Brute=Gross Margin;Quantité=Quantity;Commandes Distinctes=Distinct Orders;Clients Distincts=Distinct Customers;Fret=Freight;Taxes=Tax;Nombre de Motifs=Number of Reasons;Quota=Sales Quota;Ventes sur Quota=Sales vs Quota");
        T("Nombre de Commandes=Number of Orders;Clients Actifs=Active Customers;Taux de Marge=Margin Rate;Taux de Remise=Discount Rate;Panier Moyen=Average Order Value;CA par Client=Sales per Customer;Part du CA=Sales Share;CA En Ligne=Online Sales;CA Revendeurs=Reseller Sales;Part En Ligne=Online Share;CA N-1=Prior Year Sales;CA Comparable=Comparable Sales;Croissance CA=Sales Growth;CA Cumulé=Sales YTD;Atteinte Quota=Quota Attainment;Objectif CA=Sales Target;Atteinte Objectif CA=Sales Target Achievement;Objectif Marge=Margin Target;Objectif En Ligne=Online Target");

        var srv = new Server(); srv.Connect("Data Source=" + a[0]);
        if (srv.ServerMode != ServerMode.Multidimensional) throw new Exception("L'instance SSAS n'est pas en mode multidimensionnel : " + srv.ServerMode);
        var vieux = srv.Databases.FindByName("Ventes_OLAP"); if (vieux != null) vieux.Drop();
        db = srv.Databases.Add("Ventes_OLAP", "Ventes_OLAP"); db.Language = 1036; db.Collation = "French_CI_AS";
        var ds = db.DataSources.Add("DS_Ventes_DW", "DS_Ventes_DW");
        ds.ConnectionString = "Provider=" + a[2] + ";Data Source=" + a[1] + ";Integrated Security=SSPI;Initial Catalog=Ventes_DW";
        ds.ImpersonationInfo = new ImpersonationInfo(ImpersonationMode.ImpersonateServiceAccount);
        Vue(a[1]); Dimensions(); Cube_(File.ReadAllText(a[3], Encoding.UTF8)); Roles();
        var err = new ValidationErrorCollection(); db.Validate(err, true, ServerEdition.Developer64);
        foreach (ValidationError e in err) Console.WriteLine("VALIDATION " + e.ErrorText);
        db.Update(UpdateOptions.ExpandFull); Console.WriteLine("Cube deploye.");
        db.Process(ProcessType.ProcessFull); Console.WriteLine("Cube traite : " + db.Cubes[0].State);
        Exporter(a[4], a[0]); srv.Disconnect(); return 0;
    }

    static void Vue(string sql) {
        string[] tables = { "DimDate", "DimGeographie", "DimClient", "DimVendeur", "DimProduit", "DimPromotion", "DimCanal", "DimMotif", "FactCommandes", "FactVentes", "FactMotifs", "FactQuotas" };
        var s = new DataSet("DSV_Ventes"); s.Locale = new System.Globalization.CultureInfo("fr-FR");
        using (var c = new SqlConnection("Server=" + sql + ";Database=Ventes_DW;Integrated Security=true")) foreach (var t in tables) {
            var da = new SqlDataAdapter("SELECT * FROM dbo." + t, c); var dt = da.FillSchema(s, SchemaType.Source, t)[0]; dt.TableName = "dbo_" + t;
            dt.ExtendedProperties["TableType"] = "Table"; dt.ExtendedProperties["DbSchemaName"] = "dbo"; dt.ExtendedProperties["DbTableName"] = t; dt.ExtendedProperties["FriendlyName"] = t;
            foreach (DataColumn k in dt.Columns) { k.ExtendedProperties["DbColumnName"] = k.ColumnName; k.ExtendedProperties["FriendlyName"] = k.ColumnName; k.AutoIncrement = false; k.ReadOnly = false; }
            for (int i = dt.Constraints.Count - 1; i >= 0; i--) { var u = dt.Constraints[i] as UniqueConstraint; if (u != null && !u.IsPrimaryKey) dt.Constraints.RemoveAt(i); }
        }
        Action<string, string, string, string> rel = (f, fc, d, dc) => { s.Relations.Add(new DataRelation(f + "_" + fc, s.Tables["dbo_" + d].Columns[dc], s.Tables["dbo_" + f].Columns[fc], true)); };
        rel("DimClient", "GeographieKey", "DimGeographie", "GeographieKey");
        foreach (var f in new[] { "FactCommandes", "FactVentes" }) {
            rel(f, "DateCommandeKey", "DimDate", "DateKey"); rel(f, "DateExpeditionKey", "DimDate", "DateKey");
            rel(f, "ClientKey", "DimClient", "ClientKey"); rel(f, "VendeurKey", "DimVendeur", "VendeurKey"); rel(f, "CanalKey", "DimCanal", "CanalKey");
        }
        rel("FactVentes", "CommandeKey", "FactCommandes", "CommandeKey"); rel("FactVentes", "ProduitKey", "DimProduit", "ProduitKey"); rel("FactVentes", "PromotionKey", "DimPromotion", "PromotionKey");
        rel("FactMotifs", "CommandeKey", "FactCommandes", "CommandeKey"); rel("FactMotifs", "MotifKey", "DimMotif", "MotifKey");
        rel("FactQuotas", "VendeurKey", "DimVendeur", "VendeurKey"); rel("FactQuotas", "DateQuotaKey", "DimDate", "DateKey");
        dsv = db.DataSourceViews.Add("DSV_Ventes", "DSV_Ventes"); dsv.DataSourceID = "DS_Ventes_DW"; dsv.Schema = s;
    }

    // ---------- Dimensions ----------
    static DataItem Item(string table, string col) {
        var c = dsv.Schema.Tables["dbo_" + table].Columns[col]; if (c == null) throw new Exception(table + "." + col);
        var i = new DataItem("dbo_" + table, col, OleDbTypeConverter.GetRestrictedOleDbType(c.DataType));
        if (c.DataType == typeof(string)) i.DataSize = c.MaxLength; return i;
    }
    static Dimension Dim(string nom, string table, DimensionType type) {
        var d = db.Dimensions.Add(nom, nom); d.Type = type; d.Source = new DataSourceViewBinding("DSV_Ventes"); d.StorageMode = DimensionStorageMode.Molap;
        d.Translations.Add(new Translation(1033, En(nom))); return d;
    }
    static DimensionAttribute Attr(Dimension d, string table, string nom, string cles, string libelle, AttributeType type = AttributeType.Regular, bool visible = true) {
        var x = d.Attributes.Add(nom, nom); foreach (var k in cles.Split(',')) x.KeyColumns.Add(Item(table, k));
        x.NameColumn = Item(table, libelle); x.NameColumn.DataType = OleDbType.WChar; if (x.NameColumn.DataSize <= 0) x.NameColumn.DataSize = 50;
        x.Type = type; x.OrderBy = OrderBy.Key; x.AttributeHierarchyVisible = visible; x.Translations.Add(new AttributeTranslation(1033, En(nom))); return x;
    }
    static void Cle(Dimension d, DimensionAttribute k, params string[] directs) { k.Usage = AttributeUsage.Key; foreach (var r in directs) Rel(d, k.ID, r); }
    static void Rel(Dimension d, string de, string vers, bool rigide = false) {
        d.Attributes[de].AttributeRelationships.Add(new AttributeRelationship(vers) { Name = vers, RelationshipType = rigide ? RelationshipType.Rigid : RelationshipType.Flexible });
    }
    static void Hier(Dimension d, string nom, params string[] niveaux) {
        var h = d.Hierarchies.Add(nom, nom); h.Translations.Add(new Translation(1033, En(nom)));
        foreach (var n in niveaux) { var l = h.Levels.Add(n); l.SourceAttributeID = n; l.Translations.Add(new Translation(1033, En(n))); }
    }
    static void Dimensions() {
        string t = "DimDate"; var d = Dim("Date", t, DimensionType.Time);
        var k = Attr(d, t, "Date", "DateKey", "LibelleDate", AttributeType.Date);
        Attr(d, t, "Mois", "MoisCle", "LibelleMois", AttributeType.Months); Attr(d, t, "Trimestre", "TrimestreCle", "LibelleTrimestre", AttributeType.Quarters);
        Attr(d, t, "Semestre", "SemestreCle", "LibelleSemestre", AttributeType.HalfYears); Attr(d, t, "Année", "Annee", "Annee", AttributeType.Years);
        Attr(d, t, "Nom du Mois", "NumMois", "NomMois", AttributeType.MonthOfYear); Attr(d, t, "Jour de Semaine", "NumJourSemaine", "NomJour", AttributeType.DayOfWeek); Attr(d, t, "Type de Jour", "TypeJour", "TypeJour");
        Cle(d, k); Rel(d, "Date", "Mois", true); Rel(d, "Date", "Jour de Semaine", true); Rel(d, "Jour de Semaine", "Type de Jour", true);
        Rel(d, "Mois", "Trimestre", true); Rel(d, "Mois", "Nom du Mois", true); Rel(d, "Trimestre", "Semestre", true); Rel(d, "Semestre", "Année", true);
        Hier(d, "Calendrier", "Année", "Semestre", "Trimestre", "Mois", "Date");

        t = "DimGeographie"; d = Dim("Géographie Client", t, DimensionType.Geography);
        k = Attr(d, t, "Code Postal", "GeographieKey", "CodePostal", AttributeType.PostalCode);
        Attr(d, t, "Ville", "Ville,CodeEtat", "Ville", AttributeType.City); Attr(d, t, "État", "CodeEtat", "NomEtat", AttributeType.StateOrProvince).OrderBy = OrderBy.Name;
        Attr(d, t, "Région", "Region", "Region"); var py = Attr(d, t, "Pays", "Pays", "Pays", AttributeType.Country); py.Translations[0].CaptionColumn = Item(t, "PaysEN"); Attr(d, t, "Zone", "Zone", "Zone");
        Cle(d, k, "Ville"); Rel(d, "Ville", "État"); Rel(d, "État", "Région"); Rel(d, "Région", "Pays"); Rel(d, "Pays", "Zone"); Hier(d, "Localisation", "Zone", "Pays", "Région", "État", "Ville", "Code Postal");

        t = "DimClient"; d = Dim("Client", t, DimensionType.Customers);
        k = Attr(d, t, "Client", "ClientKey", "LibelleClient"); k.OrderBy = OrderBy.Name;
        Attr(d, t, "Clé Géographie", "GeographieKey", "GeographieKey", AttributeType.Regular, false);
        Attr(d, t, "Type de Client", "TypeClient", "TypeClient"); Attr(d, t, "Fidélité", "Fidelite", "Fidelite"); Attr(d, t, "Segment de Valeur", "SegmentOrdre", "SegmentValeur"); Attr(d, t, "Commandes du Client", "NbCommandes", "NbCommandes");
        Cle(d, k, "Clé Géographie", "Type de Client", "Segment de Valeur", "Commandes du Client"); Rel(d, "Commandes du Client", "Fidélité");

        t = "DimProduit"; d = Dim("Produit", t, DimensionType.Products);
        k = Attr(d, t, "Produit", "ProduitKey", "NomProduit", AttributeType.Product); k.OrderBy = OrderBy.Name;
        var sc = Attr(d, t, "Sous-Catégorie", "SousCategorieCode", "SousCategorieFR"); sc.OrderBy = OrderBy.Name; sc.Translations[0].CaptionColumn = Item(t, "SousCategorieEN");
        var c = Attr(d, t, "Catégorie", "CategorieFR", "CategorieFR", AttributeType.ProductCategory); c.Translations[0].CaptionColumn = Item(t, "CategorieEN");
        var co = Attr(d, t, "Couleur", "CouleurFR", "CouleurFR"); co.Translations[0].CaptionColumn = Item(t, "CouleurEN");
        Attr(d, t, "Gamme", "Gamme", "Gamme"); Attr(d, t, "Tranche de Prix", "TranchePrixOrdre", "TranchePrix");
        Cle(d, k, "Sous-Catégorie", "Couleur", "Gamme", "Tranche de Prix"); Rel(d, "Sous-Catégorie", "Catégorie"); Hier(d, "Catalogue", "Catégorie", "Sous-Catégorie", "Produit");

        t = "DimVendeur"; d = Dim("Vendeur", t, DimensionType.Regular);
        k = Attr(d, t, "Vendeur", "VendeurKey", "NomVendeur"); k.OrderBy = OrderBy.Name; Attr(d, t, "Fonction", "Fonction", "Fonction"); Attr(d, t, "Zone Vendeur", "Zone", "Zone");
        Cle(d, k, "Fonction", "Zone Vendeur"); Hier(d, "Équipe", "Zone Vendeur", "Vendeur");

        t = "DimPromotion"; d = Dim("Promotion", t, DimensionType.Promotion); k = Attr(d, t, "Promotion", "PromotionKey", "LibellePromotion"); Attr(d, t, "Type de Promotion", "TypePromotion", "TypePromotion");
        Cle(d, k, "Type de Promotion"); Hier(d, "Offres", "Type de Promotion", "Promotion");
        t = "DimCanal"; d = Dim("Canal", t, DimensionType.Regular); k = Attr(d, t, "Canal", "CanalKey", "LibelleCanal"); k.Translations[0].CaptionColumn = Item(t, "LibelleCanalEN"); Cle(d, k);
        t = "DimMotif"; d = Dim("Motif Achat", t, DimensionType.Regular); k = Attr(d, t, "Motif", "MotifKey", "LibelleMotif"); Attr(d, t, "Type de Motif", "TypeMotif", "TypeMotif"); Cle(d, k, "Type de Motif");

        // Dimension de faits (degeneree) : attributs portes par la commande elle-meme
        t = "FactCommandes"; d = Dim("Commande", t, DimensionType.Regular);
        k = Attr(d, t, "Commande", "CommandeKey", "NumeroCommande"); Attr(d, t, "Taille de Commande", "TailleOrdre", "TailleCommande"); Cle(d, k, "Taille de Commande");
    }

    // ---------- Cube ----------
    static MeasureGroup MG(string nom, string table) {
        bool ventes = table == "FactVentes";
        var g = cube.MeasureGroups.Add(nom, nom); g.StorageMode = StorageMode.Molap; g.ProcessingMode = ProcessingMode.Regular; g.IgnoreUnrelatedDimensions = ventes; /* sinon le fret ou le quota global serait repete pour chaque produit */ g.Translations.Add(new Translation(1033, En(nom)));
        var p = g.Partitions.Add(nom, nom); p.Source = new DsvTableBinding("DSV_Ventes", "dbo_" + table); p.StorageMode = StorageMode.Molap;
        if (table == "FactQuotas") { Reg(g, table, "Date Commande", "Date", "DateQuotaKey"); Reg(g, table, "Vendeur", "Vendeur", "VendeurKey"); return g; }
        if (table == "FactMotifs") { Reg(g, table, "Commande", "Commande", "CommandeKey"); Reg(g, table, "Motif Achat", "Motif", "MotifKey"); return g; }
        Reg(g, table, "Date Commande", "Date", "DateCommandeKey"); Reg(g, table, "Date Expédition", "Date", "DateExpeditionKey");
        Reg(g, table, "Client", "Client", "ClientKey"); Reg(g, table, "Vendeur", "Vendeur", "VendeurKey"); Reg(g, table, "Canal", "Canal", "CanalKey");
        if (ventes) { Reg(g, table, "Commande", "Commande", "CommandeKey"); Reg(g, table, "Produit", "Produit", "ProduitKey"); Reg(g, table, "Promotion", "Promotion", "PromotionKey"); }
        else { var fd = new DegenerateMeasureGroupDimension("Commande"); g.Dimensions.Add(fd); Gran(fd, table, "Commande", "CommandeKey"); }
        var r = new ReferenceMeasureGroupDimension { CubeDimensionID = "Géographie Client", IntermediateCubeDimensionID = "Client", IntermediateGranularityAttributeID = "Clé Géographie", Materialization = ReferenceDimensionMaterialization.Regular };
        g.Dimensions.Add(r); Gran(r, null, "Code Postal", null);
        g.Dimensions.Add(new ManyToManyMeasureGroupDimension { CubeDimensionID = "Motif Achat", MeasureGroupID = "Motifs" });   // une commande peut avoir plusieurs motifs
        return g;
    }
    static void Reg(MeasureGroup g, string table, string cubeDim, string attr, string col) { var m = new RegularMeasureGroupDimension(cubeDim); g.Dimensions.Add(m); Gran(m, table, attr, col); }
    static void Gran(RegularMeasureGroupDimension m, string table, string attr, string col) {
        var x = m.Attributes.Add(attr); x.Type = MeasureGroupAttributeType.Granularity;
        if (col != null) x.KeyColumns.Add(Item(table, col));
        else foreach (DataItem i in db.Dimensions["Géographie Client"].Attributes[attr].KeyColumns) x.KeyColumns.Add(i.Clone());
    }
    static void Mes(MeasureGroup g, string table, string nom, string col, AggregationFunction f, string format, OleDbType type, bool visible = true) {
        var m = g.Measures.Add(nom, nom); m.AggregateFunction = f; m.FormatString = format; m.Visible = visible; m.Translations.Add(new Translation(1033, En(nom)));
        if (col == null) { m.Source = new DataItem(new RowBinding("dbo_" + table), OleDbType.Integer); m.DataType = MeasureDataType.Integer; return; }
        m.Source = Item(table, col); if (f == AggregationFunction.DistinctCount) { m.DataType = MeasureDataType.Integer; return; }
        m.Source.DataType = type; m.DataType = type == OleDbType.Double ? MeasureDataType.Double : type == OleDbType.Currency ? MeasureDataType.Currency : MeasureDataType.BigInt;
    }
    static void Cube_(string mdx) {
        cube = db.Cubes.Add("Ventes", "Ventes"); cube.Source = new DataSourceViewBinding("DSV_Ventes"); cube.Language = 1036; cube.Collation = "French_CI_AS"; cube.StorageMode = StorageMode.Molap;
        cube.Translations.Add(new Translation(1033, "Sales"));
        Action<string, string> cd = (n, dim) => { var x = cube.Dimensions.Add(dim, n, n); x.Translations.Clear(); x.Translations.Add(new Translation(1033, En(n))); };
        cd("Date Commande", "Date"); cd("Date Expédition", "Date");
        foreach (var n in new[] { "Client", "Géographie Client", "Produit", "Vendeur", "Canal", "Promotion", "Motif Achat", "Commande" }) cd(n, n);

        const string M = "#,##0 \"USD\"", N = "#,##0";
        var g = MG("Motifs", "FactMotifs"); Mes(g, "FactMotifs", "Nombre de Motifs", null, AggregationFunction.Count, N, OleDbType.Integer);
        g = MG("Ventes", "FactVentes");
        Mes(g, "FactVentes", "CA", "MontantVente", AggregationFunction.Sum, M, OleDbType.Currency); Mes(g, "FactVentes", "Marge Brute", "MontantMarge", AggregationFunction.Sum, M, OleDbType.Currency);
        Mes(g, "FactVentes", "Coût des Ventes", "MontantCout", AggregationFunction.Sum, M, OleDbType.Currency); Mes(g, "FactVentes", "Montant Brut", "MontantBrut", AggregationFunction.Sum, M, OleDbType.Currency);
        Mes(g, "FactVentes", "Remises", "MontantRemise", AggregationFunction.Sum, M, OleDbType.Currency); Mes(g, "FactVentes", "Quantité", "Quantite", AggregationFunction.Sum, N, OleDbType.BigInt);
        g = MG("Commandes", "FactCommandes"); Mes(g, "FactCommandes", "Fret", "MontantFret", AggregationFunction.Sum, M, OleDbType.Currency); Mes(g, "FactCommandes", "Taxes", "MontantTaxes", AggregationFunction.Sum, M, OleDbType.Currency);
        g = MG("Quotas", "FactQuotas"); Mes(g, "FactQuotas", "Quota", "MontantQuota", AggregationFunction.Sum, M, OleDbType.Currency); Mes(g, "FactQuotas", "Ventes sur Quota", "VentesPeriode", AggregationFunction.Sum, M, OleDbType.Currency);
        // Un comptage distinct exige son propre groupe de mesures
        g = MG("Comptage Commandes", "FactVentes"); Mes(g, "FactVentes", "Commandes Distinctes", "CommandeKey", AggregationFunction.DistinctCount, N, OleDbType.Integer, false);
        g = MG("Comptage Clients", "FactVentes"); Mes(g, "FactVentes", "Clients Distincts", "ClientKey", AggregationFunction.DistinctCount, N, OleDbType.Integer, false);

        var s = cube.MdxScripts.Add("MdxScript", "MdxScript"); s.Commands.Add(new Command(mdx)); s.DefaultScript = true;
        foreach (System.Text.RegularExpressions.Match m in System.Text.RegularExpressions.Regex.Matches(mdx, @"CREATE MEMBER CURRENTCUBE\.(\[Measures\]\.\[([^\]]+)\])")) {
            string n = m.Groups[2].Value; var cp = new CalculationProperty(m.Groups[1].Value, CalculationType.Member);
            cp.DisplayFolder = n.Contains("Objectif") || n.Contains("Quota") ? "3 - Objectifs" : n.Contains("N-1") || n.Contains("Cumulé") || n.Contains("Croissance") || n.Contains("Comparable") ? "2 - Temps" : "1 - Ventes et marge";
            cp.AssociatedMeasureGroupID = n.Contains("Quota") ? "Quotas" : "Ventes"; cp.Translations.Add(new Translation(1033, En(n))); s.CalculationProperties.Add(cp);
        }
        Kpi_("KPI Ventes", "Sales KPI", "Ventes", "[Measures].[CA Comparable]", "[Measures].[Objectif CA]",
            "CASE WHEN ISEMPTY([Measures].[Atteinte Objectif CA]) THEN NULL WHEN [Measures].[Atteinte Objectif CA] >= 1 THEN 1 WHEN [Measures].[Atteinte Objectif CA] >= 0.9 THEN 0 ELSE -1 END",
            "CASE WHEN ISEMPTY([Measures].[Croissance CA]) THEN NULL WHEN [Measures].[Croissance CA] > 0.02 THEN 1 WHEN [Measures].[Croissance CA] < -0.02 THEN -1 ELSE 0 END");
        Kpi_("KPI Marge", "Margin KPI", "Ventes", "[Measures].[Taux de Marge]", "[Measures].[Objectif Marge]",
            "CASE WHEN ISEMPTY([Measures].[Taux de Marge]) THEN NULL WHEN [Measures].[Taux de Marge] >= 0.12 THEN 1 WHEN [Measures].[Taux de Marge] >= 0.08 THEN 0 ELSE -1 END", Tend("[Measures].[Taux de Marge]", 1));
        Kpi_("KPI Vente en Ligne", "Online Sales KPI", "Ventes", "[Measures].[Part En Ligne]", "[Measures].[Objectif En Ligne]",
            "CASE WHEN ISEMPTY([Measures].[Part En Ligne]) THEN NULL WHEN [Measures].[Part En Ligne] >= 0.30 THEN 1 WHEN [Measures].[Part En Ligne] >= 0.20 THEN 0 ELSE -1 END", Tend("[Measures].[Part En Ligne]", 1));
        Kpi_("KPI Quotas Vendeurs", "Sales Quota KPI", "Quotas", "[Measures].[Ventes sur Quota]", "[Measures].[Quota]",
            "CASE WHEN ISEMPTY([Measures].[Atteinte Quota]) THEN NULL WHEN [Measures].[Atteinte Quota] >= 1 THEN 1 WHEN [Measures].[Atteinte Quota] >= 0.85 THEN 0 ELSE -1 END", Tend("[Measures].[Atteinte Quota]", 1));

        var dt = new DrillThroughAction("Détail des ventes", "Détail des ventes") { Default = true, MaximumRows = 1000, Type = ActionType.DrillThrough, TargetType = ActionTargetType.Cells, Target = "MeasureGroupMeasures(\"Ventes\")", Caption = "Détail des ventes", CaptionIsMdx = false, Invocation = ActionInvocation.Interactive };
        Action<string, string> dc = (cdim, attr) => dt.Columns.Add(new CubeAttributeBinding("Ventes", cdim, attr, AttributeBindingType.All));
        dc("Commande", "Commande"); dc("Date Commande", "Date"); dc("Produit", "Produit"); dc("Client", "Client"); dc("Géographie Client", "État"); dc("Canal", "Canal");
        dt.Columns.Add(new MeasureBinding("CA")); dt.Columns.Add(new MeasureBinding("Marge Brute")); dt.Translations.Add(new Translation(1033, "Sales details")); cube.Actions.Add(dt);
        cube.Actions.Add(new StandardAction("Voir sur la carte", "Voir sur la carte") { Type = ActionType.Url, TargetType = ActionTargetType.AttributeMembers, Target = "[Géographie Client].[État]", Invocation = ActionInvocation.Interactive,
            Caption = "\"Voir \" + [Géographie Client].[État].CurrentMember.Member_Caption + \" sur la carte\"", CaptionIsMdx = true, Expression = "\"https://www.google.com/maps/search/\" + [Géographie Client].[État].CurrentMember.Member_Caption + \",+\" + [Géographie Client].[Pays].CurrentMember.Member_Caption" });

        Persp("Direction", "Management", new[] { "Date Commande", "Client", "Géographie Client", "Produit", "Canal", "Promotion", "Motif Achat" }, new[] { "Ventes" }, new[] { "1", "2" }, new[] { "KPI Ventes", "KPI Marge", "KPI Vente en Ligne" });
        Persp("Équipe de Vente", "Sales Team", new[] { "Date Commande", "Date Expédition", "Client", "Géographie Client", "Produit", "Vendeur", "Commande" }, new[] { "Ventes", "Commandes", "Quotas" }, new[] { "1", "3" }, new[] { "KPI Quotas Vendeurs" });
    }
    static string Tend(string m, int sens) {   // compare a l'annee precedente ; sens = -1 si une baisse est favorable
        string p = "(" + m + ", ParallelPeriod([Date Commande].[Calendrier].[Année], 1, [Date Commande].[Calendrier].CurrentMember))";
        return "CASE WHEN ISEMPTY(" + m + ") OR ISEMPTY(" + p + ") THEN NULL WHEN " + m + " > 1.01 * " + p + " THEN " + sens + " WHEN " + m + " < 0.99 * " + p + " THEN " + (-sens) + " ELSE 0 END";
    }
    static void Kpi_(string nom, string en, string mg, string v, string g, string st, string tr) {
        var k = cube.Kpis.Add(nom, nom); k.AssociatedMeasureGroupID = mg; k.Value = v; k.Goal = g; k.Status = st; k.Trend = tr; k.StatusGraphic = "Traffic Light"; k.TrendGraphic = "Standard Arrow"; k.Translations.Add(new Translation(1033, en));
    }
    static void Persp(string nom, string en, string[] dims, string[] mgs, string[] dossiers, string[] kpis) {
        var p = cube.Perspectives.Add(nom, nom); p.Translations.Add(new Translation(1033, en));
        foreach (var n in dims) { var x = p.Dimensions.Add(n); var d = cube.Dimensions[n].Dimension ?? db.Dimensions[cube.Dimensions[n].DimensionID]; foreach (DimensionAttribute at in d.Attributes) if (at.AttributeHierarchyVisible) x.Attributes.Add(at.ID); foreach (Hierarchy h in d.Hierarchies) x.Hierarchies.Add(h.ID); }
        foreach (var n in mgs) { var x = p.MeasureGroups.Add(n); foreach (Measure m in cube.MeasureGroups[n].Measures) x.Measures.Add(m.ID); }
        foreach (CalculationProperty c in cube.MdxScripts[0].CalculationProperties) if (dossiers.Contains(c.DisplayFolder.Substring(0, 1))) p.Calculations.Add(new PerspectiveCalculation(c.CalculationReference, PerspectiveCalculationType.Member));
        foreach (var n in kpis) p.Kpis.Add(n); if (mgs.Contains("Ventes")) p.Actions.Add("Détail des ventes");
    }

    // ---------- Securite ----------
    static void Roles() {
        var r = db.Roles.Add("Administrateurs", "Administrateurs"); r.Description = "Contrôle total de la base OLAP"; var dp = db.DatabasePermissions.Add(r.ID); dp.Administer = true; dp.Process = true; dp.Read = ReadAccess.Allowed; dp.ReadDefinition = ReadDefinitionAccess.Allowed;
        r = db.Roles.Add("Operateurs Traitement", "Operateurs Traitement"); r.Description = "Peut traiter le cube, sans lire les données"; dp = db.DatabasePermissions.Add(r.ID); dp.Process = true;
        r = db.Roles.Add("Lecteurs", "Lecteurs"); r.Description = "Lecture de tout le cube"; db.DatabasePermissions.Add(r.ID).Read = ReadAccess.Allowed; { var cp = cube.CubePermissions.Add(r.ID); cp.Read = ReadAccess.Allowed; cp.ReadSourceData = ReadSourceDataAccess.Allowed; } // ReadSourceData : drill-through
        r = db.Roles.Add("Responsable Europe", "Responsable Europe"); r.Description = "Lecture limitée aux clients européens"; db.DatabasePermissions.Add(r.ID).Read = ReadAccess.Allowed; { var cp = cube.CubePermissions.Add(r.ID); cp.Read = ReadAccess.Allowed; cp.ReadSourceData = ReadSourceDataAccess.Allowed; } // ReadSourceData : drill-through
        var gp = db.Dimensions["Géographie Client"].DimensionPermissions.Add(r.ID); gp.Read = ReadAccess.Allowed;
        gp.AttributePermissions.Add(new AttributePermission("Zone") { AllowedSet = "{[Géographie Client].[Zone].&[Europe]}", VisualTotals = "1" });
    }

    // ---------- Projet Visual Studio ----------
    static void Exporter(string dir, string serveur) {
        Directory.CreateDirectory(dir); var opt = new XmlWriterSettings { Indent = true, Encoding = new UTF8Encoding(false) };
        Action<MajorObject, string> ecr = (o, f) => { using (var w = XmlWriter.Create(Path.Combine(dir, f), opt)) Utils.Serialize(w, o, false); };
        db.Refresh(true); cube = db.Cubes[0];
        ecr(db.DataSources[0], "DS_Ventes_DW.ds"); ecr(db.DataSourceViews[0], "DSV_Ventes.dsv"); ecr(cube, "Ventes.cube"); ecr(cube, "Ventes.complet.tmp");
        foreach (Dimension d in db.Dimensions) ecr(d, d.Name + ".dim"); foreach (Role r in db.Roles) ecr(r, r.Name + ".role");
        Console.WriteLine("Fichiers exportes dans " + dir);
    }
}
