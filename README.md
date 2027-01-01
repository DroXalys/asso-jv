# Gestion Club Jeux Vidéo

Application de gestion pour une association de jeux vidéo : membres et cotisations, prêt de jeux et de consoles, ventes, caisse et comptabilité.

Elle tourne sur un seul PC Windows, sans installation ni connexion internet. Tout tient dans un dossier : on double-clique sur un fichier et l'appli s'ouvre dans le navigateur.

![Tableau de bord](docs/captures/dashboard.png)

## Objectif

Remplacer les fiches papier et les tableurs du club par un outil unique, simple à utiliser pendant les permanences :

- savoir en un coup d'œil qui a emprunté quoi, ce qui est en retard et ce qui reste à payer ;
- enregistrer une location, un retour ou une cotisation en quelques clics ;
- tenir la caisse et la comptabilité de l'association sans double saisie ;
- garder les données au club, sur le PC, avec des sauvegardes automatiques.

## Fonctionnalités

### Au comptoir
- **Tableau de bord** : actions rapides (nouvelle location, retour, encaissement, vente), horloge avec la prochaine permanence, chiffres clés de la saison.
- **Locations** : un ou plusieurs articles d'un coup, durée fixe, prolongation, retours (y compris en retard ou groupés), suivi des impayés.
- **Cautions** : caution par console (et par jeu si on le souhaite), encaissée avant la location, rendue ou retenue en partie au retour.
- **Contrôle au retour** : liste de contrôle de l'exemplaire (disque, rayures, notice, boîtier, manettes, câbles…). Un défaut apparu pendant la location propose de retenir une partie de la caution.
- **Consoles compatibles** : lors d'une location, les consoles compatibles avec les jeux choisis sont mises en avant (rétrocompatibilité comprise).

![Locations en cours](docs/captures/locations.png)

### Catalogue
- Jeux et consoles, un exemplaire par article, avec sa référence, son état, sa disponibilité et ses filtres.
- **Fiche en 3D** : un boîtier 3D dessiné par l'appli, aux proportions de la plateforme. On peut le faire tourner, l'ouvrir ou le retourner. Les défauts cochés dans la liste de contrôle apparaissent sur le boîtier.
- **Notice** à côté du boîtier : état de l'exemplaire, action principale (louer, rendre, vendre), genre, nombre de joueurs et notes modifiables d'un clic.
- Photo de l'exemplaire pour les consoles. La jaquette 3D peut être masquée dans les Paramètres pour un PC modeste.

![Catalogue](docs/captures/catalogue.png)
![Fiche d'un jeu avec son boîtier 3D](docs/captures/fiche.png)

### Gestion du club
- **Membres** : carte et badge, cotisations association et club par saison, historique des locations. Le n° de carte est attribué par saison, dans l'ordre des inscriptions ; il reste modifiable à la main, avec double vérification et trace au journal.
- **Jours de fermeture** : semaines de fermeture de la saison et fermetures exceptionnelles. Les retours prévus ces jours-là sont reportés à la prochaine ouverture.
- **Ventes** : mise en vente de jeux depuis le catalogue, encaissement.
- **Caisse** : ouverture automatique au début de la permanence, fond repris de la dernière clôture, clôture avec contrôle d'écart.
- **Comptabilité** : recettes et dépenses, trésorerie, export pour tableur. Les cautions sont suivies à part, car ce ne sont pas des recettes.
- **Le bureau** : les membres du bureau, avec un profil et un code PIN pour chacun, et un thème personnel par profil.
- **Outils** : journal des actions, statistiques, import depuis des fichiers Excel ou CSV (des modèles sont fournis dans `modeles/`).
- **Idées d'achat** : des suggestions de jeux pas encore au catalogue, classées par un score club sur 100 (genres et plateformes les plus loués, notes de la base en ligne [RAWG](https://rawg.io)), avec une liste d'achats où le bureau vote. Une clé API RAWG gratuite est nécessaire ; seuls des critères de recherche sont envoyés, jamais les données des membres.

### Un outil agréable à utiliser
- **10 thèmes** : Pro clair et Pro sombre, Néo-Tokyo, Sakura, Manga, Arcade 8-bit, Matsuri, Matsuri clair, Pixel Jour et Pixel Nuit.
- **Menu** sur le côté ou en haut de l'écran.
- **Compagnons en pixel art**, en 16 bits ou en 8 bits : ils se promènent dans le menu et réagissent aux actions validées. Pendant les permanences, un petit stand avec un vendeur apparaît.
- **Mini-jeu « La course du bureau »** sur la page Le bureau : on choisit son personnage, on saute les blocs et on ramasse les pièces. Le record du club est enregistré avec le profil qui l'a fait.

![Page Le bureau et son mini-jeu](docs/captures/bureau.png)
![Paramètres : thèmes et apparence](docs/captures/parametres.png)

### Données et sécurité
- Une seule base pour tous les navigateurs du PC, mise à jour en direct.
- Copie automatique chaque jour (60 jours conservés), export et restauration en un clic.
- Chiffrement optionnel de la base, avec un mot de passe du club à renouveler chaque année et un code de récupération.

## Démarrer

1. Copier le dossier sur le PC du club (Windows).
2. Double-cliquer sur **`Demarrer-Club-JV.bat`**. Une fenêtre noire s'ouvre (le petit serveur local) et l'appli s'affiche dans le navigateur.
3. Laisser la fenêtre noire ouverte pendant l'utilisation. L'appli est accessible depuis n'importe quel navigateur du PC à l'adresse `http://localhost:8765`.

Pour découvrir l'appli sans saisir de vraies données : **Paramètres › Démonstration › Charger des données de démonstration** (proposé tant que la base est vide).

Le mode d'emploi complet se trouve dans [`LISEZMOI.txt`](LISEZMOI.txt). Les nouveautés de chaque version sont dans **Paramètres › Version de l'application**.

## Organisation du dossier

| Élément | Rôle |
|---|---|
| `index.html` | l'application (un seul fichier, aucune dépendance) |
| `serveur.ps1` | serveur local en PowerShell, déjà présent dans Windows |
| `Demarrer-Club-JV.bat` | lanceur |
| `modeles/` | modèles d'import pour les membres, le catalogue et les locations en cours |
| `donnees/` | base et sauvegardes : créé au premier lancement, **jamais versionné** |
| `docs/captures/` | captures d'écran de ce README |

Les captures ont été faites avec les données de démonstration : les noms qu'on y voit sont fictifs.
