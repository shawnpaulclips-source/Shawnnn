# Gore and radiation looks

Written for the Compatibility renderer on a Quest 3. No screen reading, no Decal nodes, no GPU particles, no edits to `project.godot` needed.
See everything at once in `gallery.tscn`. Check it with `gore_test.tscn`.

Always get materials through `GoreLook`. It fills in the noise textures; a shader loaded by hand has none and looks wrong.

## Bodies

```gdscript
GoreLook.dress(model)                                  # any model: keeps its textures, adds wet meat, shining eyes
GoreLook.dress(model, GoreLook.rotten(4))              # corrosion 1 to 5. Level 5 splits glow green
GoreLook.dress(model, GoreLook.burnt(true))            # charred; true keeps embers in the cracks
GoreLook.dress(model, GoreLook.melted(Vector4(0, 1.62, 0.08, 0.2)))  # melts a face: rest position, radius
n.material_override = GoreLook.body(false, texture)    # one skin material
n.material_override = GoreLook.body(true)              # raw meat: caps, flesh, organs
```

`dress()` goes by mesh name: `Flesh_ Cap_ CapEnd_ Organ_ Bone_ Rib_` become meat, anything with `Eye` gets eyeshine, the rest is skin.
Call it before code that stores materials. It returns the materials, so you can change them later:

| Uniform on `body` | Does |
| --- | --- |
| `blood`, `blood_dry` | Blood over the whole surface, 0 to 1, then browning |
| `corrosion`, `burn`, `ember`, `melt`, `ash` | 0 to 1 each, and they mix |
| `beat`, `beat_rate` | Metres a heart swells (0.004 is plenty), beats a second |
| `grain_scale` | 3 for a rat, 1 for a person, 0.5 for a giant |
| `has_rest` | `false` on rigid meshes without `CUSTOM0` (`dress()` sets it) |
| `skin_a`, `skin_b`, `rot_glow` | Colours when there is no texture |

`body` is for a body that has been opened. `body_intact` has the same uniforms but 4 painted wounds and no holes, and is
much cheaper: use `GoreLook.make(&"body_intact", ...)` or swap a material's `shader` until the first cut.

Wounds use the same uniforms as `shaders/flesh.gdshaderinc`. Negative depth is an old wound and oozes black.
A capsule that runs right through the body at depth 1 leaves a hole you can see through.
`GoreLook.open_wounds(owner, materials, first_index)` makes wounds from that index on curl open over 2.5 seconds.
`GoreLook.peel_strip(length, width)` is a strip of skin; raise its material's `peeled` from 0 to 1 as the blade drags.

## Blood on the world: `GoreFX`

Same `spray(at, dir, amount)`, `drip(at)` and `warm_up(camera)` as `scripts/core/gore.gd`, with an optional colour at the end, plus:

```gdscript
Gore.pool(at, width)                                   # spreads under a body
Gore.hand_print(at, normal, fingers, GoreFX.SOOT)      # BLOOD by default; SOOT for burnt zombies
Gore.boot_print(at, toes, is_left)                     # dent in ash; pass GoreFX.BLOOD for a bloody one
Gore.draw_stroke(from, to, normal, width, GoreFX.CHALK)
```

Colours: `BLOOD BLACK_BLOOD TOXIC CHALK SOOT ASH_DENT`. Blood runs down walls and dries over about two minutes.
260 marks share one draw call, and the oldest goes first. These extra calls work on `Gore` once it points at `gore_fx.gd`.

## Hands and weapons: `BloodCoat`

`BloodCoat.on(item).add(0.3)` on each hit, `.wash()` in water. It runs along the blade, drips off the handle, and dries brown.
It adds one draw call per mesh while bloody and none while clean.

## Levels: `RadSky`

```gdscript
var sky := RadSky.new()
sky.look = RadSky.Look.NIGHT      # DAY, NIGHT, FLIGHT (ash falls upward), INDOORS, CLEAN (the base before the flight)
sky.lightning_every = 25.0
add_child(sky)
sky.radiation = meter             # 0 to 1, any time: green, closer haze
sky.raining = true                # black rain
```

It brings its own WorldEnvironment and sun, so a level must not have another.

| Shader | Use |
| --- | --- |
| `scorched` | Walls, floors, cars. Takes every `grime.gdshader` uniform plus `burn`, `ember`, `ash`, `wet`, `rust` |
| `toxic` | Glowing sludge on a flat plane |
| `haze` | `GoreLook.haze(radius)`. Large see-through balls are the costliest thing here: one or two in view |
| `flash_shadow` | `GoreLook.flash_shadow(pose)`, a person burned onto a wall, 3 poses |

`HorrorLight` under any Light3D: `EMERGENCY` (red one second in three), `FLICKER`, `DYING` (then emits `went_dark`), `FIRE`, `GEIGER`.
`Visor` under the camera is the gas mask lens. Breath fogs it, `splash(0.4)` bloodies it, a hand across the face wipes it.

## Not yet known

Frame rate on a real Quest 3. If it is too slow, drop `haze` first, then use `flesh_intact.gdshader` on distant bodies.
`tools/make_textures.py` bakes the textures.
