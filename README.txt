Volumover Remote v3 (Luanti/Minetest)
====================================

Contenu
-------
- Mod serveur `volumover_remote` (VoxelManip) avec contrôle par fichiers JSON
- Prise en charge des commandes distantes :
  - corner1 / corner2 : définit les coins à la position du joueur
  - show             : visualise le volume sélectionné (particules)
  - move             : déplace le volume (dx,dy,dz)
  - rot              : rotation 90° autour de Y (left/right), pivot center|min

Installation
------------
1. Dézipper ce dossier dans `mods/`.
2. Activer le mod pour votre monde.
3. Lancer le monde. Le mod crée:
   - <world>/volumover_inbox
   - <world>/volumover_outbox

Utilisation rapide
------------------
En jeu, donnez-vous les coins via la GUI (Corner 1 / Corner 2), puis utilisez Move/Rotate.

Format des commandes (JSON)
---------------------------
Exemples écrits dans <world>/volumover_inbox/xxxx.json :
- {"actor":"singleplayer","op":"corner1"}
- {"actor":"singleplayer","op":"corner2"}
- {"actor":"singleplayer","op":"show"}
- {"actor":"singleplayer","op":"move","args":{"dx":1,"dy":0,"dz":0}}
- {"actor":"singleplayer","op":"rot","args":{"dir":"left","pivot":"center"}}

Le mod écrit la réponse dans <world>/volumover_outbox/xxxx.json

Notes
-----
- Les opérations s'exécutent côté serveur en VoxelManip (très rapide).
- La rotation conserve param2 des nodes facedir/colorfacedir.
- Les métadonnées/inventaires sont copiés si présents.
- Les joueurs à l'intérieur du volume sont transportés.