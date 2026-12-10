Ce script PowerShell est un gestionnaire de portabilité et de maintenance (GUI + CLI) pour l'émulateur d'arcade TeknoParrot. Son objectif principal est de rendre une installation de TeknoParrot (et ses frontends associés) totalement nomade sur un disque dur externe ou une clé USB, en ajustant automatiquement les chemins d'accès lorsque la lettre de lecteur change sous Windows.

1. Modes de fonctionnement

Le script fonctionne selon deux modes distincts selon la présence du paramètre -auto :

A. Mode Silencieux (-auto)

Conçu pour être appelé directement par un frontend (LaunchBox, RocketLauncher, Hyperspin, etc.) au lancement d'un jeu :
1. Nettoyage : Ferme toute instance déjà ouverte de TeknoParrotUi.exe.
2. Synchronisation automatique : Détecte la lettre de lecteur actuelle ($CurrentDrive) et met à jour à la volée tous les chemins dans les profils XML et les configurations des frontends.
3. Lancement furtif : Démarre TeknoParrotUi.exe (soit minimisé, soit avec un profil de jeu spécifique passé en argument --profile=...) et utilise l'API Windows (user32.dll / ShowWindow) pour masquer totalement la fenêtre de l'interface.

B. Mode Interface Graphique (GUI)

S'ouvre par défaut si aucun paramètre n'est passé. Il propose une fenêtre Windows Forms divisée en deux sections principales :

2. Détail des fonctionnalités


Section 1 : Synchronisation Portable (Sync-PortablePaths)

• Détection et sauvegarde : Lit et enregistre les préférences dans un fichier settings.ini (lecteur cible, dossier relatif des ROMs, chemin vers RocketLauncher).
• Mise à jour des profils XML (UserProfiles\*.xml) : Modifie les balises <GamePath> et <GamePath2> selon deux stratégies :
	• Mode simple : Remplace uniquement la lettre de lecteur (ex: D:\... devient E:\...).
	• Mode dossier fixe : Force un chemin relatif spécifique (ex: \Roms\TeknoParrot) tout en conservant la sous-arborescence du jeu.
• Mise à jour des Frontends :
	• RocketLauncher : Modifie Emu_Path et Rom_Path dans le fichier Emulators.ini détecté ou sélectionné.
	• LaunchBox : Met à jour le chemin <ApplicationPath> de l'émulateur TeknoParrot dans Data\Emulators.xml.

Section 2 : Vérification, Réparation et Tri des jeux

• Inspecteur individuel : Liste tous les profils XML avec un indicateur d'état ([OK] si le fichier exécutable existe, [!] s'il est introuvable) et permet de modifier manuellement le chemin d'un jeu.
• Vérification des manquants (Manquants) : Scanne tous les profils et affiche dans le journal (loader.log et la console intégrée) les jeux non configurés ou dont l'exécutable est introuvable.
• Réparation intelligente (Reparer) : Indexe tout le dossier des ROMs et utilise un algorithme de calcul de score (basé sur le nom du fichier XML, le titre du jeu <GameName>, et le nom du dossier parent d'origine) pour retrouver automatiquement les exécutables déplacés ou renommés.
• Tri automatique (Trier fichiers) : Renomme les dossiers racines de chaque jeu dans le répertoire des ROMs pour qu'ils correspondent exactement au nom officiel <GameName> du profil XML (en nettoyant les caractères interdits sous Windows) et met à jour les fichiers XML en conséquence.

3. Points d'attention dans le code actuel (Bugs détectés)

Si tu comptes utiliser ou modifier ce script, quelques lignes contiennent des erreurs de syntaxe ou des oublis qui bloqueront certaines fonctions :
1. Fonction manquante (Save-ManagerSettings) : Elle est appelée à plusieurs endroits (changement de disque, sauvegarde d'un jeu, synchronisation), mais elle n'est définie nulle part dans le script, ce qui générera une erreur à l'exécution.
2. Bouton de lancement non ajouté : À la ligne $form.Controls.Add (juste avant $cmbDrives.Add_SelectedIndexChanged), il manque ($btnLaunch) à la fin de l'instruction, ce qui empêche le bouton vert "Lancer TeknoParrotUi.exe" d'apparaître.
3. Erreurs de syntaxe dans les blocs Reparer et Trier fichiers :
	• Dans Reparer : $.Name et $.Extension sont écrits sans le underscore ($_.Name et $_.Extension), et l'échappement du point dans l'expression régulière (^.) manque d'antislash (^\.).
	• Dans Trier fichiers : Les antislashs \ ont disparu dans plusieurs chaînes (ex: "" + $txtRelRoms.Text.Trim('') au lieu de "\" + $txtRelRoms.Text.Trim('\'), ou -split '\' au lieu de -split '\\').
