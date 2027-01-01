# The tearable zombie

An adult body turned into a corroded, irradiated zombie that comes apart. The game files are in `game/models/zombie/`:

| File | Use |
|---|---|
| `zombie.glb` | Full version: every piece, the insides, one skeleton, 21 moves |
| `zombie_lod1.glb`, `zombie_lod2.glb` | One-mesh versions for distance, about 5,500 and 1,800 triangles. Same skeleton, no moves inside: play the ones from `zombie.glb` |
| `parts.json` | Which piece joins which, move timings, triangle counts |

Metres, Y up, facing +Z, feet at the origin. Bones use Godot's humanoid names plus `Root`, `Jaw`, `LeftEye`, `RightEye`.
The jaw opens by turning around its X axis, negative in the file's own axes.

## Names

`<X>` is `Head`, or `Left`/`Right` plus `UpperArm`, `LowerArm`, `Hand`, `Thumb`, `Index`, `Middle`, `Ring`, `Little`, `UpperLeg`, `LowerLeg`, `Foot`.

| Mesh | What it is |
|---|---|
| `Part_<X>`, `Part_Torso` | Outer skin. Show these on an untouched zombie, with the eyes, teeth and tongue |
| `Flesh_<X>` | Muscle under the skin, seen through holes |
| `Cap_<X>` | Raw stump left on the body when `<X>` comes off |
| `CapEnd_<X>` | Raw end of the piece that came off |
| `Part_Chest`, `Part_Belly`, `Part_Scalp` | Panels to hide for a torn-open chest, belly or skull. Each has a `Flesh_` layer under it |
| `Cavity_Torso` | Inside wall of the body, needed once chest or belly is open |
| `Rib_L_01`..`12`, `Rib_R_01`..`12` | Single ribs, each can be pulled out |
| `Organ_*` | `Brain`, `Heart`, `LungL`, `LungR`, `Liver`, `Stomach`, `Guts`, `Trachea`, `Tongue`, `EyeL`, `EyeR` |
| `Bone_*`, `Artery_*` | Skeleton and arteries, already cut at every joint |
| `Cap_LeftEye`, `Cap_RightEye` | Empty sockets, show when an eye is out |

## Tearing a piece off

Hide `Part_`, `Flesh_`, `Bone_` and `Artery_<X>` and everything further down that limb on the body, then show `Cap_<X>`.
On the loose copy show the same pieces plus `CapEnd_<X>`. `comes_off` in `parts.json` gives the order down each limb.
`LowerLeg` is cut 10 cm above the knee, so the back of the knee stays in one piece with the slit.

The `Slit` blend shape (0 to 1) opens a cut behind each knee on `Part_` and `Flesh_LeftLowerLeg` / `RightLowerLeg`, and across the throat on `Part_` and `Flesh_Torso`.

Two materials: `Zombie_Skin` on every `Part_`, `Zombie_Inside` on the rest. An untouched zombie is about 18,700 triangles.

## Moves

All are in place: the game moves the body. Speed is the ground speed each loop is drawn for, and "lands" is when the hand, teeth or thrown thing connects.

| Move | Seconds | Loops | Speed m/s | Lands at |
|---|---|---|---|---|
| `Idle` | 4.0 | yes | | |
| `Walk` | 1.5 | yes | 0.62 | |
| `Run` | 0.733 | yes | 2.3 | |
| `Limp_Left`, `Limp_Right` (the named leg is hurt) | 1.7 | yes | 0.40 | |
| `Crawl` | 1.6 | yes | 0.38 | |
| `Lie` | 3.0 | yes | | |
| `Rise` (from `Lie`) | 3.5 | | | |
| `Attack_Right` | 1.3 | | | 0.54 |
| `Attack_Both` | 1.5 | | | 0.60 |
| `Bite` | 1.9 | | | 0.72 |
| `Attack_Tool` (overhead, right hand) | 1.467 | | | 0.62 |
| `Throw` (right hand lets go) | 1.6 | | | 0.74 |
| `Floor_Reach` (from `Crawl`, grabs an ankle) | 1.6 | | | 0.66 |
| `Scream` | 2.3 | | | |
| `Laugh` | 2.4 | | | |
| `Hit` | 0.6 | | | |
| `Stagger` (ends 0.30 m back) | 1.2 | | | |
| `Death_Forward`, `Death_Back` | 1.4 | | | |
| `Eat` (kneeling) | 2.4 | yes | | |

## Build

    .venv/bin/python zombie/make.py     # about a minute, add --quick for small textures
    .venv/bin/python zombie/check.py    # every cut, seam, cap and move

`extract.py` and `reduce.py` made `source/` from the two projects below and only need running again to change the source body.

## Credits

- Body: MakeHuman base mesh through [MPFB2](https://github.com/makehumancommunity/mpfb2), CC0.
- Skeleton, arteries and most organs: BodyParts3D, © The Database Center for Life Science licensed under CC Attribution 4.0 International, through [human-atlas](https://github.com/ashemag/human-atlas). Warped, simplified and recoloured here. **The game must show this credit.**
- Lungs, liver, teeth, muscle layer and stumps are made by the scripts.
