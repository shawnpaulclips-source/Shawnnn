"""Builds the weapon models. Usage: build_weapons.py OUT_DIR PREVIEW_DIR [name ...]. Exits 1 on a fault."""
import inspect
import sys
from pathlib import Path

from parts import finish, kit, picture
import guns
import melee

SMALL = {"nail", "pencil", "round_9mm", "round_556", "round_357", "round_308", "shell_12g", "shell_flare", "nail_strip", "whetstone", "ammo_box"}
MEDIUM = {"mag_m9", "mag_m4", "fuel_can", "flashlight", "rib", "rock", "board", "screwdriver"}
MODELS = {n: f for m in (guns, melee) for n, f in inspect.getmembers(m, inspect.isfunction)
          if f.__module__ == m.__name__ and not n.startswith("_") and n not in ("rail", "guard", "trigger")}


def main():
    out, shots = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    shots.mkdir(parents=True, exist_ok=True)
    bad = 0
    for name in sys.argv[3:] or MODELS:
        kit.reset()
        MODELS[name]()
        faults = finish(name, out, {"max_tris": 14000}, 256 if name in SMALL else 512 if name in MEDIUM else 1024)
        picture(shots / f"{name}.png")
        tris = sum(len(p.vertices) - 2 for o in kit.meshes() for p in o.data.polygons)
        print(f"{'FAULT' if faults else 'OK   '} {name}: {tris} triangles, {(out / (name + '.glb')).stat().st_size // 1024} KB", flush=True)
        for f in faults:
            print("      ", f, flush=True)
        bad += bool(faults)
    sys.exit(bad > 0)


if __name__ == "__main__":
    main()
