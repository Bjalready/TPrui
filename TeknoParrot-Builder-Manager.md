Ce second script PowerShell est un gestionnaire de portabilité et lanceur silencieux pour l'émulateur arcade TeknoParrot, conçu pour rendre une installation facilement déplaçable d'un disque dur ou d'un PC à un autre.
Il fonctionne selon deux modes distincts : un mode silencieux (-auto) pour l'intégration dans des frontends (LaunchBox, RocketLauncher) et un mode graphique (GUI) pour la configuration et la maintenance.

1. Détection et synchronisation des chemins (Sync-PortablePaths)

• Réécriture des profils XML (UserProfiles\*.xml) : Parcourt tous les profils de jeux TeknoParrot et met à jour les balises <GamePath> et <GamePath2> pour remplacer l'ancienne lettre de lecteur par le lecteur cible (ou reconstruire le chemin complet vers un dossier ROMs spécifique).
• Mise à jour des frontends : Détecte et actualise automatiquement les chemins d'exécutables et de ROMs dans les fichiers de configuration de RocketLauncher (Emulators.ini) et LaunchBox (Emulators.xml).
• Mémorisation : Sauvegarde les préférences (disque cible, dossier relatif des ROMs, chemin RocketLauncher) dans un fichier settings.ini.

2. Mode automatique et lancement furtif (-auto)

Lorsqu'il est appelé en ligne de commande avec le paramètre -auto (et éventuellement le nom d'un jeu ou --profile=...) :
1. Nettoyage : Ferme toute instance déjà ouverte de TeknoParrotUi.exe.
2. Synchronisation instantanée : Met à jour silencieusement tous les chemins XML et frontends sur le lecteur courant.
3. Lancement masqué : Démarre TeknoParrotUi.exe avec l'argument du profil ciblé (ou --startMinimized) et utilise l'API Windows (user32.dll / ShowWindow) pour cacher immédiatement la fenêtre de l'interface TeknoParrot, ne laissant visible que le jeu.

3. Interface graphique de gestion (TeknoParrot Builder Manager)

Lancée sans le paramètre -auto, la fenêtre graphique propose plusieurs outils de maintenance :
• Section 1 — Synchronisation globale : Permet de choisir un disque cible (C: à Z:), d'opter entre un simple changement de lettre de lecteur ou un dossier ROMs fixe, et d'appliquer la mise à jour à l'ensemble de la collection.
• Section 2 — Gestion par jeu & Réparation intelligente :
	• Liste tous les jeux avec un indicateur d'état ([OK] si l'exécutable existe, [!] s'il est introuvable) et permet d'éditer manuellement un chemin.
	• Vérifier manquants : Liste dans le journal tous les profils dont le chemin est vide ou cassé.
	• Réparer les chemins : Indexe l'intégralité du dossier ROMs et utilise un algorithme de calcul de score (comparaison des noms de dossiers, mots-clés du titre du jeu, nom du fichier XML et dossier parent d'origine) pour retrouver et corriger automatiquement les exécutables déplacés ou renommés.
• Journal & Lancement : Affiche les opérations en direct dans une console intégrée (également enregistrée dans loader.log) et permet de lancer TeknoParrot en mode masqué.
