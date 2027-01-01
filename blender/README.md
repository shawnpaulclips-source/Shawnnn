# Blender model kit

Claude writes a model as a script in `models/`, and this builds it without opening Blender.

    ./setup.sh                       # Blender 5.3.1 plus the plug-ins
    .venv/bin/python build.py        # every model, or name one: build.py example_crate
    .venv/bin/python test_kit.py     # proves the checker catches broken models

Each model gets a GLB, two lighter versions for distance, a collision shape and a four-view picture in `out/`.
The build fails if a model has holes, flipped or flickering faces, floating parts, bad UVs, the wrong size, or too many triangles or materials.

On GitHub, the "Build 3D models" action does the same on every push. Its files are under Artifacts on the run page.

A model file defines `build()` and optionally `RULES` (see `check()` in `kit.py`): `max_tris`, `max_materials`, `size` in metres, `allow_open`.
