Volumover Remote v4 (Luanti/Minetest)
=====================================

Nouveautés v4
-------------
- **Sauvegardes persistantes** des sélections (par joueur) via ModStorage.
- Restauration **automatique** de la dernière sélection à la connexion.
- Nouvelles commandes distantes: `save`, `load`, `list`, `delete`, `load_last`.
- La GUI v4 ajoute des boutons **Save/Load/List/Delete**.

Installation
------------
1. Dézipper ce dossier dans `mods/`.
2. Activer le mod pour votre monde.
3. Lancer le monde. Le mod crée:
   - <world>/volumover_inbox
   - <world>/volumover_outbox

Chat-commands utiles
--------------------
- `/corner_volume_1`, `/corner_volume_2` : définissent la sélection (met aussi à jour la "dernière sélection").
- (Optionnel) Des commandes de sauvegarde peuvent être ajoutées en jeu si besoin — mais tout est pilotable depuis la GUI.

Protocole JSON (fichiers dans <world>/volumover_inbox)
------------------------------------------------------
- `{"actor":"Pseudo","op":"corner1"}` / `{"actor":"Pseudo","op":"corner2"}`
- `{"actor":"Pseudo","op":"show"}`
- `{"actor":"Pseudo","op":"save","args":{"name":"maison"}}`
- `{"actor":"Pseudo","op":"load","args":{"name":"maison"}}`
- `{"actor":"Pseudo","op":"list"}`  → réponse `{names:["maison","tour",...]}`
- `{"actor":"Pseudo","op":"delete","args":{"name":"maison"}}`
- `{"actor":"Pseudo","op":"load_last"}`
- `{"actor":"Pseudo","op":"move","args":{"dx":1,"dy":0,"dz":0}}`
- `{"actor":"Pseudo","op":"rot","args":{"dir":"left","pivot":"center"}}`

Notes
-----
- Les opérations s'exécutent côté serveur en **VoxelManip** (très rapides).
- Rotation de `param2` pour les nodes `facedir`/`colorfacedir`.
- Métadonnées/inventaires copiés si présents.
- Joueurs dans le volume transportés.