"""Genere le rapport Power BI (.pbix) en Live Connection sur le cube SSAS Ventes_OLAP.
Le fichier ne contient aucune donnee : visuels, mise en page et chaine de connexion.
Usage : python outils/generer_powerbi.py [serveur]
"""
import json, sys, zipfile
from pathlib import Path
R = Path(__file__).resolve().parent.parent
SERVEUR = sys.argv[1] if len(sys.argv) > 1 else "localhost"

FOND, CARTE, TEXTE, TEXTE2, GRILLE = "#F4F6F9", "#FFFFFF", "#191919", "#5F6368", "#E3E6EB"
BLEU, ORANGE, AQUA, MARINE, GRIS = "#257DE0", "#F47230", "#00B894", "#14304F", "#B4BAC4"
W, H = 1280, 720
D = "Date Commande"; G = "Géographie Client"; P = "Produit"; C = "Client"; V = "Ventes"; K = "Commandes"; Q = "Quotas"; CN = "Canal"; VD = "Vendeur"

lit = lambda v: {"expr": {"Literal": {"Value": v}}}
txt = lambda s: lit("'" + s.replace("'", "''") + "'")
num = lambda n: lit(f"{n}D"); boo = lambda b: lit("true" if b else "false")
coul = lambda c: {"solid": {"color": txt(c)}}

def champ(table, nom, mesure): return (table, nom, mesure)
def m(table, nom): return champ(table, nom, True)
def c(table, nom): return champ(table, nom, False)
ref = lambda f: f"{f[0]}.{f[1]}"

def expr(f, alias):
    return {"Measure" if f[2] else "Column": {"Expression": {"SourceRef": {alias[0]: alias[1]}}, "Property": f[1]}}

def requete(champs, tri=None, desc=True):
    al = {}
    for f in champs + ([tri] if tri else []): al.setdefault(f[0], f"t{len(al)}")
    q = {"Version": 2, "From": [{"Name": a, "Entity": t, "Type": 0} for t, a in al.items()],
         "Select": [{**expr(f, ("Source", al[f[0]])), "Name": ref(f)} for f in champs]}
    if tri: q["OrderBy"] = [{"Direction": 2 if desc else 1, "Expression": expr(tri, ("Source", al[tri[0]]))}]
    return q

def filtre_top(cat, mes, n):
    """Filtre Top N du visuel, sans aucune mesure de rapport."""
    s = {"Version": 2, "From": [{"Name": "a", "Entity": cat[0], "Type": 0}, {"Name": "b", "Entity": mes[0], "Type": 0}],
         "Select": [{**expr(cat, ("Source", "a")), "Name": "field"}],
         "OrderBy": [{"Direction": 2, "Expression": expr(mes, ("Source", "b"))}], "Top": n}
    return {"name": "top" + cat[1][:4], "expression": expr(cat, ("Entity", cat[0])), "type": "TopN", "howCreated": 1,
            "filter": {"Version": 2, "From": [{"Name": "sq", "Expression": {"Subquery": {"Query": s}}, "Type": 2}, {"Name": "a", "Entity": cat[0], "Type": 0}],
                       "Where": [{"Condition": {"In": {"Expressions": [expr(cat, ("Source", "a"))], "Table": {"SourceRef": {"Source": "sq"}}}}}]}}

def filtre_valeurs(f, valeurs):
    return {"name": "f" + f[1][:6], "expression": expr(f, ("Entity", f[0])), "type": "Categorical", "howCreated": 1,
            "filter": {"Version": 2, "From": [{"Name": "a", "Entity": f[0], "Type": 0}],
                       "Where": [{"Condition": {"In": {"Expressions": [expr(f, ("Source", "a"))], "Values": [[{"Literal": {"Value": v}}] for v in valeurs]}}}]}}

n = 0
def conteneur(x, y, w, h, cfg, filtres=None):
    global n; n += 1
    cfg = {"name": f"v{n:04d}", "layouts": [{"id": 0, "position": {"x": x, "y": y, "z": n, "width": w, "height": h, "tabOrder": n}}], **cfg}
    return {"x": x, "y": y, "z": n, "width": w, "height": h, "config": json.dumps(cfg, ensure_ascii=False), "filters": json.dumps(filtres or [], ensure_ascii=False), "tabOrder": n}

