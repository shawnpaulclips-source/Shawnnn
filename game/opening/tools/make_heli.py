"""Builds the helicopter and its wreck. Run: python make_heli.py ../models   (needs: pip install bpy numpy)
Metres, Godot axes: nose along -Z, origin on the cabin floor, wheels touch the ground at y = -0.9."""
import sys
from collections import defaultdict
from pathlib import Path

import bpy
import numpy as np

OUT = Path(sys.argv[1])
# z, half width, bottom, top
STATIONS = [(-4.7, .22, -.3, .12), (-4.45, .6, -.45, .42), (-4.0, .95, -.53, .72), (-3.5, 1.14, -.55, 1.25), (-3.0, 1.24, -.55, 1.78),
            (-2.5, 1.28, -.55, 2.06), (-1.7, 1.3, -.55, 2.1), (1.9, 1.3, -.55, 2.1), (2.8, 1.08, -.34, 2.06), (3.8, .66, .36, 1.94),
            (5.2, .42, .86, 1.74), (8.7, .22, 1.16, 1.62), (9.1, .1, 1.3, 1.5)]
OLIVE, DARK, STEEL = (.185, .2, .135), (.045, .047, .042), (.28, .28, .27)


def noise(p, freq, seed):
    r = np.random.default_rng(seed)
    return sum(np.sin(p @ r.normal(size=3) * freq + r.uniform(0, 6.28)) for _ in range(6)) / 6


def ring(w, lo, hi):
    """Rounded box outline with level rows up the sides, so doors cut cleanly."""
    r = min(w, (hi - lo) / 2) * .34
    pts = [(x, lo) for x in np.linspace(0, w - r, 5)]
    pts += [(w - r + r * np.sin(a), lo + r - r * np.cos(a)) for a in (.5, 1.05)]
    pts += [(w, y) for y in np.linspace(lo + r, hi - r, 13)]
    pts += [(w - r + r * np.cos(a), hi - r + r * np.sin(a)) for a in (.5, 1.05)]
    pts += [(x, hi) for x in np.linspace(w - r, 0, 5)]
    return pts + [(-x, y) for x, y in pts[-2:0:-1]]


class Part:
    def __init__(self):
        self.v, self.f, self.c, self.m = [], [], [], []

    def put(self, v, f, colour, mat):
        n = len(self.v)
        self.v += [tuple(p) for p in v]
        self.f += [[i + n for i in q] for q in f]
        self.c += [tuple(colour)] * len(v) if np.ndim(colour) == 1 else [tuple(c) for c in colour]
        self.m += [mat] * len(f)

    def box(self, size, at, colour, mat, turn=(0, 0, 0), taper=1.0):
        s = np.array(size) / 2
        v = np.array([[x, y, z] for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float)
        v[:, [0, 2]] *= np.where(v[:, 1:2] > 0, taper, 1)
        v = v * s @ rot(turn).T + at
        self.put(v, [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]], colour, mat)

    def tube(self, a, b, r0, r1, colour, mat, seg=12):
        a, b = np.array(a, float), np.array(b, float)
        d = (b - a) / np.linalg.norm(b - a)
        u = np.cross(d, [0, 1, 0] if abs(d[1]) < .9 else [1, 0, 0])
        u /= np.linalg.norm(u)
        w = np.cross(d, u)
        t = np.linspace(0, 2 * np.pi, seg, endpoint=False)
        c = np.array([np.cos(x) * u + np.sin(x) * w for x in t])
        v = np.r_[a + c * r0, b + c * r1]
        f = [[j, (j + 1) % seg, seg + (j + 1) % seg, seg + j] for j in range(seg)]
        f += [list(range(seg))[::-1], list(range(seg, 2 * seg))]
        self.put(v, f, colour, mat)


def rot(t):
    x, y, z = t
    X = np.array([[1, 0, 0], [0, np.cos(x), -np.sin(x)], [0, np.sin(x), np.cos(x)]])
    Y = np.array([[np.cos(y), 0, np.sin(y)], [0, 1, 0], [-np.sin(y), 0, np.cos(y)]])
    Z = np.array([[np.cos(z), -np.sin(z), 0], [np.sin(z), np.cos(z), 0], [0, 0, 1]])
    return Y @ X @ Z


