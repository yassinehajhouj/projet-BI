@echo off
rem Lance toute la chaine du projet Retail Sales BI
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0outils\tout_executer.ps1"
set CODE=%ERRORLEVEL%
pause
exit /b %CODE%
