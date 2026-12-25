@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0outils\serveur_restitution.ps1"
if errorlevel 1 pause