def cadre(titre, sous=None, fond=CARTE):
    o = {"title": [{"properties": {"show": boo(bool(titre)), **({"text": txt(titre), "fontColor": coul(TEXTE), "fontSize": num(11), "bold": boo(True)} if titre else {})}}],
         "background": [{"properties": {"show": boo(True), "color": coul(fond), "transparency": num(0)}}],
         "border": [{"properties": {"show": boo(True), "color": coul(GRILLE), "radius": num(8)}}], "visualHeader": [{"properties": {"show": boo(False)}}]}
    if sous: o["subTitle"] = [{"properties": {"show": boo(True), "text": txt(sous), "fontColor": coul(TEXTE2), "fontSize": num(9)}}]
    return o

def visuel(x, y, w, h, type_, roles, titre, sous=None, tri=None, desc=True, objets=None, filtres=None):
    champs = []
    for l in roles.values():
        for f in l:
            if f not in champs: champs.append(f)
    sv = {"visualType": type_, "projections": {r: [{"queryRef": ref(f), **({"active": True} if r in ("Category", "Rows") else {})} for f in l] for r, l in roles.items()},
          "prototypeQuery": requete(champs, tri, desc), "drillFilterOtherVisuals": True, "objects": objets or {}, "vcObjects": cadre(titre, sous)}
    return conteneur(x, y, w, h, {"singleVisual": sv}, filtres)

def axes(etiquettes=True, couleur=BLEU, couleurs=None, unite=None, legende=False, gradient=None):
    dp = [{"properties": {"fill": coul(couleur)}}]
    if couleurs: dp = [{"properties": {"fill": coul(v)}, "selector": {"metadata": k}} for k, v in couleurs.items()]
    o = {"dataPoint": dp, "categoryAxis": [{"properties": {"showAxisTitle": boo(False), "labelColor": coul(TEXTE2), "fontSize": num(8), "maxMarginFactor": lit("50L")}}],
         "valueAxis": [{"properties": {"showAxisTitle": boo(False), "labelColor": coul(TEXTE2), "gridlineColor": coul(GRILLE), "fontSize": num(9), "show": boo(not etiquettes)}}],
         "labels": [{"properties": {"show": boo(etiquettes), "color": coul(TEXTE), "fontSize": num(9), "labelPosition": txt("OutsideEnd")}}],
         "legend": [{"properties": {"show": boo(legende), "position": txt("Top"), "labelColor": coul(TEXTE2)}}], "lineStyles": [{"properties": {"strokeWidth": num(2), "showMarker": boo(False)}}]}
    return o

def carte(x, y, w, f, titre, h=92, sous=None):
    return visuel(x, y, w, h, "card", {"Values": [f]}, titre, sous, objets={
        "labels": [{"properties": {"color": coul(MARINE), "fontSize": num(22), "fontFamily": txt("Segoe UI Semibold")}}], "categoryLabels": [{"properties": {"show": boo(False)}}]})

def segment(x, y, w, h, f, titre, mode="Dropdown"):
    return visuel(x, y, w, h, "slicer", {"Values": [f]}, None, tri=f, desc=False, objets={
        "data": [{"properties": {"mode": txt(mode)}}], "header": [{"properties": {"show": boo(True), "text": txt(titre), "fontColor": coul(TEXTE2), "textSize": num(9)}}],
        "items": [{"properties": {"fontColor": coul(TEXTE), "textSize": num(9)}}], "selection": [{"properties": {"singleSelect": boo(False), "selectAllCheckboxEnabled": boo(True)}}]})

def texte(x, y, w, h, lignes, fond=None):
    par = [{"textRuns": [{"value": t, "textStyle": {"fontSize": f"{s}pt", "color": col, **({"fontWeight": "bold"} if b else {})}}]} for t, s, col, b in lignes]
    sv = {"visualType": "textbox", "drillFilterOtherVisuals": True, "objects": {"general": [{"properties": {"paragraphs": par}}]},
          "vcObjects": {"background": [{"properties": {"show": boo(bool(fond)), **({"color": coul(fond), "transparency": num(0)} if fond else {})}}], "visualHeader": [{"properties": {"show": boo(False)}}]}}
    return conteneur(x, y, w, h, {"singleVisual": sv})

