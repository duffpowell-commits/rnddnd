# The town kit: rnddnd's own art
Look locked by Duff, Dec 21 2026 ("Lock in rnddnd's look"): an old lamplit town going under a marsh, where the
rich still hold masked balls. It is a picture, not a story change: same map, tiles, fight and numbers.
Everything here is made in code by `tools/town/src`. No bought, downloaded or generated art.

## What is in
| Part | Files | State |
|---|---|---|
| The Cellar Door room | 30 pieces in `assets/models/town/`, each `rnddnd_town_<name>_v1` | in the game |
| First-person hands | `fist_*`, one per hero (skin, glove, sleeve), closed round a `prop_*`: sword, rapier, staff, axe, knife, lantern, key | in the game |
| Drowned guest (red scarf) and drowned footman | `body_guest`, `body_footman` | in the game |
| Bard | `body_bard` + lute and rapier | in the game |
| Knight, mage, rogue, barbarian | `body_*` + sword, staff, knife, axe (`tools/town/src/party.py`) | in the game |
| Three outfits per hero (Duff, Dec 24 2026) | `body_<hero>1` worn, `body_<hero>` seasoned, `body_<hero>3` grand, and `fist_` the same (`looks.py`, `looks2.py`, `hands.py`) | in the game, by the hero's look (`Town.dressed()`) |
| A standing pose per hero for the pick screen | clip `Pose` in each `body_*`, `Town.pose()` | in the game as five pictures, `assets/ui/rnddnd_ui_hero_*` |

## How it loads
`scripts/rnd_town.gd` hands out pieces (`Town.piece`), bodies (`Town.body`) and glows. One material per piece.
A browser, or LOW graphics, gets `assets/models/town_lo/`: the same pieces, lighter.
- Built in metres; the game shows it at `Town.SCALE` 1.2 (tile 4 units = 3.334 m).
- `shaders/town.gdshader` paints pieces, `town_body.gdshader` paints anything on a skeleton. Scene ambient is off in
  both: `Town.set_fill()` sets how much light a surface gives itself (low in the cellar, high on the table map).
- Normals on pieces are painted in the piece's own space. Turn and mirror a piece freely; don't bend it.
- Bodies use the house skeleton (UAL bones), so any clip in `ual1/2_standard.glb` works. Add its name to `KEEP`
  in `tools/town/pack_bodies.gd`.

- First person draws two pieces per hand at the same spot: the hero's `fist_*` and the `prop_*` it holds. The left hand is
  the same fist, mirrored. A new item only needs a `prop_*` with its grip at the origin, about 27 mm thick.
- `EARTH_Y` (the dirt under the flagstones) must stay below the lowest point of every floor piece, or it shows as flat patches.
- LOW graphics and browsers get the light set, so judge art in both. The start-up test (`quality.gd`) decides which.

- Paint only carries an alpha channel on pieces that glow (it costs double on the phone). The browser build ships
  phone compression only; a desktop browser that can't read it is meant to
  have Godot unpack it. Seen working in headless Chromium only; desktop Safari has not been tried.
- Browser size, Dec 22 2026: 28 MB of game files plus the 32 MB engine, 29 MB if the host squeezes them (it doesn't
  yet). With KayKit the game files were 16 MB.
- Everything you hold draws on `HANDS_LAYER`, with one soft light of its own; only the lamp's bloom stays with the room. A rule
  test looks at the real layers. `tools/town/review_views.gd` takes the pictures reviewers ask for (`docs/renders/town_review.jpg`).

## Faces and poses (Dec 22 2026)
- `tools/town/src/people.py` builds a head on bone: brow ridge, cheek arch, jaw corner, a wedge nose, lids round a real
  eyeball. All five heroes use it. The older face (`mk.Face`) is only on the bard's unused rags version.
  Shape first, paint later: `python3 clay.py knight` draws it in grey in about 20 seconds.
- `Town.pose("knight")` hands back a hero standing their own way and breathing, with sword, staff, axe or lute where the
  pose wants it. Turn them to the camera; nothing else to set.
- A pose is a few lines in `tools/town/poses.gd` (where hips, feet and hands go; the limbs are solved to reach). Look with
  `pose_shots.gd -- out.png live knight`, then `add_poses.gd` writes it into both sets.

- **Hero buttons** (lobby, `game.gd` `_hero_pick`): one 264 x 300 picture per hero and outfit, the same for phones and browsers. Still pictures,
  not live 3D, so the lobby costs an old phone nothing. After changing a body or a pose, run
  `pick_pictures.gd -- /tmp`, shrink each `pick_<hero>.png` to 264 x 300 and save it as `assets/ui/rnddnd_ui_hero_<hero>_v1.webp`.

