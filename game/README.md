# The game project

Godot 4.8, Compatibility renderer (OpenGL ES 3, multiview), built for a standalone Quest 3. Metres, Y up.
One thread owns each folder. Edit only your own; ask the owner for changes elsewhere.

| Folder | Holds |
| --- | --- |
| `scripts/`, `tests/`, `project.godot` | Player, hands, backpack, basic zombie, level switching |
| `world/<id>/<id>.tscn` | One level each. Ids: `base`, `flight`, `crash`, `street`, `fort`, `radio_room`, `holding` (example) |
| `opening/`, `wasteland/` | Everything those levels are made of |
| `weapons/` | One item per file, for example `weapons/m9_pistol.gd` |
| `creatures/` | Monsters and animals, for example `creatures/zombie_dog.gd` |
| `shaders/gore/` | Gore, blood and radiation looks |
| `models/`, `audio/` | Files from the model and sound threads |

## Levels

Root node extends `Level`. Set `start` (the player faces its -Z), and add a floor on physics layer 1 under it.
Override `begin(player)` and `retry(player)`. Emit `finished(&"")` to go to the next level in `Game.ORDER`,
or `finished(&"fort")` to pick one. `spawn(enemy, position, yaw)` adds an enemy that hunts the player.
The player, whatever is in their hands, and the backpack move between levels on their own.

## Game (autoload)

- `Game.player`, `Game.level`, `Game.flags[&"deck"] = &"spared"` for story facts.
- `Game.day` (starts at 1), `Game.next_day()` and the signal `Game.day_started(day)`. Only the bed calls `next_day()`.
  Anything that changes over time (zombie brains, loot, objectives) reads `Game.day`, never its own counter.
- `Game.noise(at, metres)`: every enemy in range hears it. Call it for every gunshot, clap or broken window.
- `Game.make("weapons/m9_pistol")`: builds a `.tscn` or `.gd` by path. Returns null if nobody has made it yet, so check.

- `Game.is_slow`, `Game.set_slow(on)`, `Game.slow_left`: slow motion on B or Y. The world slows, hands stay in real time.
  In `_physics_process` and `_process`, `dt` is world time, so anything that uses it slows down for free. Never count
  steps. The `dt` passed to `blade`, `blunt` and `strike` is real time, for judging how fast a hand moved.

## Items you can hold

Extend `Item` (a RigidBody3D). Anything in the tree that does can be grabbed, dropped, thrown and packed.

- Set `title`, `mass` (kilograms), `size` (its box in metres, centred on the origin; this is what packing uses), and add a shape with `box(size)`.
- `hold`: a Transform3D for its place in the hand. Leave null to keep the angle it was grabbed at. In the hand, -Z points out of the thumb side of the fist, so a blade runs along -Z and a pistol needs its own turn.
- `blade_base`, `blade_tip`: set both, in item space, and it cuts and stabs with no other code.
- `use()` runs when the trigger is pulled. `held_by.trigger` is the analog value, and `held_by.buzz(strength, seconds)` shakes the controller.
- `strike(hand, dt)`: for things that hit with their own end, such as an axe head. Return true to replace the usual blade and club handling.
- `flip()` is A or X. `at_mouth(player, dt)` runs every step it is held to the mouth.
- `grabbed(hand)` and `released(velocity, spin)` can be overridden. Call super.
- A second hand: read `Game.player.hands` (0 left, 1 right): `global_position`, `is_fist()`, `item`.

Food for people, monsters or the dog: add the item to group `food` and set metadata `food_kind` to `treat`, `meat`, `water` or `ration`.
Ripped-off zombie parts are already `meat`. An item is held while `held_by` is not null.

## Enemies

Extend `Enemy` (`scripts/core/enemy.gd` lists every method). Override `blade`, `blunt`, `shot`, `grab`, `release`,
`hear`, `burn`, `is_dead`, `is_calm`, `head_position`. Call `super._ready()`. `target` is the player. Emit `died` once.
To hurt the player: `target.hurt(amount, from_position)`.
`Zombie` (`scripts/zombie/zombie.gd`) is the full humanoid, and can be extended.
Set `body_glb` before adding a `Zombie` to give it another body with the same bone and part names. Any missing piece is skipped.
For a person, extend `Zombie`, set `wounds.mortal = true` (they bleed out, and die without a heart or lungs) and override
`_think(dt)` and `_animate_stand()`. `sim.tie(&"LeftHand", &"RightHand", 0.06)` binds joints on people and zombies alike,
and `sim.untie()` and `sim.is_tied()` go with it. Also set `bound[&"wrists"]`, `&"ankles"` or `&"torso"` so it stops clawing or walking.
Guns call `enemy.shot(from, to, power)` on each node in group `enemies` and use the nearest hit.

## Player

`health` (0 to 100), `hurt(amount, from)`, signals `was_hurt`, `fell`, `clapped(at, speed)`.
`pace` and `strength` are multipliers for hunger, weight and tiredness. `rooted = true` holds the feet still.
`camera` is the head, `hands[0]` left, `hands[1]` right, `wrist` a node on the left wrist for the watch.
Hands are also in group `player_hand`, and the player in group `player`.
`mouth_position()`, `back_position()`, `hip_position()`, `fade(0..1)`, `place(transform)`, `pack.contents`.

## Gore and sound

`Gore.spray(at, direction, 0..1)`, `Gore.drip(at)`. `Sfx.play(&"gunshot_rifle", at, volume_db)`, `Sfx.loop(name, parent, volume_db)`.

Skin, blood, sky and light effects come from `shaders/gore/`; its own README lists them. `shaders/flesh.gdshader` is a
cheaper skin to fall back to. Any skin shader must keep: `wound_a[24]` (vec4: start xyz, radius),
`wound_b[24]` (vec4: end xyz, depth 0..1, negative when old), `int wound_count`, `bool is_meat`, `float shrink`,
`sampler2D albedo_tex`, `bool has_albedo`, `sampler2D noise_tex`. Positions are rest-pose skeleton space, which
each vertex carries in `CUSTOM0.xyz`.

Physics layers: 1 world, 2 items, 3 player.

## Budget for the whole view

An untouched body is one merged mesh (`model.whole`) and splits into its pieces at the first wound. Making a zombie takes
tens of milliseconds, so spawn them in `_ready()` or `begin()`, behind the fade, not in the middle of a fight.
Loops and looped sounds: files ending in `_loop` loop by themselves.

72 frames a second. Stay under 200 draw calls and 500,000 triangles, four lights, no real-time shadows, no screen-reading
shaders (`SCREEN_TEXTURE`), no Decal nodes, no GPU particles over a few dozen.

## Checks

    godot --headless --import
    godot --headless --xr-mode off --fixed-fps 72 res://tests/tests.tscn

`ONLY=word` runs matching tests. `test_every_level_loads` covers each new level. Put your own tests in your folder.
Use typed GDScript, and commit the `.uid` and `.import` files Godot writes.
