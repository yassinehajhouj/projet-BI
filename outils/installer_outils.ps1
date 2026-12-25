<# Installe Visual Studio 2022 Community, les extensions SSIS/SSAS, SSMS 22 et Power BI Desktop.
   Lancer : clic droit > Executer avec PowerShell, puis accepter la demande UAC. Telechargement de plusieurs Go.
   En l'executant, vous acceptez les licences Microsoft de ces outils. #>
if(-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators') -and -not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){
  Start-Process powershell.exe -Verb RunAs -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File',"`"$PSCommandPath`""; exit }
$d="$env:TEMP\outils_bi"; New-Item -ItemType Directory -Force $d | Out-Null; Start-Transcript "$d\installation.log" -Force | Out-Null
$o='--source','winget','--silent','--accept-package-agreements','--accept-source-agreements'
Write-Host '1/5 Visual Studio 2022 Community (long)'; winget install --id Microsoft.VisualStudio.2022.Community @o --override '--quiet --wait --norestart --add Microsoft.VisualStudio.Workload.Data'
$vs=& "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -version '[17,18)' -property installationPath
if(-not $vs){ Write-Host 'Visual Studio 2022 introuvable : extensions non installees.' -ForegroundColor Red; Read-Host 'Entree pour fermer'; exit 1 }
$b='https://marketplace.visualstudio.com/_apis/public/gallery/publishers'
Write-Host '2/5 Extension Analysis Services'; curl.exe -sSL -o "$d\ssas.vsix" "$b/ProBITools/vsextensions/MicrosoftAnalysisServicesModelingProjects2022/latest/vspackage"
$p=Start-Process "$vs\Common7\IDE\VSIXInstaller.exe" -ArgumentList '/quiet','/admin',"`"$d\ssas.vsix`"" -Wait -PassThru; "code $($p.ExitCode)"
Write-Host '3/5 Extension Integration Services'; curl.exe -sSL -o "$d\ssis.exe" "$b/SSIS/vsextensions/MicrosoftDataToolsIntegrationServices/latest/vspackage"
if((Get-AuthenticodeSignature "$d\ssis.exe").Status -eq 'Valid'){ $p=Start-Process "$d\ssis.exe" -ArgumentList '/quiet','/norestart' -Wait -PassThru; "code $($p.ExitCode)" } else { 'Signature invalide : extension SSIS non installee' }
Write-Host '4/5 SSMS 22'; winget install --id Microsoft.SQLServerManagementStudio.22 @o
Write-Host '5/5 Power BI Desktop'; if(Get-AppxPackage Microsoft.MicrosoftPowerBIDesktop){ 'Deja installe (Microsoft Store)' } else { winget install --id Microsoft.PowerBI @o }
Stop-Transcript | Out-Null
Read-Host 'Termine. Entree pour fermer'
