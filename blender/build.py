"""Build every model in models/ (or the ones named) into out/. Exits 1 if any model has a fault."""
import importlib.util
import subprocess
import sys
from pathlib import Path

import kit

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"


def build(path):
    spec = importlib.util.spec_from_file_location(path.stem, path)
    model = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(model)
    kit.reset()
    model.build()
    rules = getattr(model, "RULES", {})
    objs = kit.meshes()
    for o in objs:
        kit.bake_modifiers(o)
        kit.repair(o, fill_holes=not rules.get("allow_open", False))
        if not o.data.uv_layers:
            kit.unwrap(o)
    faults = kit.check(objs, **rules)
    kit.preview(objs, OUT / f"{path.stem}.png", path.stem)
    kit.export(objs, OUT / f"{path.stem}.glb")
    levels = [kit.lods(o) for o in objs]
    for i, group in enumerate(zip(*levels), 1):
        kit.export(group, OUT / f"{path.stem}_lod{i}.glb")
    kit.export(kit.collider(objs), OUT / f"{path.stem}_collider.glb")
    return faults


def main():
    OUT.mkdir(exist_ok=True)
    paths = [HERE / "models" / f"{n}.py" for n in sys.argv[1:]] or sorted((HERE / "models").glob("*.py"))
    bad = 0
    for p in paths:
        faults = build(p)
        bad += bool(faults)
        print(f"{'FAIL' if faults else 'OK  '} {p.stem}")
        for f in faults:
            print(f"     {f}")
    files = [str(f) for p in paths for f in sorted(OUT.glob(f"{p.stem}*.glb"))]
    bad += subprocess.run(["node", str(HERE / "validate.cjs"), *files], cwd=HERE).returncode
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
