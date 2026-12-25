"""Assemble les projets Visual Studio a partir des objets generes.
- 03_SSIS/Ventes_ETL/        : .dtproj + .dtsx + Project.params (extraits de l'ispac)
- 04_SSAS/Ventes_OLAP/       : .dwproj + .database + .partitions
- Retail_Sales_BI.sln              : solution commune
Usage : python outils/assembler_projets_vs.py
"""
import re, zipfile
from pathlib import Path
from xml.sax.saxutils import escape
import xml.etree.ElementTree as ET

R = Path(__file__).resolve().parent.parent
GS, GA = "{6F1D2A60-3B1E-4C55-9A53-0A1157C0E701}", "{6F1D2A60-3B1E-4C55-9A53-0A1157C0E702}"
DW = "http://schemas.microsoft.com/analysisservices/2003/engine"

def ssis():
    d = R / "03_SSIS" / "Ventes_ETL"; d.mkdir(exist_ok=True)
    z = zipfile.ZipFile(R / "03_SSIS" / "Ventes_ETL.ispac")
    paquets = [n for n in z.namelist() if n.endswith(".dtsx")]
    for n in paquets + ["Project.params"]: (d / n).write_bytes(z.read(n))
    manifeste = re.sub(r"^<\?xml.*?\?>\s*", "", z.read("@Project.manifest").decode("utf-8-sig"))
    (d / "Ventes_ETL.database").write_text(f'<Database xmlns="{DW}">\n  <Name>Ventes_ETL</Name>\n  <ID>Ventes_ETL</ID>\n</Database>\n', "utf-8")
    (d / "Ventes_ETL.dtproj").write_text(f'''<?xml version="1.0" encoding="utf-8"?>
<Project xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
  <DeploymentModel>Project</DeploymentModel>
  <ProductVersion>16.0.0.0</ProductVersion>
  <SchemaVersion>9.0.1.0</SchemaVersion>
  <Database>
    <Name>Ventes_ETL.database</Name>
    <FullPath>Ventes_ETL.database</FullPath>
  </Database>
  <DeploymentModelSpecificContent>
    <Manifest>
{manifeste}
    </Manifest>
  </DeploymentModelSpecificContent>
  <ControlFlowParts />
  <Miscellaneous />
  <Configurations>
    <Configuration>
      <Name>Development</Name>
      <Options>
        <OutputPath>bin</OutputPath>
        <ConnectionMappings />
        <ConnectionProviderMappings />
        <ConnectionSecurityMappings />
        <DatabaseStorageLocations />
        <TargetServerVersion>SQLServer2022</TargetServerVersion>
        <ParameterConfigurationValues />
      </Options>
    </Configuration>
  </Configurations>
</Project>
''', "utf-8")

