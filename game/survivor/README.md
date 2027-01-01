# The survivor and the metal bars

    spawn(Game.make("survivor/survivor"), position, yaw)   # from a Level, once per game
    add_child(Game.make("survivor/metal_bar"))             # an Item, 1 m long, place as many as you like

Only one survivor ever exists. Once they are captive, a partner, dead or left behind, a second one removes itself, so
a level can spawn them without checking. `armed` is -1 random, 0 no, 1 yes, set before adding.
A captive or partner who is near you and following comes along to the next level by themselves, with their bars and sack.

`Game.flags[&"survivor"]` is `&"free"`, `&"captive"`, `&"partner"`, `&"dead"` or `&"left"`.
`survivor.fear` and `survivor.trust` run 0 to 1. Any `Zombie` may hunt the survivor by having `target` set to them.

## What the player does

| To | Do this |
| --- | --- |
| Make them freeze | Point a gun at them. Without a gun of their own, a raised blade works too |
| Get past their gun | Catch them before they aim, raise both empty hands and walk up, or hit or shoot them |
| Take the gun | Close your hand on it |
| Tie with a bar | Press it on wrists, ankles or chest. Take the other end and bring your hands together, or hold the trigger |
| Tie to a post | Do the same beside something thin and fixed, up to 18 cm thick |
| Take a bar off | Make a fist on it and hold the trigger |
| Stay | Flat palm toward them, fingers up |
| Follow | Scoop an open hand toward yourself twice |
| Fetch, search, bait | Point a fist, finger off the trigger, at an item, a place, or a zombie |
| Carry | Hand them something. Reach into the sack on their back to get it out |

Bars work on any `Zombie`. A tied one works itself loose after three minutes.

## Lines

`survivor_lines.gd` holds every line. A recording at `audio/voice/<id>.wav` plays by itself once it exists.

## Checks

    godot --headless --xr-mode off --fixed-fps 72 res://survivor/tests.tscn

`ONLY=word` picks tests and `PART=0/4` runs a quarter of them. `preview.tscn` saves stills to /tmp/shots.
