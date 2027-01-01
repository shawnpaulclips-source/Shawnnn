"""Pull the raw body and anatomy out of the two public sources into source/*.npz.

Only needed to change which pieces are used. Everything in source/ is already committed.
  python zombie/extract.py <mpfb2 checkout> <human-atlas checkout>
"""
import gzip
import json
import re
import sys
from pathlib import Path

import numpy as np

OUT = Path(__file__).resolve().parent / "source"

# MakeHuman shape targets. Every shape used is an adult male one.
TARGETS = {
    "macrodetails/caucasian-male-young": 0.55, "macrodetails/caucasian-male-old": 0.45,
    "macrodetails/universal-male-young-averagemuscle-averageweight": 0.20,
    "macrodetails/universal-male-young-averagemuscle-minweight": 0.35,
    "macrodetails/universal-male-old-averagemuscle-minweight": 0.30,
    "macrodetails/universal-male-old-minmuscle-minweight": 0.15,
    "head/head-fat-decr": 0.7, "head/head-age-incr": 0.5,
    "cheek/l-cheek-volume-decr": 1.0, "cheek/r-cheek-volume-decr": 0.8,
    "cheek/l-cheek-inner-decr": 0.9, "cheek/r-cheek-inner-decr": 0.7,
    "cheek/l-cheek-bones-incr": 0.6, "cheek/r-cheek-bones-incr": 0.6,
    "eyes/l-eye-bag-in": 0.8, "eyes/r-eye-bag-in": 0.8,
    "eyes/l-eye-height2-incr": 0.5, "eyes/r-eye-height2-incr": 0.2,
    "nose/nose-volume-decr": 0.5, "nose/nose-septumangle-incr": 0.3,
    "asym/asym-jaw-1-l": 0.6, "asym/asym-eye-3-l": 0.5, "asym/asym-nose-1-r": 0.6,
    "asym/asym-brown-1-l": 0.6, "asym/asym-cheek-1-r": 0.6,
    "mouth/mouth-angles-down": 0.5, "mouth/mouth-upperlip-volume-decr": 0.7,
    "mouth/mouth-lowerlip-volume-decr": 0.6,
    "torso/torso-muscle-pectoral-decr": 0.2, "stomach/stomach-tone-incr": 0.5,
}