def ssas():
    d = R / "04_SSAS" / "Ventes_OLAP"
    for p, u in {"": DW, "xsd": "http://www.w3.org/2001/XMLSchema", "xsi": "http://www.w3.org/2001/XMLSchema-instance",
                 **{f"ddl{a}": f"http://schemas.microsoft.com/analysisservices/{b}" for a, b in {
                    "2": "2003/engine/2", "2_2": "2003/engine/2/2", "100_100": "2008/engine/100/100", "200": "2010/engine/200",
                    "200_200": "2010/engine/200/200", "300": "2011/engine/300", "300_300": "2011/engine/300/300", "400": "2012/engine/400",
                    "400_400": "2012/engine/400/400", "500": "2013/engine/500", "500_500": "2013/engine/500/500"}.items()}}.items():
        ET.register_namespace(p, u)
    q = lambda t: f"{{{DW}}}{t}"
    src = d / "Ventes.complet.tmp"
    if src.exists():
        # Visual Studio range les partitions dans un fichier separe du cube
        cube = ET.parse(src).getroot(); part = ET.Element(q("Cube"))
        for t in ("ID", "Name"): ET.SubElement(part, q(t)).text = cube.find(q(t)).text
        pg = ET.SubElement(part, q("MeasureGroups"))
        for g in cube.find(q("MeasureGroups")):
            n = ET.SubElement(pg, q("MeasureGroup"))
            for t in ("ID", "Name"): ET.SubElement(n, q(t)).text = g.find(q(t)).text
            p = g.find(q("Partitions")); g.remove(p); n.append(p)
        ET.ElementTree(cube).write(d / "Ventes.cube", "utf-8", xml_declaration=True)
        ET.ElementTree(part).write(d / "Ventes.partitions", "utf-8", xml_declaration=True)
        src.unlink()
    (d / "Ventes_OLAP.database").write_text(f'<Database xmlns="{DW}">\n  <ID>Ventes_OLAP</ID>\n  <Name>Ventes_OLAP</Name>\n  <Language>1036</Language>\n  <Collation>French_CI_AS</Collation>\n  <DataSourceImpersonationInfo>\n    <ImpersonationMode>Default</ImpersonationMode>\n  </DataSourceImpersonationInfo>\n</Database>\n', "utf-8")
    it = lambda n, dep="": f"    <ProjectItem>\n      <Name>{escape(n)}</Name>\n      <FullPath>{escape(n)}</FullPath>\n{dep}    </ProjectItem>\n"
    l = lambda ext: "".join(it(f.name) for f in sorted(d.glob("*" + ext)))
    dep = "      <Dependencies>\n        <ProjectItem>\n          <Name>Ventes.partitions</Name>\n          <FullPath>Ventes.partitions</FullPath>\n        </ProjectItem>\n      </Dependencies>\n"
    (d / "Ventes_OLAP.dwproj").write_text(f'''<?xml version="1.0" encoding="utf-8"?>
<Project xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:dwd="http://schemas.microsoft.com/DataWarehouse/Designer/1.0">
  <ProductVersion>16.0.0.0</ProductVersion>
  <SchemaVersion>9.0.1.0</SchemaVersion>
  <Database>
    <Name>Ventes_OLAP.database</Name>
    <FullPath>Ventes_OLAP.database</FullPath>
  </Database>
  <DataSources>
{l(".ds")}  </DataSources>
  <DataSourceViews>
{l(".dsv")}  </DataSourceViews>
  <Cubes>
{it("Ventes.cube", dep)}  </Cubes>
  <Dimensions>
{l(".dim")}  </Dimensions>
  <MiningModels />
  <Roles>
{l(".role")}  </Roles>
  <Assemblies />
  <Miscellaneous />
  <Configurations>
    <Configuration>
      <Name>Development</Name>
      <Options>
        <ConnectionMappings />
        <ConnectionProviderMappings />
        <ConnectionSecurityMappings />
        <OutputPath>bin\\</OutputPath>
        <TargetServer>localhost</TargetServer>
        <TargetDatabase>Ventes_OLAP</TargetDatabase>
        <TargetServerVersion>Version_16_0</TargetServerVersion>
        <TargetServerEdition>Developer64</TargetServerEdition>
        <ProcessingOption>Default</ProcessingOption>
        <TransactionalDeployment>false</TransactionalDeployment>
        <DeploymentMode>AllObjects</DeploymentMode>
      </Options>
    </Configuration>
  </Configurations>
</Project>
''', "utf-8")

def sln():
    p = [("{159641D6-6404-4A2A-AE62-294DE0FE8301}", "Ventes_ETL", r"03_SSIS\Ventes_ETL\Ventes_ETL.dtproj", GS),
         ("{D2ABAB84-BF74-430A-B69E-9DC6D40DDA17}", "Ventes_OLAP", r"04_SSAS\Ventes_OLAP\Ventes_OLAP.dwproj", GA)]
    s = "\ufeff\nMicrosoft Visual Studio Solution File, Format Version 12.00\n# Visual Studio Version 17\nVisualStudioVersion = 17.0.31903.59\nMinimumVisualStudioVersion = 10.0.40219.1\n"
    for t, n, f, g in p: s += f'Project("{t}") = "{n}", "{f}", "{g}"\nEndProject\n'
    s += "Global\n\tGlobalSection(SolutionConfigurationPlatforms) = preSolution\n\t\tDevelopment|Default = Development|Default\n\tEndGlobalSection\n\tGlobalSection(ProjectConfigurationPlatforms) = postSolution\n"
    for _, _, _, g in p: s += f"\t\t{g}.Development|Default.ActiveCfg = Development\n\t\t{g}.Development|Default.Build.0 = Development\n"
    s += "\tEndGlobalSection\nEndGlobal\n"
    (R / "Retail_Sales_BI.sln").write_text(s, "utf-8", newline="\r\n")

ssis(); ssas(); sln(); print("Projets assembles")