- A face is one row of numbers in `tools/town/src/people.py` (jaw, chin, cheek, nose, brow, mouth) plus `fit` (wider, longer). Look at
  all five side by side before changing one: `tools/town/heads.gd` (`LOW=1` for the light set).
- A hand closes on what it holds by touch: `tools/town/grip.gd` bends each finger, joint by joint, until its own skin meets the piece, and
  sends the thumb round the near side. `poses.gd` bakes the result into every clip and the pick-screen pose, once per set, because skin and
  handles differ a little between the two. After changing a body or a piece run `tools/town/add_poses.gd` (a minute or two; name heroes to do
  only those). Where a piece sits in a hand is `Town.grip_at()`. A pose says "shaft" and a height, or "knob"; the hand sets itself down there.
  `tools/town/grip_shots.gd` shows every hand up close (`LOW=1` for the light set, `FOV=5` for closer).

## Rebuild a piece
pip: numpy scipy scikit-image numba trimesh embreex fast-simplification xatlas pillow. `export TOWN_OUT=/some/folder/`
1. `cd tools/town/src && python3 cellar.py wall0 1024` (also `held.py`, `hands.py`, `drown.py`, `bard.py`; bodies then need `skin.py`).
2. `python3 tools/town/pack_paint.py $TOWN_OUT assets/models/town c_ 1024 wall0` (prefix `c_` room, `h_` hands, `bd_` bodies)
3. `godot --headless --path . --script tools/town/pack_meshes.gd -- $TOWN_OUT res://assets/models/town c_ wall0`,
   or `pack_bodies.gd` for a body.
4. Look at it: `tools/town/room_shots.gd` (first person from any tile, or the map), `lineup.gd` (the five heroes; add `pose`), or
   `heads.gd` (faces up close).
The light set: `tools/town/src/lowtown.sh`.

A hero's body is baked by `looks.py`, not by `party.py` or `bard.py` alone: `python3 looks.py knight3 2048 && python3 skin.py knight3`
(`knight2` is today's outfit and comes out as plain `knight`). It puts the same neck (`neck2`) on everyone, lower and further forward, so no
head stands on a post. Cloaks are a part named `clk`: they hang from the back and don't follow the arms. The barbarian's chest and arms
are one skin (`bare`), or his shoulders open when he lifts them. In the light set `looks.py` keeps faces, hands, boots and
hats finer than the rest (`keep`): thinned like a cloak, fingers sink into a staff, a boot comes off its sole and a beret folds up.
All fifteen on the pick screen: `docs/renders/town_outfits.jpg`.

## The logo
`python3 tools/town/src/logo.py /tmp/logo.png` draws a quick one in about 5 seconds; its first lines say how to make the real file. It needs
pip's `bpy` (Blender as a Python module), `fonttools` and `pillow`. Its letters are Cinzel, in `tools/town/src/fonts/`. Each run comes out the same (fixed seed).

## The interface
Cloth, paper and wax for every button and panel, in two renders of about a minute each (pip's `bpy`, `pillow`, `numpy`):
`python3 tools/town/src/ui_pieces.py a /tmp/ui 32`, the same with `b`, then `cut`, which writes `assets/ui/rnddnd_ui_*_v1.webp`. Two picture pixels to a canvas unit.
`scripts/ui_piece.gd` knows each piece's margins and sews the seam in code, so a wide button gets more stitches, not longer ones. A new piece: a row in
`CUT` and its shape in `ui_pieces.py`, a row in `KINDS` in `ui_piece.gd`; the rule tests check its picture, its seam and the colour words stand on.

## The app icon
A drowned guest with the logo's torch (Duff's pick, Jan 1 2027): the game's own `body_guest` and the torch from `logo.py`. `assets/launcher/` holds the
plain picture, the front and back layers a phone cuts to its own shape, and the one-colour version for themed home screens.

## Size of a build
A phone build keeps the graphics chip's own format as it is, so paint is most of the app. `addons/small_paint` squeezes every town paint file at
export (lossless) and `scripts/small_paint.gd` opens it again when it's first needed (about 10 ms for a whole body). In the editor and the tests the plain
`.webp` loads. `check_packs.py` fails a build that carries raw paint or misses a file. It also takes every
paint file out of the finished build and has the game's own code open it and compare it with the source (`open_paint.gd`). On a phone, a missing or
damaged file is logged and the piece turns plain grey; the game goes on. The outfits first made the app 161 MB bigger; squeezed, the
whole set is about 5 MB more than before them.

## Limits the tests hold
A piece at most 8,000 triangles (light 2,600), a body at most 50,000 (light 16,000), every piece has its mesh and three paint files, and every
body has every clip the room asks it to play (`test_town_*`).
