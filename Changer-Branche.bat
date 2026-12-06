@echo off
setlocal
cd /d "%~dp0"
echo Branches disponibles :
git branch
echo.
git status --short
echo.
echo (Si des fichiers sont listes au-dessus, lancez d'abord Commit.bat.)
set /p NOM=Nom de la branche a ouvrir (ex main) : 
if "%NOM%"=="" goto fin
git checkout %NOM%
:fin
echo.
git branch
pause
