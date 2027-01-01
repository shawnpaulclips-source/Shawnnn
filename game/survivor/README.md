# The survivor and the metal bars

    var s: Survivor = Game.make("survivor/survivor")
    s.id = &"house_12"                          # remembered by this, so give each home its own
    s.temper = Survivor.Temper.TRICKSTER        # optional, random otherwise
    spawn(s, position, yaw)                     # from a Level
    add_child(Game.make("survivor/metal_bar"))  # an Item, 1 m long

All adults. Someone already captive, a partner, dead or left behind removes themselves when spawned again, so a level can
spawn everybody without checking. Keep to three loaded near the player. `armed` is -1 random, 0 no, 1 yes.
A captive or partner who is near you and following comes along to the next level by themselves, with their bars and sack.

| Temper | How they are |
| --- | --- |
| `LONER` | Warns you off. Runs if unarmed |
| `VIOLENT` | Shoots, or charges with a knife. Gives up to a gun from a distance, then jumps you if you walk up without aiming |
| `SOUR` | Needles you. Makes you wait for every order, and sometimes hides what they find |
| `FRIENDLY` | Comes over with a gift and stays |
| `TRICKSTER` | The same, then robs your pack once your back is turned |

`Survivor.state_of(id)` is empty, `&"free"`, `&"captive"`, `&"partner"`, `&"dead"` or `&"left"`, and `Survivor.count(state)`
counts them. `fear` and `trust` run 0 to 1. Any `Zombie` may hunt a survivor by having `target` set to them: they are in group
`people` and have `hurt(amount, from)`. Hurt while dead or out cold, they are bitten into and emit `eaten(by)`.
`go_out(seconds)` and `is_out()` are for being unconscious, and `bandaged(joint)` tells them someone helped.

## What the player does

| To | Do this |
| --- | --- |
| Make them freeze | Point a gun at them. Without a gun of their own, a raised blade works too |
| Get past their gun | Catch them before they aim, raise both empty hands and walk up, or hit or shoot them |
| Take the gun | Close your hand on it |
| Tie with a bar | Press it on wrists, ankles or chest. Take the other end and bring your hands together, or hold the trigger |
| Tie to a post | Do the same beside something thin and fixed, up to 18 cm thick |
| Take a bar off | Make a fist on it and hold the trigger |
| Knock them out | Two or three hard hits to the head. Keep going and the skull gives way |
| Feed them to a zombie | Drag them to one while they are out |
| Patch them up | Hand them a bandage |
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