def loft(stations, step, hole, p, thick=.045):
    zs = [s[0] for s in stations]
    cuts = sorted(set(np.round(np.r_[np.arange(zs[0], zs[-1], step), zs], 3)))
    rows = []
    for z in cuts:
        w, lo, hi = (np.interp(z, zs, [s[k] for s in stations]) for k in (1, 2, 3))
        rows.append([(x, y, z) for x, y in ring(w, lo, hi)])
    n = len(rows[0])
    outer = np.array(rows)
    mid = outer.mean(1, keepdims=True)
    inner = mid + (outer - mid) * (1 - thick / np.maximum(np.abs(outer - mid)[..., :2].max((1, 2)), .1))[:, None, None]
    v = np.r_[outer.reshape(-1, 3), inner.reshape(-1, 3)]
    N = len(outer) * n
    keep = []
    for i in range(len(rows) - 1):
        for j in range(n):
            q = [i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j]
            if not hole(v[q].mean(0)):
                keep.append(q)
    edges = defaultdict(int)
    for q in keep:
        for a, b in zip(q, q[1:] + q[:1]):
            edges[a, b] += 1
    rim = [[b, a, a + N, b + N] for a, b in edges if (b, a) not in edges]
    faces = [q[::-1] for q in keep] + [[i + N for i in q] for q in keep] + [q[::-1] for q in rim]
    seam = (np.abs((v[:, 2] * .9) % 1 - .5) > .46) | (np.abs(v[:, 1] - .3) < .03)
    col = np.array(OLIVE) * (1 + .16 * noise(v, 2.4, 1) + .1 * noise(v, 11, 2))[:, None] * np.where(seam, .8, 1)[:, None]
    col[N:] = np.array([.13, .135, .11]) * (1 + .2 * noise(v[N:], 9, 3))[:, None]
    used = sorted({i for q in faces for i in q})
    at = {o: k for k, o in enumerate(used)}
    p.put(v[used], [[at[i] for i in q] for q in faces], col[used], "Paint")


def hull_hole(c):
    x, y, z = np.abs(c[0]), c[1], c[2]
    if z > 4.5 or z < -4.1:
        return False
    door = x > 1.15 and -1.35 < z < 1.3 and .0 < y < 1.82
    wind = -3.95 < z < -2.62 and y > .68 and x > .06 and not (x > .94 and z > -3.3 and y > 1.5) and y > 1.0 + (z + 3.6) * .2
    side = x > 1.05 and -3.25 < z < -1.75 and .72 < y < 1.55
    chin = -4.1 < z < -3.6 and y < -.1 and .2 < x < .8
    return door or wind or side or chin


def seat(p, x, z, back=1):
    p.box((.5, .09, .48), (x, .42, z), (.1, .105, .08), "Seat")
    p.box((.5, .75, .09), (x, .82, z + .25 * back), (.1, .105, .08), "Seat", (-.1 * back, 0, 0))
    p.box((.3, .2, .08), (x, 1.28, z + .29 * back), (.09, .095, .07), "Seat")
    for s in (-.2, .2):
        p.box((.03, .42, .4), (x + s, .2, z), STEEL, "Metal")
        p.box((.045, .7, .012), (x + s * .6, .84, z + .19 * back), (.16, .15, .1), "Seat", (-.1 * back, 0, 0))


def blade(p, turn, length, droop=.0, root=.5, crook=None):
    pts, faces = [], []
    n = 14
    for i in range(n):
        t = i / (n - 1)
        r = root + (length - root) * t
        y = -droop * t * t + (crook(t) if crook else 0)
        for x, h in ((-.1, 0), (.05, .035), (.32, 0), (.05, -.03)):
            pts.append((x, y + h, -r))
    for i in range(n - 1):
        for j in range(4):
            a, b = i * 4 + j, i * 4 + (j + 1) % 4
            faces.append([a, b, b + 4, a + 4])
    faces += [[0, 1, 2, 3][::-1], [(n - 1) * 4 + j for j in range(4)]]
    c = np.tile(np.array(DARK), (len(pts), 1))
    if length > 6:
        c[-8:] = (.55, .4, .05)
    p.put(np.array(pts) @ rot((0, turn, 0)).T, faces, c, "Dark")


