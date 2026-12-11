Ce script PowerShell est un gestionnaire de portabilité et un lanceur pour l'émulateur d'arcade TeknoParrot (TeknoParrot Builder Manager). Il permet de rendre une installation sur disque externe ou clé USB indépendante de la lettre de lecteur attribuée par Windows, tout en gérant les profils de jeux et les frontends associés.

1. Fonctionnement des deux modes d'exécution

• Mode automatique (-auto) : Le script ferme toute instance active de TeknoParrotUi, met à jour silencieusement la lettre de lecteur dans tous les profils XML et les fichiers des frontends, puis lance le jeu ciblé (--profile=...) ou l'interface en arrière-plan de manière totalement masquée via l'API Windows user32.dll.
• Mode interface graphique (par défaut) : Sans paramètre, il ouvre une fenêtre Windows Forms sombre permettant de configurer, réparer et organiser l'ensemble de la collection.

2. Détection et persistance des paramètres

• Sauvegarde locale : Les choix de l'utilisateur (disque cible, dossier relatif des ROMs, chemin RocketLauncher) sont mémorisés dans un fichier settings.ini à la racine.
• Détection intelligente : Au démarrage, le script scanne automatiquement les 30 premiers profils XML de UserProfiles ou les dossiers du disque (roms, games, jeux) pour deviner l'emplacement des jeux.
• Compatibilité Frontends : Il recherche automatiquement les fichiers de configuration de RocketLauncher (Emulators.ini) et de LaunchBox (Emulators.xml) afin de synchroniser leurs chemins d'accès.
• Sécurité des données : Avant toute opération de masse (synchronisation, réparation ou tri), une archive ZIP horodatée des profils XML est créée dans un dossier Backups.

3. Fonctionnalités principales de l'interface

• Synchronisation Portable (Sync-PortablePaths) :
	• Mode simple : Remplace uniquement la lettre de lecteur (ex: D: vers E:) dans les balises GamePath et GamePath2 des XML ainsi que dans RocketLauncher et LaunchBox.
	• Mode dossier fixe : Reconstruit intégralement les chemins des ROMs en fonction d'un dossier racine relatif défini par l'utilisateur.
• Gestion individuelle des jeux : Permet de parcourir la liste des profils (marqués [OK] si l'exécutable existe ou [!] s'il est introuvable) et de modifier manuellement le chemin d'un jeu.
• Vérification des manquants : Analyse tous les profils XML et affiche dans le journal (loader.log) la liste des jeux non configurés ou dont le fichier cible est introuvable.
• Réparation automatique (Reparer) : Indexe l'ensemble du dossier des ROMs et utilise un algorithme de scoring (basé sur le nom du fichier XML, le titre du jeu et l'ancien dossier parent) pour retrouver et relier automatiquement les exécutables déplacés.
• Tri et renommage (Trier fichiers) : Renomme chaque dossier de jeu selon le nom officiel propre (GameName) extrait du profil XML et met à jour les chemins dans tous les profils associés.
