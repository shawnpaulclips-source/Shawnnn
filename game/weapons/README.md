# Weapons

`Game.make("weapons/<id>")` builds any of these. Every one except `combat_knife` and `flashlight` extends `Weapon`.

- Guns: `m9_pistol` `m4_rifle` `pump_shotgun` `revolver` `hunting_rifle` `flare_gun` `nail_gun`
- Blades and tools: `combat_knife` `fire_axe` `hatchet` `machete` `cleaver` `kitchen_knife` `meat_hook` `screwdriver`
  `claw_hammer` `crowbar` `baseball_bat` `sledgehammer` `shovel` `pitchfork` `chainsaw` `rock`
- From bodies: `rib` `severed_arm`. You make: `petrol_bottle`. Hammered in: `nail` `pencil`, and `board` to nail up
- Ammunition: `mag_m9` `mag_m4` `round_9mm` `round_556` `round_357` `round_308` `shell_12g` `shell_flare` `nail_strip`
  `box_9mm` `box_556` `box_357` `box_308` `box_12g` `nails`
- Also: `flashlight` `fuel_can` `whetstone`

Try them all in the level `weapon_range`.

## How they work in the hand

| Do this | What happens |
| --- | --- |
| Grip anywhere on a handle | It is held from there, the way round your hand was |
| Close the other hand further along | Two-handed. Let go with the first and the second keeps it |
| A or X | Drops the magazine, or closes a locked slide. Opens a revolver or flare gun. Turns a tool over. Stops the chainsaw |
| Bring a magazine to the gun, or a round or ammo box to its loading port | Loads it |
| Grab the slide, charging handle or bolt and pull back | Chambers a round, clears a jam |
| Slide the pump with the support hand | Pumps it |
| Let go of a small one at the left hip, a long one at the chest | It hangs there |
| Trigger on an ammo box | One round into the other hand |

## For other parts of the game

- Guns are in group `guns`: `muzzle`, `muzzle_dir` (item space), `rounds_left()`, `fire_from(from, direction, shooter) -> bool`.
- Enemies: `carry_by(fist)`, `drop_from()`, `throw_at(target, speed)`, `npc_damage`, `npc_reach`, `npc_cuts`, signal `taken_from(from)`.
- Fingers: `grip_kind` (`handle`, `pistol`, `fore`, `pinch`, `palm`), `grip_radius`, `support`.
- `Spike` (nail, pencil): `drive(speed)`, `into`, `depth`. An enemy with `nailed(at, direction, depth, item)` is told each blow.
- `Board`: `is_up()`, `batter(amount) -> bool` (true when it falls), signal `nailed_up`. It is solid once nailed.
- A door or crate in group `pry` with `pry(force: float)` is opened by the crowbar.
- `Fire.pool(at, radius, seconds)`, `Fire.ignite(enemy, seconds)`. Burning calls `enemy.burn(dt)` every step.
- `condition` is 1 new to 0 worn out.

Models are made by `blender/weapons/build_weapons.py`, which needs the Blender kit in `blender/`.

## Checks

    godot --headless --xr-mode off --fixed-fps 72 res://weapons/tests/weapon_tests.tscn
