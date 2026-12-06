@echo off
title Club JV - serveur (laisser cette fenetre ouverte)
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0serveur.ps1"
if errorlevel 1 pause
