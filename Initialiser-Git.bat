@echo off
chcp 65001 >nul
cd /d "%~dp0"
title Initialisation du versioning Git

where git >nul 2>nul
if errorlevel 1 (
  echo Git n'est pas installe sur ce PC.
  echo Installez-le depuis https://git-scm.com/download/win puis relancez ce fichier.
  pause
  exit /b 1
)

if exist ".git" (
  echo Ce dossier est deja un depot Git. Rien a faire.
  pause
  exit /b 0
)

git init -b main
if errorlevel 1 ( echo Echec de git init. & pause & exit /b 1 )

set "GUSER="
for /f "delims=" %%i in ('git config user.name') do set "GUSER=%%i"
if not "%GUSER%"=="" goto nomok
set /p GUSER=Votre nom pour signer les versions : 
git config user.name "%GUSER%"
:nomok
set "GMAIL="
for /f "delims=" %%i in ('git config user.email') do set "GMAIL=%%i"
if not "%GMAIL%"=="" goto mailok
set /p GMAIL=Votre e-mail (peut etre fictif, reste sur ce PC) : 
git config user.email "%GMAIL%"
:mailok

rem --- Commit 1 : version d'avant la comptabilite (si la sauvegarde existe)
if exist "index.avant-compta.html" (
  copy /y "index.html" "index.nouveau.tmp" >nul
  copy /y "index.avant-compta.html" "index.html" >nul
  git add -A
  git commit -m "Version initiale : membres, catalogue, locations, ventes, bureau, themes"
  copy /y "index.nouveau.tmp" "index.html" >nul
  del "index.nouveau.tmp"
  git add -A
  git commit -m "Ajout de la prolongation de location, de la comptabilite et du choix de l'utilisateur"
) else (
  git add -A
  git commit -m "Version initiale"
)

echo.
echo Depot Git cree. Historique :
git log --oneline
echo.
echo Le dossier "donnees" (membres, locations...) n'est PAS versionne : il reste prive.
echo Pour enregistrer une nouvelle version plus tard : double-cliquez sur Commit.bat
pause
