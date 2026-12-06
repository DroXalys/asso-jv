@echo off
setlocal
rem Ce script est versionne par git : changer de branche le supprime ou le modifie PENDANT son execution.
rem On se relance donc depuis une copie dans le dossier temporaire.
if not "%~1"=="relance" (
  copy /y "%~f0" "%TEMP%\fusion_tmp.bat" >nul
  call "%TEMP%\fusion_tmp.bat" relance "%~dp0."
  exit /b
)
cd /d "%~2"
set BR=feature/cautions
set H=donnees\_fusion

where git >nul 2>nul
if errorlevel 1 ( echo Git est introuvable. & pause & exit /b 1 )
if not exist "%H%\index.final.html" ( echo Fichiers de fusion introuvables dans %H% & pause & exit /b 1 )

rem --- branche principale : main ou master
set MAIN=main
git rev-parse --verify main >nul 2>nul
if errorlevel 1 set MAIN=master

for /f "delims=" %%i in ('git rev-parse --abbrev-ref HEAD') do set CUR=%%i
echo Branche actuelle : %CUR%  (principale : %MAIN%)

rem --- 1. se placer sur la branche de la fonctionnalite (creee si besoin)
if /i not "%CUR%"=="%BR%" (
  git stash
  git rev-parse --verify %BR% >nul 2>nul
  if errorlevel 1 ( git checkout %MAIN% && git checkout -b %BR% ) else ( git checkout %BR% )
  if errorlevel 1 ( echo Impossible de changer de branche. & pause & exit /b 1 )
)

rem --- 2. mettre la version finale et commiter
copy /y "%H%\index.final.html" index.html >nul
copy /y "%H%\LISEZMOI.final.txt" LISEZMOI.txt >nul
git add -A
git diff --cached --quiet
if errorlevel 1 (
  git commit -F "%H%\message-fusion.txt"
  if errorlevel 1 ( echo Echec du commit. & pause & exit /b 1 )
) else ( echo Rien de nouveau a commiter sur %BR%. )

rem --- 3. fusion dans la branche principale
git checkout %MAIN%
if errorlevel 1 ( echo Impossible de passer sur %MAIN%. & pause & exit /b 1 )
git merge --no-ff %BR% -m "Fusion de %BR% : gestion des cautions"
if errorlevel 1 (
  echo.
  echo La fusion a echoue : annulation, rien n'est supprime.
  git merge --abort
  pause & exit /b 1
)

rem --- 4. suppression de la branche (locale puis distante)
git branch -d %BR%
for /f %%r in ('git remote') do (
  git push %%r %MAIN%
  git push %%r --delete %BR%
)

echo.
echo === Termine. Branches restantes : ===
git branch -a
git stash list
echo.
echo Ctrl+F5 dans l'application pour recharger.
pause
