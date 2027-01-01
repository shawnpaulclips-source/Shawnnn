"""Prove the finished zombie can be torn apart: reads zombie.glb the way a game does and fails on anything wrong."""
import json
import struct
import subprocess
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
GAME = HERE.parents[1] / "game/models/zombie"
TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def read(path):
    raw = path.read_bytes()
    n = struct.unpack_from("<I", raw, 12)[0]
    g, blob = json.loads(raw[20:20 + n]), raw[28 + n:]

    def get(i):
        a = g["accessors"][i]; b = g["bufferViews"][a["bufferView"]]; w = WIDTH[a["type"]]
        x = np.frombuffer(blob, TYPES[a["componentType"]], a["count"] * w, b.get("byteOffset", 0) + a.get("byteOffset", 0))
        return x.reshape(-1, w) if w > 1 else x
    return g, get


def world(g):
    from mathutils import Matrix, Quaternion, Vector
    out = {}

    def walk(i, m):
        n = g["nodes"][i]
        q = n.get("rotation", [0, 0, 0, 1])
        m = m @ Matrix.LocRotScale(Vector(n.get("translation", [0, 0, 0])), Quaternion((q[3], *q[:3])), Vector(n.get("scale", [1, 1, 1])))
        out[i] = np.array(m)
        for c in n.get("children", []):
            walk(c, m)
    for r in g["scenes"][0]["nodes"]:
        walk(r, Matrix())
    return out


def outside(tree, p):
    """True if the point sits outside the skin: most straight lines from it cross the skin an even number of times."""
    spot = tree.find_nearest(p)
    if spot[3] < 0.0005 or spot[3] > 0.03:
        return False
    votes = 0
    for d in RAYS:
        count, at = 0, p.copy()
        while count < 20:
            hit = tree.ray_cast(at, d)
            if hit[0] is None:
                break
            count += 1; at = hit[0] + d * 1e-5
        votes += count % 2 == 0
    return votes >= 4