PAGES = [("p1", "Vue d'ensemble"), ("p2", "Produits"), ("p3", "Clients"), ("p4", "Performance")]
def bouton(x, i, actif):
    nom, lib = PAGES[i]
    sv = {"visualType": "actionButton", "drillFilterOtherVisuals": True, "objects": {
            "icon": [{"properties": {"show": boo(False)}}], "outline": [{"properties": {"show": boo(False)}}],
            "fill": [{"properties": {"show": boo(True)}}, {"properties": {"fillColor": coul(BLEU if actif else MARINE), "transparency": num(0)}, "selector": {"id": "default"}}],
            "text": [{"properties": {"show": boo(True)}}, {"properties": {"text": txt(lib), "fontColor": coul("#FFFFFF"), "fontSize": num(10), "bold": boo(actif)}, "selector": {"id": "default"}}]},
          "vcObjects": {"visualLink": [{"properties": {"show": boo(True), "type": txt("PageNavigation"), "navigationSection": txt(nom)}}], "visualHeader": [{"properties": {"show": boo(False)}}]}}
    return conteneur(x, 6, 118, 32, {"singleVisual": sv, "howCreated": "InsertVisualButton"})

def page(i, contenu):
    entete = [texte(0, 0, W, 44, [("  Retail Sales | " + PAGES[i][1], 16, "#FFFFFF", True)], MARINE)] + [bouton(768 + 126 * j, j, j == i) for j in range(4)]
    cfg = {"objects": {"background": [{"properties": {"color": coul(FOND), "transparency": num(0)}}]}}
    return {"id": i, "name": PAGES[i][0], "displayName": PAGES[i][1], "filters": "[]", "ordinal": i, "visualContainers": entete + contenu, "config": json.dumps(cfg, ensure_ascii=False), "displayOption": 1, "width": W, "height": H}

def filtres(*l):
    pas = (W - 32 + 12) // len(l); return [segment(16 + k * pas, 50, pas - 12, 72, f, t) for k, (f, t) in enumerate(l)]
F_AN, F_CAT, F_ZONE, F_CANAL = (c(D, "Année"), "Année"), (c(P, "Catégorie"), "Catégorie de produits"), (c(G, "Zone"), "Zone géographique"), (c(CN, "Canal"), "Canal de vente")
CA, MARGE, TAUX = m(V, "CA"), m(V, "Marge Brute"), m(V, "Taux de Marge")
TABLEAU = {"grid": [{"properties": {"gridHorizontalColor": coul(GRILLE), "rowPadding": num(2)}}], "columnHeaders": [{"properties": {"fontColor": coul("#FFFFFF"), "backColor": coul(MARINE)}}], "values": [{"properties": {"fontColorPrimary": coul(TEXTE), "backColorSecondary": coul("#F8F9FB")}}]}
def cartes(*l):
    pas = (W - 32 + 12) // len(l); return [carte(16 + k * pas, 128, pas - 12, f, t) for k, (f, t) in enumerate(l)]

p1 = filtres(F_AN, F_CANAL, F_CAT, F_ZONE) + cartes((CA, "Chiffre d'affaires"), (MARGE, "Marge brute"), (TAUX, "Taux de marge"), (m(V, "Nombre de Commandes"), "Commandes"), (m(V, "Panier Moyen"), "Panier moyen")) + [
    visuel(16, 232, 800, 232, "columnChart", {"Category": [c(D, "Trimestre")], "Y": [CA]}, "Évolution trimestrielle du chiffre d'affaires", "En dollars ; T2 2011 et T2 2014 sont incomplets", objets=axes()),
    visuel(828, 232, 436, 230, "barChart", {"Category": [c(CN, "Canal")], "Y": [CA]}, "Chiffre d'affaires par canal", "Les revendeurs font l'essentiel des ventes...", tri=CA, objets=axes()),
    visuel(828, 474, 436, 230, "barChart", {"Category": [c(CN, "Canal")], "Y": [MARGE]}, "Marge brute par canal", "... mais la marge vient presque toute de la vente en ligne", tri=CA, objets=axes(couleur=AQUA)),
    visuel(16, 476, 394, 228, "barChart", {"Category": [c(P, "Catégorie")], "Y": [CA]}, "Chiffre d'affaires par catégorie", "En dollars", tri=CA, objets=axes()),
    visuel(422, 476, 394, 228, "barChart", {"Category": [c(G, "Pays")], "Y": [CA]}, "Chiffre d'affaires par pays", "Pays de livraison du client", tri=CA, objets=axes())]

