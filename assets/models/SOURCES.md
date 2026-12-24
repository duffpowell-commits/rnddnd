# 3D models and animation sources

| File | Source | Licence |
|---|---|---|
| `ual1_standard.glb` | Quaternius, Universal Animation Library (UAL1) "Standard", quaternius.itch.io/universal-animation-library | CC0 (public domain) |
| `ual2_standard.glb` | Quaternius, Universal Animation Library 2 "Standard", root-motion export (`UAL2_Standard_RM.glb`), quaternius.itch.io/universal-animation-library-2 | CC0 (public domain) |

Both share one 65-bone humanoid skeleton (UE5 mannequin names). UAL2 is loaded as clip library
`ual2/` on top of UAL1's mannequin. Neither pack has a kick or side-step strafe clips.
List every new model or clip pack here.

## KayKit (rnddnd)

Everything in `kaykit/` is copied byte-for-byte out of the zips in `packs/` by
`tools/unpack_kaykit.py`, which first checks each zip against the SHA-256 in `packs/PACKS.md`
(`python3 tools/unpack_kaykit.py --check` -> `KAYKIT UNPACK PASS`). Author: Kay Lousberg,
kaylousberg.com. Licence: CC0 (LICENSE.txt inside each zip). Textures stay embedded in the GLBs
(project import default `gltf/embedded_image_handling=3`), so no loose texture copies.

| Files | Zip | Licence |
|---|---|---|
| `kaykit/rnddnd_dungeon_*_v1.glb` (33 pieces: floor, walls, doorway, pillars, torches, candle, key, chest, stairs, props) | KayKit-Dungeon-Remastered-1.0.zip | CC0 |
| `kaykit/rnddnd_hero_{knight,mage,rogue,barbarian}_v1.glb` (model + its own clips) | KayKit-Character-Pack-Adventures-1.0.zip | CC0 |
| `kaykit/rnddnd_monster_skeleton_{minion,warrior}_v1.glb` (model + its own clips) | KayKit-Character-Pack-Skeletons-1.0.zip | CC0 |

These characters use KayKit's own rig and clips, not the shared UAL mannequin (`Character3D`):
see docs/DECISIONS.md, Dec 20 2026.

Dec 21: 7 more dungeon pieces unpacked (lit torch, key, lit candle, large rubble, shield banner,
hanging keyring, stacked boxes). The first-person weapons are not separate files: they are meshes
inside the hero GLBs above (`1H_Sword`, `1H_Axe`, `Knife`, `2H_Staff`, `Knife_Offhand`).
