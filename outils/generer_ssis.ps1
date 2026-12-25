<# Compile et execute le generateur SSIS #>
param([string]$Serveur='localhost',[string]$Fournisseur='MSOLEDBSQL.1')
$r=Split-Path $PSScriptRoot; $g='C:\Windows\Microsoft.NET\assembly'
$ref=@('ManagedDTS','DTSPipelineWrap','DTSRuntimeWrap','SQLTask') | ForEach-Object { (Get-ChildItem "$g\GAC_MSIL\Microsoft.SqlServer.$_","$g\GAC_64\Microsoft.SqlServer.$_" -Recurse -Filter *.dll -ErrorAction SilentlyContinue | Where-Object FullName -match '16\.0\.0\.0' | Select-Object -First 1).FullName }
$exe="$env:TEMP\GenererSSIS.exe"
& 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe' /nologo /platform:x64 /codepage:65001 /out:$exe ($ref | ForEach-Object { "/r:$_" }) "$PSScriptRoot\GenererSSIS.cs"
if($LASTEXITCODE){ throw 'Compilation impossible' }
& $exe "$r\03_SSIS" $Serveur "$r\01_Dataset\sources" $Fournisseur