def body():
    p = Part()
    loft(STATIONS, .22, hull_hole, p)
    # floor, rear wall, cockpit
    p.box((2.44, .06, 5.1), (0, -.03, -.75), (.12, .12, .105), "Metal")
    for x in np.linspace(-1.0, 1.0, 6):
        p.box((.03, .012, 3.2), (x, .004, .2), (.22, .22, .2), "Metal")
    p.box((2.5, 2.05, .07), (0, 1.02, 1.95), (.14, .145, .115), "Paint")
    for x in np.linspace(-1, 1, 5):
        p.box((.32, .5, .05), (x, 1.35, 1.9), (.1, .11, .08), "Seat")
    for x in (-.9, -.3, .3, .9):
        seat(p, x, 1.5)
    for x in (-.52, .52):
        seat(p, x, -2.45)
    for x in (-1.16, 1.16):
        p.box((.09, 2.0, .12), (x, 1.0, -1.62), (.14, .145, .11), "Paint")
    p.box((2.4, .16, .12), (0, 1.94, -1.62), (.14, .145, .11), "Paint")
    for x in (-.45, .45):
        p.tube((x, 1.9, -1.5), (x, 1.9, 1.8), .018, .018, STEEL, "Metal", 8)
    for s in (-1, 1):  # windscreen and side window frames
        p.tube((s * 1.0, .78, -3.82), (s * 1.02, 1.3, -3.42), .06, .06, OLIVE, "Paint", 8)
        p.tube((s * 1.02, 1.3, -3.42), (s * .98, 2.0, -2.62), .06, .07, OLIVE, "Paint", 8)
        p.tube((s * 1.22, 1.58, -3.25), (s * 1.27, 1.62, -1.72), .05, .05, OLIVE, "Paint", 8)
        p.tube((s * 1.17, .74, -3.3), (s * 1.27, .74, -1.72), .05, .05, OLIVE, "Paint", 8)
    p.tube((-1.0, 2.02, -2.62), (1.0, 2.02, -2.62), .07, .07, OLIVE, "Paint", 8)
    p.tube((-1.0, .8, -3.86), (1.0, .8, -3.86), .07, .07, OLIVE, "Paint", 8)
    p.tube((0, .78, -3.95), (0, 2.02, -2.64), .045, .045, OLIVE, "Paint", 8)
    p.box((.34, .5, 1.5), (0, .25, -2.75), DARK, "Dark")
    p.box((2.0, .62, .26), (0, .72, -3.72), DARK, "Dark", (-.25, 0, 0))
    p.box((2.1, .05, .5), (0, 1.05, -3.7), DARK, "Dark", (-.08, 0, 0))
    for x in (-.72, -.42, .42, .72):
        p.box((.24, .24, .01), (x, .78, -3.565), (.16, .5, .28), "Screen", (-.25, 0, 0))
    for x in np.linspace(-.24, .24, 5):
        for y in (.62, .74, .86):
            p.tube((x, y, -3.6), (x, y, -3.545), .034, .034, (.5, .5, .42), "Screen", 10)
    for i in range(7):
        for j in range(3):
            p.box((.035, .02, .03), (-.1 + j * .1, .51, -2.2 - i * .13), [(.7, .1, .05), (.6, .6, .5), (.1, .5, .2)][(i + j) % 3], "Screen")
    p.box((.5, .05, .7), (0, 1.9, -2.55), DARK, "Dark")
    # engines, exhausts, rotor mast
    for s in (-1, 1):
        p.tube((s * .62, 2.3, -.9), (s * .62, 2.34, 1.7), .3, .33, OLIVE, "Paint", 16)
        p.tube((s * .62, 2.3, -1.0), (s * .62, 2.3, -.89), .24, .3, DARK, "Dark", 16)
        p.tube((s * .62, 2.34, 1.7), (s * .85, 2.4, 2.2), .24, .2, (.07, .055, .045), "Dark", 14)
        # wheels
        p.tube((s * 1.15, -.3, -1.7), (s * 1.42, -.62, -1.7), .06, .05, STEEL, "Metal", 8)
        p.tube((s * 1.36, -.61, -1.7), (s * 1.58, -.61, -1.7), .29, .29, (.03, .03, .03), "Dark", 18)
        p.box((1.5, .05, .5), (s * .85, 1.38, 8.35), OLIVE, "Paint")
        p.box((.05, .1, 2.9), (s * 1.33, 1.92, .7), DARK, "Dark")
        p.box((.05, 1.75, 1.35), (s * 1.37, .93, 2.0), OLIVE, "Paint", (0, s * .1, 0))
    p.box((1.0, .42, 2.3), (0, 2.25, .3), OLIVE, "Paint", taper=.7)
    p.tube((0, 2.3, 0), (0, 2.78, 0), .14, .1, STEEL, "Metal", 14)
    p.tube((0, 1.2, 7.3), (0, -.6, 7.6), .05, .04, STEEL, "Metal", 8)
    p.tube((-.08, -.68, 7.6), (.08, -.68, 7.6), .21, .21, (.03, .03, .03), "Dark", 16)
    p.box((.14, 1.75, .8), (0, 2.25, 8.95), OLIVE, "Paint", (.42, 0, 0), .8)
    return p


def rotor():
    p = Part()
    p.tube((0, -.05, 0), (0, .12, 0), .26, .22, STEEL, "Metal", 14)
    for k in range(4):
        p.box((.14, .09, .7), np.array((0, 0, -.35)) @ rot((0, k * np.pi / 2, 0)).T, STEEL, "Metal", (0, k * np.pi / 2, 0))
        blade(p, k * np.pi / 2, 7.4, .16)
    return p


def tail_rotor():
    p = Part()
    p.tube((0, 0, 0), (.16, 0, 0), .09, .07, STEEL, "Metal", 10)
    for k in range(4):
        a = k * np.pi / 2
        p.box((.03, 1.2, .17), (.12, np.cos(a) * .7, np.sin(a) * .7), DARK, "Dark", (a, 0, 0))
    return p


