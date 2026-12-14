@echo off
title Club JV - photos prises avec un telephone
rem A lancer UNE FOIS sur le PC du club : autorise les telephones du meme reseau (partage de connexion, Wi-Fi)
rem a envoyer leurs photos a l'appli. Seul le port 8766 est ouvert, et il ne sert que la page des photos.
rem Pour annuler : Autoriser-Photos-Telephone.bat retirer
net session >nul 2>&1
if errorlevel 1 (
  echo Demande des droits administrateur...
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '%1' -Verb RunAs"
  exit /b
)
echo.
netsh http delete urlacl url=http://+:8766/ >nul 2>&1
netsh advfirewall firewall delete rule name="Club JV - photos telephone" >nul 2>&1
if /i "%1"=="retirer" (
  echo Autorisation retiree : les telephones ne peuvent plus envoyer de photos.
  goto fin
)
echo Autorisation du port 8766 pour les telephones du reseau local...
netsh http add urlacl url=http://+:8766/ sddl=D:(A;;GX;;;WD)
netsh advfirewall firewall add rule name="Club JV - photos telephone" dir=in action=allow protocol=TCP localport=8766 remoteip=localsubnet profile=any
echo.
echo Termine. Fermez la fenetre du serveur puis relancez Demarrer-Club-JV.bat :
echo la ligne "Photos (telephone) : actif" doit s'afficher.
:fin
echo.
pause