def human(root):
    data = root / "src/mpfb/data"
    verts, uvs, faces, face_uvs, groups, group = [], [], [], [], [], None
    for line in open(data / "3dobjs/base.obj"):
        s = line.split()
        if not s:
            continue
        if s[0] == "v":
            verts.append([float(x) for x in s[1:4]])
        elif s[0] == "vt":
            uvs.append([float(x) for x in s[1:3]])
        elif s[0] == "g":
            group = s[1]
        elif s[0] == "f":
            faces.append([int(c.split("/")[0]) - 1 for c in s[1:]])
            face_uvs.append([int(c.split("/")[1]) - 1 for c in s[1:]])
            groups.append(group)
    verts = np.array(verts)
    for name, weight in TARGETS.items():
        with gzip.open(data / "targets" / f"{name}.target.gz", "rt") as f:
            for line in f:
                if line.strip() and not line.startswith("#"):
                    i, *d = line.split()
                    verts[int(i)] += weight * np.array([float(x) for x in d])
    faces, face_uvs, groups = np.array(faces), np.array(face_uvs), np.array(groups)
    joint = {g[6:]: verts[np.unique(faces[groups == g])].mean(0) for g in np.unique(groups) if g.startswith("joint-")}

    rig = json.load(open(data / "rigs/standard/rig.game_engine.json"))
    weights = json.load(open(data / "rigs/standard/weights.game_engine.json"))["weights"]
    extra = json.load(open(data / "rigs/standard/weights.default.json"))["weights"]
    bones, parents, heads, tails, rows = [], [], [], [], []

    def at(end):
        if end["strategy"] == "CUBE":
            return joint[end["cube_name"][6:]]
        if end["strategy"] == "MEAN":
            return verts[end["vertex_indices"]].mean(0)
        return verts[end["vertex_index"]]

    for name, b in rig.items():
        bones.append(name); parents.append(b["parent"] or "")
        heads.append(at(b["head"])); tails.append(at(b["tail"]))
        rows += [(int(v), len(bones) - 1, w) for v, w in weights.get(name, [])]
    full = json.load(open(data / "rigs/standard/rig.default.json"))
    under_jaw = lambda n: n == "jaw" or (n and under_jaw(full[n]["parent"]))
    jaw = [(int(v), len(bones), w) for n in extra if n in full and under_jaw(n) for v, w in extra[n]]  # chin, lower lip, tongue

    from PIL import Image
    masks = {f"mask_{n.replace('-', '_')}": np.asarray(Image.open(data / f"textures/mpfb_{n}.jpg").convert("L").resize((1024, 1024)))
             for n in ("lips", "fingernails", "toenails", "eyelids")}

    keep = {g: i for i, g in enumerate(
        ["body", "helper-l-eye", "helper-r-eye", "helper-upper-teeth", "helper-lower-teeth", "helper-tongue"])}
    mask = np.isin(groups, list(keep))
    used = np.unique(faces[mask])
    remap = np.full(len(verts), -1); remap[used] = np.arange(len(used))
    wt = np.array([(remap[v], b, w) for v, b, w in rows + jaw if remap[v] >= 0], np.float32)
    floor = verts[used][:, 1].min()
    shift = np.array([0, floor, 0])
    np.savez_compressed(
        OUT / "human.npz", verts=((verts[used] - shift) / 10).astype(np.float32), faces=remap[faces[mask]].astype(np.int32),
        uvs=np.array(uvs, np.float32), face_uvs=face_uvs[mask].astype(np.int32),
        group=np.array([keep[g] for g in groups[mask]], np.int8), group_names=list(keep), weights=wt,
        bones=bones, parents=parents, heads=(np.array(heads) - shift) / 10, tails=(np.array(tails) - shift) / 10,
        **masks, joint_names=list(joint), joints=(np.array(list(joint.values())) - shift) / 10)


SKIP = re.compile(r"cerebellar|cerebral art|cerebri|ophthalm|hepat|Pubic|scrot|penis|testi|prostat|semin|epididym", re.I)


def anatomy(root):
    models = root / "public/models"
    atlas = json.load(open(models / "atlas.json"))
    chunks = [np.fromfile(models / Path(c["url"]).name, np.uint8) for c in atlas["chunks"]]
    want = {"skeletal", "muscular", "arterial", "cardiac", "nervous", "digestive", "respiratory", "sensory"}
    names, systems, ids, v_all, f_all, v_end, f_end = [], [], [], [], [], [0], [0]
    for p in atlas["parts"]:
        skin = p["name"] == "Skin"
        if not skin and (p["system"] not in want or SKIP.search(p["name"])):
            continue
        raw = chunks[p["chunk"]]
        v = raw[p["positions"]:p["positions"] + p["vertexCount"] * 12].view(np.float32).reshape(-1, 3)
        f = raw[p["indices"]:p["indices"] + p["indexCount"] * 4].view(np.uint32).reshape(-1, 3)
        names.append(p["name"]); systems.append("skin" if skin else p["system"]); ids.append(p["id"])
        v_all.append(v); f_all.append(f)
        v_end.append(v_end[-1] + len(v)); f_end.append(f_end[-1] + len(f))
    np.savez_compressed("/tmp/anatomy_full.npz", names=names, systems=systems, ids=ids, verts=np.concatenate(v_all),
                        faces=np.concatenate(f_all), v_end=v_end, f_end=f_end)
    print(len(names), "pieces", f_end[-1], "triangles")


if __name__ == "__main__":
    human(Path(sys.argv[1]))
    anatomy(Path(sys.argv[2]))
