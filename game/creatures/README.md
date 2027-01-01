# Creatures

Everything here extends `Enemy`, so hands, blades, guns and noise work on all of it.
Build one with `Game.make("creatures/<name>")` and place it with `level.spawn(creature, at, yaw)`. They face +Z.

Test yard: level id `creatures`. Press a name on the board.

| Name | What it does |
| --- | --- |
| `dog_pack`, `zombie_dog` | Three dogs hunt together and one goes behind you. Bites the arm you block with. Pull its jaws apart with the other hand. |
| `zombie_cat` | Place it up high. Drops on your shoulders when you look away. `patience` in seconds sets how long it only watches. |
| `rat_swarm`, `zombie_rat` | `count`. Food first, then bodies, then you. Climbs you when you stand still. |
| `biscuit` | The dog you can keep. Kneel, hold out a fist, feed it twice, grab the collar. `start_free(trust)` skips all that. |
| `cook` | Brings his own stove. Eat from the bowl. Two spilled bowls and he attacks. |
| `nurse_adeline` | Give her a bandage, or anything in group `medicine`. Then she heals you. |
| `radio_man` | Needs 20 quiet seconds. Then he warns you about crowds, wherever you are. |
| `sergeant_pike` | Orders every zombie within 25 m at you. His plate stops six rounds. Hold up `dog_tags` for a salute. |
| `the_twins` | Cut the flesh between them. Signal `parted(friend, foe)`. |
| `collector` | Pays for eyes and ears. |
| `choir` | Nine heads, each killed on its own. Does not move. Pulls you in. |
| `burnt_man` | Give him water. Set `route` to where he should lead you. Signal `route_opened`, flag `burnt_route`. |
| `surgeon` | Replaces up to three lost limbs. |
| `old_maggie` | Brings her own chair and tame rats. Sit with her, hurt no rats. |
| `listener` | Blind. Hears steps, noise and the real microphone. |

Items: `dog_treat`, `chew_bone`, `dog_tags`, `gift_hand`, `stew_bowl`, and `DogGear.make(&"helmet" / &"vest" / &"bandana")`.

`Game.flags[<name>]` is `wary`, `talk`, `friend`, `hostile` or `dead`. Biscuit: `biscuit` is `free` or `left`, `biscuit_trust` 0 to 100.
Set `Game.flags[&"day"]` to a number that goes up each day, and Biscuit gets hungry by it. Without it a day is 20 minutes.

The microphone (Listener, Radio Man, Biscuit's head tilt) needs `audio/driver/enable_input=true` in `project.godot` and
`RECORD_AUDIO` in the Android export. Without them it reads as silence.

Dialogue is subtitles. Drop `audio/voice/<id>.wav` in and pass that id to `say()` to voice a line.

A new monster: extend `Monster`, set `shape`, and override `on_meet`, `on_calm`, `wants`, `on_given`, `on_threat`, `on_hurt`.

Tests: `godot --headless --xr-mode off --fixed-fps 72 res://creatures/tests/creature_tests.tscn` (`ONLY=word` for some).
Pictures: `SHOT=people` with `res://creatures/tests/shots.tscn`.

Models: `build/` makes every `.glb` with Blender as a Python module. The animals are sculpted from scratch there. The human bodies start
from the MakeHuman base mesh and targets, which are CC0.