p2 = filtres(F_AN, F_CAT, F_CANAL, (c(P, "Gamme"), "Gamme")) + cartes((CA, "Chiffre d'affaires"), (m(V, "Quantité"), "Articles vendus"), (TAUX, "Taux de marge"), (m(V, "Taux de Remise"), "Taux de remise")) + [
    visuel(16, 232, 500, 472, "barChart", {"Category": [c(P, "Produit")], "Y": [CA]}, "Top 10 des produits", "Chiffre d'affaires, en dollars", tri=CA, objets=axes(), filtres=[filtre_top(c(P, "Produit"), CA, 10)]),
    visuel(528, 232, 736, 256, "tableEx", {"Values": [c(P, "Sous-Catégorie"), CA, MARGE, TAUX, m(V, "Quantité"), m(V, "Croissance CA"), m(V, "Part du CA")]}, "Comparaison des sous-catégories", tri=CA, objets=TABLEAU),
    visuel(528, 500, 362, 204, "barChart", {"Category": [c(P, "Catégorie")], "Y": [TAUX]}, "Taux de marge par catégorie", "Marge brute / chiffre d'affaires", tri=TAUX, objets=axes(couleur=AQUA)),
    visuel(902, 500, 362, 204, "barChart", {"Category": [c("Promotion", "Type de Promotion")], "Y": [TAUX]}, "Taux de marge par type de promotion", "Négatif : vente à perte", tri=TAUX, objets=axes(couleur=ORANGE))]

p3 = filtres(F_AN, F_ZONE, (c(C, "Type de Client"), "Type de client"), (c(C, "Fidélité"), "Fidélité")) + cartes((m(V, "Clients Actifs"), "Clients actifs"), (m(V, "CA par Client"), "Chiffre d'affaires par client"), (m(V, "Panier Moyen"), "Panier moyen"), (TAUX, "Taux de marge")) + [
    visuel(16, 232, 440, 472, "barChart", {"Category": [c(G, "État")], "Y": [CA]}, "Top 12 des États et régions", "Chiffre d'affaires, en dollars", tri=CA, objets=axes(), filtres=[filtre_top(c(G, "État"), CA, 12)]),
    visuel(468, 232, 392, 230, "columnChart", {"Category": [c(C, "Segment de Valeur")], "Y": [m(V, "Clients Actifs")]}, "Clients par segment de valeur", "Montant total acheté par client", objets=axes()),
    visuel(872, 232, 392, 230, "columnChart", {"Category": [c(C, "Segment de Valeur")], "Y": [TAUX]}, "Taux de marge par segment de valeur", "Les plus gros clients sont les moins rentables", objets=axes(couleur=AQUA)),
    visuel(468, 474, 392, 230, "barChart", {"Category": [c(C, "Client")], "Y": [CA]}, "Top 10 des clients", tri=CA, objets=axes(), filtres=[filtre_top(c(C, "Client"), CA, 10)]),
    visuel(872, 474, 392, 230, "barChart", {"Category": [c("Motif Achat", "Motif")], "Y": [m(V, "Nombre de Commandes")]}, "Commandes par motif d'achat", "Une commande peut avoir plusieurs motifs", tri=m(V, "Nombre de Commandes"), objets=axes())]

def kpi(x, w, titre, val, but, sens):
    return visuel(x, 128, w, 116, "kpi", {"Indicator": [val], "Goal": [but], "TrendLine": [c(D, "Année")]}, titre, "Dernière année de la sélection", objets={"status": [{"properties": {"direction": txt(sens), "goodColor": coul("#008A17"), "neutralColor": coul("#F2A600"), "badColor": coul("#EC4647")}}], "indicator": [{"properties": {"fontSize": num(20)}}]})
LIGNE2 = lambda a, b: axes(False, couleurs={ref(a): BLEU, ref(b): GRIS}, legende=True)
CC, CP, ENL, OENL, OM, QT, VQ, AQ = m(V, "CA Comparable"), m(V, "CA N-1"), m(V, "Part En Ligne"), m(V, "Objectif En Ligne"), m(V, "Objectif Marge"), m(Q, "Quota"), m(Q, "Ventes sur Quota"), m(Q, "Atteinte Quota")
p4 = filtres(F_AN, (c(VD, "Zone Vendeur"), "Zone du vendeur"), (c(VD, "Vendeur"), "Vendeur")) + [
    kpi(16, 303, "Ventes (objectif N-1 + 10 %)", CC, m(V, "Objectif CA"), "Positive"), kpi(331, 303, "Taux de marge (objectif 12 %)", TAUX, OM, "Positive"),
    kpi(646, 303, "Part en ligne (objectif 30 %)", ENL, OENL, "Positive"), kpi(961, 303, "Ventes et quotas des vendeurs", VQ, QT, "Positive"),
    visuel(16, 256, 618, 222, "lineChart", {"Category": [c(D, "Mois")], "Y": [CC, CP]}, "Ventes par rapport à l'année précédente", "Mois comparables : juin 2012 à mai 2014", objets=LIGNE2(CC, CP)),
    visuel(646, 256, 618, 222, "lineChart", {"Category": [c(D, "Trimestre")], "Y": [TAUX, OM]}, "Taux de marge et objectif", "Par trimestre", objets=LIGNE2(TAUX, OM)),
    visuel(16, 490, 618, 214, "clusteredColumnChart", {"Category": [c(D, "Trimestre")], "Y": [VQ, QT]}, "Ventes et quotas par période", "Chaque quota est comparé aux ventes de sa propre période", objets=axes(False, couleurs={ref(VQ): BLEU, ref(QT): GRIS}, legende=True)),
    visuel(646, 490, 618, 214, "tableEx", {"Values": [c(VD, "Vendeur"), VQ, QT, AQ, TAUX]}, "Résultats par vendeur", tri=VQ, objets=TABLEAU)]

