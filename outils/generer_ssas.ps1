<# Compile et execute le generateur du cube SSAS, puis le deploie et le traite #>
param([string]$ServeurSSAS='localhost',[string]$ServeurSQL='localhost',[string]$Fournisseur='MSOLEDBSQL.1')
$ErrorActionPreference='Stop'; $r=Split-Path $PSScriptRoot; $g='C:\Windows\Microsoft.NET\assembly\GAC_MSIL'
$ref=@('Microsoft.AnalysisServices','Microsoft.AnalysisServices.Core') | ForEach-Object { (Get-ChildItem "$g\$_" -Recurse -Filter *.dll | Sort-Object FullName -Descending | Select-Object -First 1).FullName }
$exe="$env:TEMP\GenererSSAS.exe"
& 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe' /nologo /platform:x64 /codepage:65001 /out:$exe ($ref | ForEach-Object { "/r:$_" }) "$PSScriptRoot\GenererSSAS.cs"
if($LASTEXITCODE){ throw 'Compilation impossible' }
& $exe $ServeurSSAS $ServeurSQL $Fournisseur "$r\04_SSAS\calculs.mdx" "$r\04_SSAS\Ventes_OLAP"
