@echo off
chcp 65001 >nul
cd /d "%~dp0"
title Enregistrer une version (commit)

if not exist ".git" (
  echo Pas de depot Git ici : lancez d'abord Initialiser-Git.bat
  pause
  exit /b 1
)

rem --- Mode automatique : le message est lu dans message-commit.txt (depose par Claude)
if exist "message-commit.txt" (
  git add -A
  git commit -F "message-commit.txt"
  del "message-commit.txt"
  echo.
  git log --oneline -5
  timeout /t 8
  exit /b 0
)

rem --- Mode manuel : on demande la description
git status --short
echo.
set /p MSG=Description de cette version (Entree = annuler) : 
if "%MSG%"=="" ( echo Annule. & pause & exit /b 0 )

git add -A
git commit -m "%MSG%"
echo.
git log --oneline -5
pause
