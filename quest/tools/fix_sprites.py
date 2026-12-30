#!/usr/bin/env python3
"""Rebuilds the sprite paths in a WorldBox web build.

The game loads a sheet by path ("actors/species/animals/fox/main") and expects every frame cut from it. In builds
made from an extracted project, each frame got a path of its own and the sheet kept only one uncut sprite, so creatures
turn into placeholder faces. Every sprite still records its texture, which is enough to put it back.

Usage: fix_sprites.py build_output.data.br fixed.data.br      (needs: pip install UnityPy brotli)
"""
import collections
import re
import struct
import sys

import brotli
import UnityPy

MAGIC = b"UnityWebData1.0\0"


def unpack(data):
    assert data.startswith(MAGIC), "not a Unity web data file"
    end, pos, files = struct.unpack_from("<i", data, len(MAGIC))[0], len(MAGIC) + 4, []
    while pos < end:
        offset, size, length = struct.unpack_from("<iii", data, pos)
        files.append((data[pos + 12:pos + 12 + length], data[offset:offset + size]))
        pos += 12 + length
    return files


def pack(files):
    offset = len(MAGIC) + 4 + sum(12 + len(name) for name, _ in files)
    head = MAGIC + struct.pack("<i", offset)
    for name, body in files:
        head += struct.pack("<iii", offset, len(body), len(name)) + name
        offset += len(body)
    return head + b"".join(body for _, body in files)


def natural(name):
    return [int(p) if p.isdigit() else p for p in re.split(r"(\d+)", name)]


def fix(bundle):
    env = UnityPy.load(bundle)
    files = {f.name.lower(): f for f in env.assets}

    def key(owner, ptr):
        fid, pid = ptr["m_FileID"], ptr["m_PathID"]
        f = owner if fid == 0 else files.get(owner.externals[fid - 1].path.split("/")[-1].lower())
        return (f.name, pid) if f else None

    sprites, sizes, manager = {}, {}, None
    for o in env.objects:
        kind = o.type.name
        if kind == "Sprite":
            t = o.read_typetree()
            r = t["m_Rect"]
            sprites[(o.assets_file.name, o.path_id)] = (
                t["m_Name"], key(o.assets_file, t["m_RD"]["texture"]), (r["x"], r["y"], r["width"], r["height"]))
        elif kind == "Texture2D":
            t = o.read_typetree()
            sizes[(o.assets_file.name, o.path_id)] = (t["m_Width"], t["m_Height"])
        elif kind == "ResourceManager":
            manager = o

    tree = manager.read_typetree()
    entries = [(path, ptr, key(manager.assets_file, ptr)) for path, ptr in tree["m_Container"]]
    sheet_path = {k: path for path, _, k in entries if k in sizes}
    cut = collections.defaultdict(list)
    for k, (name, texture, rect) in sprites.items():
        path = sheet_path.get(texture)
        if path and not (name.lower() == path.split("/")[-1] and rect == (0, 0, *sizes[texture])):
            cut[texture].append(k)

    out, moved, dropped = [], 0, 0
    for path, ptr, k in entries:
        order = (0, [])
        if k in sprites:
            name, texture, _ = sprites[k]
            if cut.get(texture):
                if k not in cut[texture]:
                    dropped += 1  # The uncut sheet, which the original game never had.
                    continue
                moved += path != sheet_path[texture]
                path = sheet_path[texture]
            order = (1, natural(name))
        out.append((path, order, ptr))
    out.sort(key=lambda e: (e[0].encode(), e[1][0], [(isinstance(p, str), p) for p in e[1][1]]))
    tree["m_Container"] = [(path, ptr) for path, _, ptr in out]
    manager.save_typetree(tree)
    print(f"{len(cut)} sheets, {moved} frames refiled, {dropped} uncut sheets dropped, {len(out)} paths")
    return env.file.save(packer="original")


def main(source, target):
    files = unpack(brotli.decompress(open(source, "rb").read()))
    files = [(name, fix(body) if name.rstrip(b"\0") == b"data.unity3d" else body) for name, body in files]
    open(target, "wb").write(brotli.compress(pack(files), quality=6, lgwin=22))


if __name__ == "__main__":
    main(*sys.argv[1:3])