# Le tableau des vendeurs exclut la vente en ligne, qui n'a ni vendeur ni quota
_x = filtre_valeurs(c(VD, "Vendeur"), ["'Vente en ligne'"]); _w = _x["filter"]["Where"][0]; _w["Condition"] = {"Not": {"Expression": _w["Condition"]}}
p4[-1]["filters"] = json.dumps([_x], ensure_ascii=False)

# Mois sans donnees ou incomplets (mai 2011 : une journee ; juin 2014 : presque rien) : ecartes des courbes, pas des totaux
M_ = ["Janvier", "Février", "Mars", "Avril", "Mai", "Juin", "Juillet", "Août", "Septembre", "Octobre", "Novembre", "Décembre"]
CACHES = {"Mois": [f"'{x} 2011'" for x in M_[:5]] + [f"'{x} 2014'" for x in M_[5:]], "Trimestre": ["'T1 2011'", "'T3 2014'", "'T4 2014'"]}
for vc in p1 + p4:
    v = json.loads(vc["config"])["singleVisual"]
    if v["visualType"] not in ("lineChart", "columnChart"): continue
    for niveau, valeurs in CACHES.items():
        if ref(c(D, niveau)) in json.dumps(v["projections"], ensure_ascii=False):
            x = filtre_valeurs(c(D, niveau), valeurs); w = x["filter"]["Where"][0]["Condition"]; x["filter"]["Where"][0]["Condition"] = {"Not": {"Expression": w}}
            vc["filters"] = json.dumps([x], ensure_ascii=False)

layout = {"id": 0, "resourcePackages": [], "sections": [page(0, p1), page(1, p2), page(2, p3), page(3, p4)],
          "config": json.dumps({"version": "5.43", "themeCollection": {}, "activeSectionIndex": 0, "defaultDrillFilterOtherVisuals": True, "settings": {"useNewFilterPaneExperience": True, "allowChangeFilterTypes": True, "useStylableVisualContainerHeader": True},
                                "objects": {"outspacePane": [{"properties": {"expanded": boo(False), "visible": boo(True)}}]}}), "layoutOptimization": 0}
cnx = {"Version": 1, "Connections": [{"Name": "EntityDataSource", "ConnectionString": f"Data Source={SERVEUR};Initial Catalog=Ventes_OLAP;Cube=Ventes", "ConnectionType": "analysisServicesDatabaseLive"}]}
u16 = lambda s: s.encode("utf-16-le")
sortie = R / "05_PowerBI" / "Retail_Sales_Dashboard.pbix"; sortie.parent.mkdir(exist_ok=True)
with zipfile.ZipFile(sortie, "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("Version", u16("1.28"))
    z.writestr("[Content_Types].xml", '\ufeff<?xml version="1.0" encoding="utf-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="json" ContentType="" /><Override PartName="/Version" ContentType="" /><Override PartName="/Connections" ContentType="" /><Override PartName="/Report/Layout" ContentType="" /><Override PartName="/Settings" ContentType="application/json" /><Override PartName="/Metadata" ContentType="application/json" /></Types>'.encode("utf-8"))
    z.writestr("Report/Layout", u16(json.dumps(layout, ensure_ascii=False)))
    z.writestr("Settings", u16(json.dumps({"Version": 4, "ReportSettings": {}, "QueriesSettings": {"TypeDetectionEnabled": True, "RelationshipImportEnabled": True, "Version": "2.100.0.0"}})))
    z.writestr("Metadata", u16(json.dumps({"Version": 5, "AutoCreatedRelationships": [], "CreatedFrom": "Desktop", "CreatedFromRelease": "2024.10"})))
    z.writestr("Connections", json.dumps(cnx).encode("utf-8"))
print("Rapport genere :", sortie, "-", sum(len(s["visualContainers"]) for s in layout["sections"]), "visuels")
