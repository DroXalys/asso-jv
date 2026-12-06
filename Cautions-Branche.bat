@echo off
setlocal
cd /d "%~dp0"
set BR=feature/cautions
set H=donnees\_cautions
git rev-parse --git-dir >nul 2>&1
if errorlevel 1 goto nogit
if not exist "%H%\index.cautions.html" goto nofiles
for /f "delims=" %%b in ('git rev-parse --abbrev-ref HEAD') do set CUR=%%b
echo Branche actuelle : %CUR%
if "%CUR%"=="%BR%" goto onbranch

set BASE=main
git rev-parse --verify main >nul 2>&1
if errorlevel 1 set BASE=master
if not "%CUR%"=="%BASE%" (
  echo Retour sur %BASE% pour partir de la version stable...
  git checkout %BASE%
  if errorlevel 1 goto fail
)
echo.
echo Creation de la branche %BR% a partir de %BASE%
git rev-parse --verify %BR% >nul 2>&1
if errorlevel 1 (git checkout -b %BR%) else (git checkout %BR%)
if errorlevel 1 goto fail

:onbranch
echo.
echo Ajout de la gestion des cautions sur %BR%
copy /y "%H%\index.cautions.html" index.html >nul
copy /y "%H%\LISEZMOI.cautions.txt" LISEZMOI.txt >nul
git add -A
if exist message-commit.txt (git commit -F message-commit.txt) else (git commit -m "Gestion des cautions")
if exist message-commit.txt del message-commit.txt

git remote | findstr /r "." >nul
if errorlevel 1 goto noremote
echo.
echo Envoi vers le depot distant...
git push -u origin %BR%
goto fin

:noremote
echo.
echo Aucun depot distant configure : la branche existe seulement sur ce PC.
goto fin

:nogit
echo Pas de depot Git ici.
goto fin
:nofiles
echo Fichiers des cautions introuvables (deja traites ?).
goto fin
:fail
echo Echec du changement de branche : fermez l'appli et lancez Commit.bat si des fichiers sont modifies, puis recommencez.
goto fin

:fin
echo.
git branch
echo.
echo Vous etes sur la branche indiquee par * ci-dessus. Pour en changer : Changer-Branche.bat
pause
