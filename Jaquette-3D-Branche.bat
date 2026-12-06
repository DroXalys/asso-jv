@echo off
setlocal
cd /d "%~dp0"
set BR=feature/jaquette-3d
set H=donnees\_jaquette3d
git rev-parse --git-dir >nul 2>&1
if errorlevel 1 goto nogit
if not exist "%H%\index.jaquette3d.html" goto nofiles
for /f "delims=" %%b in ('git rev-parse --abbrev-ref HEAD') do set CUR=%%b
echo Branche actuelle : %CUR%
if "%CUR%"=="%BR%" goto onbranch

echo.
echo [1/3] Sur %CUR% : on garde la version sans jaquette 3D
copy /y "%H%\index.base.html" index.html >nul
copy /y "%H%\LISEZMOI.base.txt" LISEZMOI.txt >nul
git add -A
git diff --cached --quiet
if errorlevel 1 git commit -m "Avancees precedentes (theme par utilisateur, outils git)"

echo.
echo [2/3] Creation de la branche %BR%
git rev-parse --verify %BR% >nul 2>&1
if errorlevel 1 (git checkout -b %BR%) else (git checkout %BR%)
if errorlevel 1 goto fail

:onbranch
echo.
echo [3/3] Ajout de la jaquette 3D sur %BR%
copy /y "%H%\index.jaquette3d.html" index.html >nul
copy /y "%H%\LISEZMOI.jaquette3d.txt" LISEZMOI.txt >nul
git add -A
if exist message-commit.txt (git commit -F message-commit.txt) else (git commit -m "Jaquette 3D flottante")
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
echo Pour l'envoyer plus tard : git remote add origin URL puis git push -u origin %BR%
goto fin

:nogit
echo Pas de depot Git ici.
goto fin
:nofiles
echo Fichiers de la jaquette 3D introuvables (deja traites ?).
goto fin
:fail
echo Echec du changement de branche. Rien n'a ete perdu : relancez apres avoir ferme l'application.
goto fin

:fin
echo.
git branch
echo.
echo Vous etes maintenant sur la branche %BR% (voir ci-dessus).
echo Pour changer de branche, lancez Changer-Branche.bat
pause