def main():
    faults = []
    want = lambda ok, text: faults.append(text) if not ok else None
    info = json.loads((GAME / "parts.json").read_text())
    g, get = read(GAME / "zombie.glb")
    place, mesh = world(g), {}
    for i, n in enumerate(g["nodes"]):
        if "mesh" not in n:
            continue
        prims = g["meshes"][n["mesh"]]["primitives"]
        want(len(prims) == 1, f"{n['name']}: more than one material")
        p = prims[0]; a = p["attributes"]
        v = get(a["POSITION"]).astype(float)
        if "skin" in n:
            j, w = get(a["JOINTS_0"]), get(a["WEIGHTS_0"]).astype(float)
            want("JOINTS_1" not in a, f"{n['name']}: more than 4 bones on a point")
            want(np.abs(w.sum(1) - 1).max() < 0.01, f"{n['name']}: bone weights do not add up")
            bind = np.zeros((len(v), 60)); np.add.at(bind, (np.arange(len(v))[:, None], j), w)
        else:
            m = place[i]; v = v @ m[:3, :3].T + m[:3, 3]; bind = None
        mesh[n["name"]] = dict(v=v, f=get(p["indices"]).reshape(-1, 3).astype(int), w=bind, mat=g["materials"][p["material"]]["name"],
                               slit="targets" in p, n=get(a["NORMAL"]))
    fingers = [s + d for s in ("Left", "Right") for d in ("Thumb", "Index", "Middle", "Ring", "Little")]
    pieces = ["Head"] + fingers + [s + p for s in ("Left", "Right") for p in ("UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot")]
    expect = [f"{k}_{p}" for p in pieces for k in ("Part", "Flesh", "Cap", "CapEnd")] + [f"{k}_{p}" for p in ("Torso", "Chest", "Belly", "Scalp") for k in ("Part", "Flesh")]
    expect += [f"Rib_{s}_{i:02d}" for s in "LR" for i in range(1, 13)] + [f"Organ_{o}" for o in ("Brain", "Heart", "LungL", "LungR", "EyeL", "EyeR", "Liver", "Stomach", "Guts", "Trachea", "Tongue")]
    expect += [f"Bone_{b}" for b in ("Skull", "SkullCap", "Jaw", "Neck", "NeckTop", "Spine", "Pelvis", "Sternum", *[p for p in pieces if p != "Head"])] + ["Cap_LeftEye", "Cap_RightEye", "Cavity_Torso"]
    for name in expect:
        want(name in mesh, f"{name} is missing")
    for name in ("LeftLowerLeg", "RightLowerLeg", "Torso"):
        want(mesh[f"Part_{name}"]["slit"] and mesh[f"Flesh_{name}"]["slit"], f"{name}: no Slit blend shape")
    want({m["mat"] for k, m in mesh.items() if k.startswith("Part_")} == {"Zombie_Skin"} and len({m["mat"] for m in mesh.values()}) == 2, "should use exactly two materials")

    key = lambda v: [tuple(x) for x in np.round(v, 5)]

    def border(m):
        k = key(m["v"]); seen = {}
        for f in m["f"]:
            for a, b in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0])):
                e = (k[a], k[b]); seen[e] = seen.get(e, 0) + 1
        return {e for e in seen if (e[1], e[0]) not in seen and e[0] != e[1]}
    rim = {n: border(m) for n, m in mesh.items() if n.startswith("Part_")}
    at = {n: dict(zip(key(m["v"]), range(len(m["v"])))) for n, m in mesh.items() if n.startswith(("Part_", "Cap"))}
    joins = {**info["comes_off"], **info["panel_in"]}
    for child, parent in joins.items():
        shared = {e for e in rim[child] if (e[1], e[0]) in rim[parent]}
        want(len(shared) > 4, f"{child} does not meet {parent}")
        pts = {p for e in shared for p in e}
        gap = max(np.abs(mesh[child]["w"][at[child][p]] - mesh[parent]["w"][at[parent][p]]).max() for p in pts)
        want(gap < 0.02, f"{child} / {parent}: the seam opens when the body bends ({gap:.2f})")
        shade = min(mesh[child]["n"][at[child][p]] @ mesh[parent]["n"][at[parent][p]] for p in pts)
        want(shade > 0.97, f"{child} / {parent}: the seam shows in the shading ({shade:.2f})")
        if child in info["comes_off"]:
            stem = child[5:]
            for cap in (f"Cap_{stem}", f"CapEnd_{stem}"):
                miss = sum(p not in at[cap] for p in pts)
                want(miss == 0, f"{cap} leaves {miss} of {len(pts)} rim points open")
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    global RAYS
    RAYS = [Vector(x).normalized() for x in np.random.default_rng(1).normal(size=(5, 3))]
    skin = [(m["v"], m["f"]) for k, m in mesh.items() if k.startswith("Part_")]
    n = np.cumsum([0] + [len(v) for v, _ in skin])
    tree = BVHTree.FromPolygons(np.concatenate([v for v, _ in skin]).tolist(), np.concatenate([f + o for (_, f), o in zip(skin, n)]).tolist())
    poke = {}
    for name, m in mesh.items():
        if name.startswith(("Bone_", "Organ_", "Rib_", "Flesh_", "Artery_", "Cavity")) and not name.startswith(("Organ_Eye", "Bone_Teeth", "Organ_Tongue")):
            mid = np.concatenate([m["v"], m["v"][m["f"]].mean(1)])
            if any(k in name for k in ("Skull", "Jaw", "Head", "Scalp", "Brain")):  # the mouth is open to the air, so measure from the middle of the head
                c = Vector((0, 1.62, 0.03)); out = 0
                for p in map(Vector, mid):
                    d = (p - c).normalized(); hit = tree.ray_cast(c + d * 0.4, -d, 0.4)
                    past = (p - c).length - 0.4 + hit[3] if hit[0] is not None else 0
                    out += 0.0005 < past < 0.015  # further than that is the back of the throat, seen between the lips
            else:
                out = sum(outside(tree, Vector(p)) for p in mid)
            if out:
                poke[name] = out
    want(max(poke.values(), default=0) <= 12, f"insides poke through the skin: {poke}")

    moves = {a["name"]: a for a in g.get("animations", [])}
    want(set(moves) == set(info["clips"]), f"moves in the file and the list differ: {set(moves) ^ set(info['clips'])}")
    for name, facts in info["clips"].items():
        if name not in moves:
            continue
        a = moves[name]; end = max(get(x["input"]).max() for x in a["samplers"])
        want(abs(end - facts["seconds"]) < 0.02, f"{name} lasts {end:.2f} s, listed as {facts['seconds']}")
        want(len(a["channels"]) > 20, f"{name} moves only {len(a['channels'])} joints")
        for c in a["channels"] if facts["loops"] else ():
            x = get(a["samplers"][c["sampler"]]["output"]); jump = min(np.abs(x[0] - x[-1]).max(), np.abs(x[0] + x[-1]).max())
            want(jump < 0.01, f"{name} jumps when it loops at {g['nodes'][c['target']['node']]['name']}")
        want(not any(g["nodes"][c["target"]["node"]]["name"] == "Root" and np.ptp(get(a["samplers"][c["sampler"]]["output"]), axis=0).max() > 1e-4 for c in a["channels"]), f"{name} moves the Root bone")

    tri = info["triangles"]
    shown = sum(x for k, x in tri.items() if k.startswith(("Part_", "Organ_Eye", "Bone_Teeth", "Organ_Tongue")))
    want(shown <= 20000, f"untouched body is {shown} triangles, budget 20000")
    r = subprocess.run(["node", "validate.cjs", *map(str, sorted(GAME.glob("*.glb")))], cwd=HERE.parent, capture_output=True, text=True)
    want(r.returncode == 0, r.stdout)
    print(f"{len(mesh)} meshes, {len(moves)} moves, {shown} triangles untouched, poking through: {poke or 'nothing'}")
    for f in faults:
        print("FAIL", f)
    print("OK" if not faults else f"{len(faults)} faults")
    return bool(faults)


if __name__ == "__main__":
    import bpy  # noqa: F401  (provides mathutils)
    sys.exit(main())