def stick():
    p = Part()
    p.tube((0, 0, .1), (0, .28, .02), .018, .016, DARK, "Dark", 10)
    p.tube((0, .28, .02), (0, .56, .06), .016, .016, DARK, "Dark", 10)
    p.box((.045, .15, .055), (0, .62, .07), DARK, "Dark", (.25, 0, 0))
    p.box((.06, .04, .05), (0, .7, .08), (.35, .04, .03), "Dark", (.25, 0, 0))
    return p


def wreck():
    hull, tail = body(), Part()
    v, c = np.array(hull.v), np.array(hull.c)
    n1, n2 = noise(v, 1.1, 30), noise(v, 3.4, 31)
    nose = np.clip((-2.3 - v[:, 2]) / 2.4, 0, 1)
    v[:, 2] += nose * (1.0 + .5 * n1)
    v[:, 1] += nose * (-.22 + .22 * n2)
    v[:, 0] += nose * .22 * n1
    roof = np.clip((v[:, 1] - 1.2) / .9, 0, 1) * np.clip(1 - np.abs(v[:, 2] + .6) / 2.6, 0, 1)
    v[:, 1] -= roof * np.clip(.6 + v[:, 0] * .5, 0, 1) * .55
    v[:, 0] += roof * .22
    v += np.c_[noise(v, 2.2, 32), noise(v, 2.2, 33), noise(v, 2.2, 34)] * .065
    soot = np.clip(.45 + .7 * noise(v, 1.3, 35) + .4 * (v[:, 1] > 1.3) + nose * .6, 0, 1)
    c = c * (1 - .85 * soot[:, None]) + np.array([.012, .011, .01]) * .85 * soot[:, None]
    rust = np.clip(noise(v, 5, 36) - .25, 0, 1)
    c = c * (1 - rust[:, None]) + np.array([.16, .07, .03]) * rust[:, None]
    cut = 3.9 + .28 * np.sin(np.arctan2(v[:, 0], v[:, 1] - 1.2) * 5)
    a = Part()
    for f, m in zip(hull.f, hull.m):
        side = tail if (v[f, 2] > cut[f]).any() else a
        k = len(side.v)
        pv = v[f] - ([0, 1.3, 6.3] if side is tail else [0, 0, 0])
        side.v += [tuple(q) for q in pv]; side.c += [tuple(q) for q in c[f]]
        side.f.append(list(range(k, k + len(f)))); side.m.append(m)
    hub = Part()
    hub.tube((0, -.05, 0), (0, .12, 0), .26, .22, STEEL, "Metal", 14)
    for k, (ln, crook) in enumerate(((5.2, lambda t: -1.5 * max(0, t - .45) ** 1.3), (1.5, None), (3.0, lambda t: .9 * t ** 3), (.95, None))):
        hub.box((.14, .09, .7), np.array((0, 0, -.35)) @ rot((0, k * np.pi / 2, 0)).T, STEEL, "Metal", (0, k * np.pi / 2, 0))
        blade(hub, k * np.pi / 2, ln, .1, crook=crook)
    loose = Part()
    blade(loose, 0, 4.6, .0, crook=lambda t: .5 * np.sin(t * 2.4))
    return {"Hull": a, "Tail": tail, "Hub": hub, "LooseBlade": loose, "Stick": stick()}


def material(name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    if not m.node_tree.nodes.get("vc"):
        a = m.node_tree.nodes.new("ShaderNodeVertexColor")
        a.name, a.layer_name = "vc", "Color"
        m.node_tree.links.new(a.outputs[0], m.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    return m


def export(parts, path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    total = 0
    for name, p in parts.items():
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([(x, -z, y) for x, y, z in p.v], [], p.f)
        ca = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        ca.data.foreach_set("color", np.c_[np.clip(np.array(p.c, float), 0, 1), np.ones(len(p.v))].ravel())
        mats = sorted(set(p.m))
        for m in mats:
            mesh.materials.append(material(m))
        mesh.polygons.foreach_set("material_index", [mats.index(m) for m in p.m])
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        if name in ("Hull", "Tail", "Body"):
            w = obj.modifiers.new("w", "WELD")
            w.merge_threshold = .0005
            bpy.ops.object.modifier_apply(modifier="w")
        bpy.ops.object.shade_smooth_by_angle(angle=.7)
        obj.select_set(False)
        total += sum(len(f) - 2 for f in p.f)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    print(path.name, total, "triangles")


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    export({"Body": body(), "Rotor": rotor(), "TailRotor": tail_rotor(), "Stick": stick()}, OUT / "helicopter.glb")
    export(wreck(), OUT / "helicopter_wreck.glb")
