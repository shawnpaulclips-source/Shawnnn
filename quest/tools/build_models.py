#!/usr/bin/env python3
"""Packs the game's own creature and building sprites into models.bin, which the headset sculpts into voxel models.

Usage: build_models.py build_output.data.br models.bin      (run fix_sprites.py on the data first)

Layout, little endian: "GHM1", model count, then per model: key, class, walk frames, swim frames, and per frame
width, height, anchor x and y in pixels, and the pixels bottom row first. A pixel is 0 when empty, 1-5 for the
kingdom's colour, 6-9 for skin or fur, and otherwise 0x8000 | RGB555.
"""
import collections
import gzip
import re
import struct
import sys

import brotli
import UnityPy

from fix_sprites import natural, unpack

CREATURE, PLANT, BUILDING, BOAT = range(4)
KINGDOM = {(255, 0, 255): 1, (222, 0, 222): 2, (167, 0, 167): 3, (127, 0, 127): 4, (127, 0, 126): 4}
# The darkest trim varies by a point or two between sheets.
TRIM = range(84, 96)
SKIN = {(184, 255, 150): 6, (0, 255, 0): 7, (0, 175, 0): 8, (74, 131, 31): 9}


def kind_of(path):
    if path.startswith("actors/boats/"):
        return BOAT
    if path.startswith("actors/"):
        return CREATURE
    return PLANT if path.startswith(("buildings/trees/", "buildings/vegetation/")) else BUILDING


def grid(image, rect, skin):
    """{(x, y): value} with y up, for one sprite."""
    x0, y0, w, h = rect
    out = {}
    for y in range(h):
        for x in range(w):
            r, g, b, a = image[x0 + x, y0 + y]
            if a < 110:
                continue
            key = (r, g, b)
            out[x, y] = KINGDOM.get(key) or (5 if g < 4 and abs(r - b) < 4 and r in TRIM else 0) or (skin and SKIN.get(key)) or 0x8000 | r >> 3 << 10 | g >> 3 << 5 | b >> 3
    return out


def main(source, target):
    data = dict((n.rstrip(b"\0"), b) for n, b in unpack(brotli.decompress(open(source, "rb").read())))[b"data.unity3d"]
    env = UnityPy.load(data)
    files = {f.name.lower(): f for f in env.assets}

    def key(owner, ptr):
        f = owner if ptr["m_FileID"] == 0 else files.get(
            owner.externals[ptr["m_FileID"] - 1].path.split("/")[-1].lower())
        return (f.name, ptr["m_PathID"]) if f else None

    objects = {(o.assets_file.name, o.path_id): o for o in env.objects if o.type.name in ("Texture2D", "Sprite")}
    manager = next(o for o in env.objects if o.type.name == "ResourceManager")
    textures, sheets = {}, collections.defaultdict(dict)
    for path, ptr in manager.read_typetree()["m_Container"]:
        if not path.startswith(("actors/species/", "actors/boats/", "buildings/")):
            continue
        k = key(manager.assets_file, ptr)
        if k not in objects:
            continue
        if objects[k].type.name == "Texture2D":
            textures[path] = k
        else:
            t = objects[k].read_typetree()
            r = t["m_Rect"]
            sheets[path][t["m_Name"]] = (tuple(int(r[c]) for c in ("x", "y", "width", "height")),
                                         (t["m_Pivot"]["x"], t["m_Pivot"]["y"]))

    pixels = {}

    def image(path):
        if path not in pixels:
            im = objects[textures[path]].read().image.convert("RGBA")
            loaded, height = im.load(), im.height
            pixels[path] = {(x, y): loaded[x, height - 1 - y] for x in range(im.width) for y in range(height)}
        return pixels[path]

    def head_for(path):
        folder, name = path.rsplit("/", 1)
        for option in ([f"{folder}/head_{name.split('_')[0]}"] +
                       ([f"{folder}/heads_female"] if name.startswith("female") else []) + [f"{folder}/heads_male"]):
            if option in sheets and option in textures:
                names = sorted(sheets[option], key=natural)
                return option, sheets[option]["head_0" if "head_0" in sheets[option] else names[0]]
        return None

    def frame(path, name):
        sprites = sheets[path]
        rect, pivot = sprites[name]
        skin = path.startswith("actors/")
        out = grid(image(path), rect, skin)
        anchor = sprites.get(name + "_head")
        head = anchor and head_for(path)
        if head:
            hx = anchor[0][0] - rect[0] + anchor[0][2] * anchor[1][0]
            hy = anchor[0][1] - rect[1] + anchor[0][3] * anchor[1][1]
            (rx, ry, rw, rh), (px, py) = head[1]
            for (x, y), v in grid(image(head[0]), (rx, ry, rw, rh), True).items():
                out[round(hx - rw * px) + x, round(hy - rh * py) + y] = v
        if not out:
            return None
        xs, ys = [x for x, _ in out], [y for _, y in out]
        x0, y0 = min(xs), min(ys)
        w, h = max(xs) - x0 + 1, max(ys) - y0 + 1
        if w > 255 or h > 255:
            return None
        body = b"".join(struct.pack("<H", out.get((x + x0, y + y0), 0)) for y in range(h) for x in range(w))
        return struct.pack("<BBff", w, h, rect[2] * pivot[0] - x0, rect[3] * pivot[1] - y0) + body

    models = []
    for path in sorted(textures):
        names, kind = sheets.get(path) or {}, kind_of(path)
        last = path.rsplit("/", 1)[1]
        if kind == CREATURE and re.search(r"head", last) or not names:
            continue
        real = sorted((n for n in names if not n.endswith(("_head", "_item"))), key=natural)
        walk = [n for n in real if re.fullmatch(r"walk_\d+", n)][:4]
        swim = [n for n in real if re.fullmatch(r"swim_\d+", n)][:4]
        walk = [f for f in (frame(path, n) for n in walk or real[:1]) if f]
        swim = [f for f in (frame(path, n) for n in swim) if f]
        if not walk:
            continue
        name = path.encode()
        models.append(struct.pack("<H", len(name)) + name + bytes((kind, len(walk), len(swim))) + b"".join(walk + swim))
    blob = b"GHM1" + struct.pack("<i", len(models)) + b"".join(models)
    open(target, "wb").write(gzip.compress(blob, 9, mtime=0))
    print(f"{len(models)} models, {len(blob) >> 10} KB raw")


if __name__ == "__main__":
    main(*sys.argv[1:3])
