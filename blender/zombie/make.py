"""Build the tearable zombie: body, clothes, flesh, skeleton, organs, stumps, wounds, rig and textures -> game/models/zombie/."""
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent)]
import kit  # noqa: E402  (loads bpy)
import bpy
import numpy as np
from mathutils import Vector
from mathutils.interpolate import poly_3d_calc

import fit
import paint
from surf import Noise, Surf, merge

GAME = HERE.parents[1] / "game/models/zombie"
SKIN_TRIS, FLESH_TRIS = 12000, 3400
SIDES = (("Left", 1), ("Right", -1))
WAIST, HEM = 1.0, {1: 0.54, -1: 0.27}
noise = Noise(3)
rng = np.random.default_rng(5)
unit = lambda v: v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


# ---------------------------------------------------------------- body
def to_blender(v):
    v = np.asarray(v, float)
    return np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1)


def to_object(name, s, normals=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata(to_blender(s.v).tolist(), [], s.f.tolist())
    layer = me.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", s.uv.reshape(-1))
    me.shade_smooth()
    if normals is not None:
        me.normals_split_custom_set_from_vertices(to_blender(unit(normals)).tolist())
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o


def from_object(o):
    me = o.data
    me.calc_loop_triangles()
    v = np.array([p.co[:] for p in me.vertices])
    f = np.array([t.vertices[:] for t in me.loop_triangles])
    loops = np.array([t.loops[:] for t in me.loop_triangles])
    uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers[0].data.foreach_get("uv", uv)
    return Surf(np.stack([v[:, 0], v[:, 2], -v[:, 1]], 1), f, uv.reshape(-1, 2)[loops])


def decimate(s, tris, weight=None):
    o = to_object("tmp", s)
    kit.activate(o)
    m = o.modifiers.new("d", "DECIMATE"); m.ratio = tris / len(s.f)
    if weight is not None:  # 1 keeps detail, 0 gives it up first
        g = o.vertex_groups.new(name="k")
        for i, w in enumerate(1 - weight):
            g.add([i], float(w), "REPLACE")
        m.vertex_group, m.vertex_group_factor = "k", 4.0
    bpy.ops.object.modifier_apply(modifier=m.name)
    out = from_object(o)
    bpy.data.objects.remove(o)
    return out


def body_surface(B):
    q, uq = B["faces"][B["group"] == 0], B["uvs"][B["face_uvs"][B["group"] == 0]]
    f = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]); uv = np.concatenate([uq[:, [0, 1, 2]], uq[:, [0, 2, 3]]])
    return Surf(B["verts"], f, uv).sub(np.ones(len(f), bool))


def add_face_bones(B):
    """The source rig has no jaw or eye bones in its game version, so add them."""
    n = len(B["bones"])
    w = np.zeros((len(B["verts"]), n + 3))
    for v, b, x in B["weights"]:
        w[int(v), int(b)] += x
    jaw = np.clip(w[:, n].copy(), 0, 1); w[:, n] = 0
    w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
    w *= 1 - jaw[:, None]; w[:, n] = jaw
    eyes = {}
    for side, g, k in (("Left", 1, n + 1), ("Right", 2, n + 2)):
        idx = np.unique(B["faces"][B["group"] == g])
        p = B["verts"][idx].astype(float)
        eyes[side] = ((p.min(0) + p.max(0)) / 2, (p.max(0) - p.min(0)).mean() / 2)
        w[idx] = 0; w[idx, k] = 1
    lower = B["verts"][np.unique(B["faces"][B["group"] == 4])]
    jm = np.array([0, lower[:, 1].max() + 0.028, lower[:, 2].max() - 0.078])  # the hinge, just in front of the ears
    B["bones"] += ["Jaw", "LeftEye", "RightEye"]; B["parents"] += ["Head"] * 3
    B["head"]["Jaw"], B["tail"]["Jaw"] = jm, np.array([0, lower[:, 1].min() - 0.02, lower[:, 2].max()])
    for side in eyes:
        c = eyes[side][0]
        B["head"][side + "Eye"], B["tail"][side + "Eye"] = c, c + [0, 0, 0.03]
    return w, eyes


def transfer(points, v, f, w):
    """Bone weights for points, read off the nearest spot on the original body."""
    tree, out = fit.bvh(v, f), np.zeros((len(points), w.shape[1]))
    for i, p in enumerate(points):
        spot, _, k, _ = tree.find_nearest(Vector(p))
        out[i] = np.array(poly_3d_calc([Vector(x) for x in v[f[k]]], spot)) @ w[f[k]]
    return out


# ---------------------------------------------------------------- where things come apart
def plan_cuts(B):
    """name -> (field, near). field > 0 is the piece that comes off."""
    H, T, cuts = B["head"], B["tail"], {}

    def plane(name, c, n, near, rough):
        n = unit(np.asarray(n, float)); c = np.asarray(c, float)
        cuts[name] = (lambda p, c=c, n=n: (p - c) @ n + rough * noise(p, 38, 2), near, c, n)

    ball = lambda c, r: (lambda p: np.linalg.norm(p - c, axis=1) < r)
    c = H["Neck"] * 0.62 + H["Head"] * 0.38
    plane("Head", c, (0, 1, 0.25), ball(c, 0.10), 0.006)
    fingers = [(s + d, H[f"{s}{d}Proximal"], T[f"{s}{d}Distal"]) for s, _ in SIDES for d in fit.DIGITS]

    def nearest_finger(k):
        def near(p):
            d = []
            for _, a, b in fingers:
                t = np.clip((p - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
                d.append(np.linalg.norm(p - a - t[:, None] * (b - a), axis=1))
            d = np.array(d)
            return (d.argmin(0) == k) & (d[k] < (0.034 if k % 5 == 0 else 0.022))
        return near
    for side, sx in SIDES:
        up, lo, ha, th, kn, an = (H[side + n] for n in ("UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot"))
        d = unit(lo - up)
        c = up + d * 0.055
        plane(side + "UpperArm", c, (0.9 * sx, -0.43, 0), ball(c, 0.115), 0.006)
        c = lo + d * -0.005
        plane(side + "LowerArm", c, unit(lo - up) + unit(ha - lo), ball(c, 0.075), 0.005)
        c = ha - unit(ha - lo) * 0.004
        plane(side + "Hand", c, ha - lo, ball(c, 0.055), 0.004)
        for g in fit.DIGITS:
            k = [x[0] for x in fingers].index(side + g)
            a, b = H[f"{side}{g}Proximal"], T[f"{side}{g}Proximal"]
            plane(side + g, a + (b - a) * (0.35 if g == "Thumb" else 0.55), b - a, nearest_finger(k), 0.0015)
        c = th + [0.01 * sx, -0.085, 0]
        plane(side + "UpperLeg", c, (0.38 * sx, -0.92, 0), lambda p, c=c, sx=sx: (np.linalg.norm(p - c, axis=1) < 0.19) & (p[:, 0] * sx > 0.002), 0.006)
        c = kn + unit(th - kn) * 0.10
        plane(side + "LowerLeg", c, kn - th, ball(c, 0.13), 0.006)
        c = an + [0, 0.035, 0]
        plane(side + "Foot", c, an - kn, ball(c, 0.085), 0.004)
    return cuts


def ragged(c, rx, ry, seed, amp=0.16):
    def field(p):
        x, y = (p[:, 0] - c[0]) / rx, (p[:, 1] - c[1]) / ry
        a = np.arctan2(y, x)
        edge = 1 + amp * noise(np.stack([np.cos(a), np.sin(a), np.full_like(a, seed)], 1), 2.6, 2)
        return (edge - np.sqrt(x * x + y * y)) * min(rx, ry)
    return field


def plan_panels(B):
    """Pieces of the surface that rip off to show what is underneath."""
    sternum = B["head"]["UpperChest"][1] + 0.115
    top = B["verts"][:, 1].max()
    front = lambda lo, hi: (lambda p: (p[:, 2] > 0.02) & (p[:, 1] > lo) & (p[:, 1] < hi) & (np.abs(p[:, 0]) < 0.15))
    scalp = lambda p: p[:, 1] - (top - 0.070) + 0.08 * (p[:, 2] - 0.04) + 0.008 * noise(p, 30, 2)
    return {"Chest": ("Torso", ragged((0.012, sternum, 0), 0.098, 0.088, 1.0), front(sternum - 0.14, sternum + 0.14)),
            "Belly": ("Torso", ragged((0.0, 1.105, 0), 0.082, 0.066, 4.0), front(1.01, 1.2)),
            "Scalp": ("Head", scalp, lambda p: p[:, 1] > top - 0.13)}


def plan_slits(B):
    H = B["head"]
    out = {}
    for side, sx in SIDES:
        k = H[side + "LowerLeg"]
        out[side + "LowerLeg"] = (np.array([k[0], k[1] + 0.006, 0]), 0.043, -1, 0.013)
    out["Torso"] = (np.array([0, H["Neck"][1] - 0.012, 0]), 0.046, 1, 0.012)
    return out


def part_table(bones):
    table = []
    for b in bones:
        side = next((s for s, _ in SIDES if b.startswith(s)), "")
        rest = b[len(side):]
        digit = next((d for d in fit.DIGITS if rest.startswith(d)), None)
        if b in ("Head", "Jaw") or rest == "Eye":
            p = "Head"
        elif b == "Neck" or rest == "Shoulder" or not side:
            p = "Torso"
        elif digit:
            p = side + ("Hand" if rest == "ThumbMetacarpal" else digit)
        else:
            p = side + ("Foot" if rest == "Toes" else rest)
        table.append(p)
    return table


# ---------------------------------------------------------------- layers
hem = lambda p: p[:, 1] - np.where(p[:, 0] > 0, HEM[1], HEM[-1]) - 0.027 * noise(p * [1, 0.35, 1], 26, 2)
waist = lambda p: WAIST - p[:, 1] + 0.006 * noise(p, 20)
legs = lambda p: (np.abs(p[:, 0]) < 0.30) & (p[:, 1] < 1.1)


def dress(s):
    """Lift torn trousers off the legs. They reuse the leg area of the skin texture, so they cost no extra material."""
    s.refine(hem, 0.02, 0.014, lambda p: legs(p) & (p[:, 1] < 0.68), 1)
    a = s.cut(hem, lambda p: legs(p) & (p[:, 1] < 0.70))
    s.tag = np.where(a > 0, 1, 0)
    b = s.cut(waist, lambda p: legs(p) & (p[:, 1] > 0.9))
    mid = s.v[s.f].mean(1)
    cloth = (s.tag == 1) | ((mid[:, 1] >= 0.69) & (mid[:, 1] < 0.91) & legs(mid)) | ((b > 0) & (mid[:, 1] > 0.69))
    c = s.sub(cloth)
    bare = s.v.copy()
    under = cloth & ((hem(mid) < 0.022) | (waist(mid) < 0.02))
    skin = s.sub(~cloth | under)
    # Relax the cloth so it hangs over the body instead of copying it, then add folds.
    e, v0 = c.edges(), c.v.copy()
    rim = np.unique(np.concatenate([c.f[:, [0, 1]], c.f[:, [1, 2]], c.f[:, [2, 0]]]), axis=0)
    have = {tuple(x) for x in rim.tolist()}
    border = [x for x in have if (x[1], x[0]) not in have]
    on_rim = np.zeros(len(c.v), bool); on_rim[np.array(border).ravel()] = True
    deg = np.bincount(e.ravel(), minlength=len(c.v))[:, None]
    for _ in range(10):
        avg = np.zeros_like(c.v); np.add.at(avg, e[:, 0], c.v[e[:, 1]]); np.add.at(avg, e[:, 1], c.v[e[:, 0]])
        c.v = np.where(on_rim[:, None], c.v, c.v * 0.4 + avg / deg * 0.6)
    n = c.normals()
    drop = np.clip((0.95 - c.v[:, 1]) / 0.3, 0, 1)
    folds = noise(c.v * [1, 2.6, 1], 11, 2) * 0.006 + np.abs(noise(c.v * [1.5, 3.5, 1.5], 17)) * 0.006
    lift = np.maximum(((v0 - c.v) * n).sum(1), 0)
    c.v = c.v + n * (lift + 0.0065 + drop * 0.006 + folds * (0.35 + drop))[:, None]
    # Fold the raw edge inward so the cloth has thickness.
    i = np.array(sorted({a for a, _ in border})); new = dict(zip(i.tolist(), range(len(c.v), len(c.v) + len(i))))
    c.v = np.concatenate([c.v, v0[i] * 0.75 + c.v[i] * 0.25])
    uv_of = {(int(f[k])): c.uv[t, k] for t, f in enumerate(c.f) for k in range(3)}
    F, U = [], []
    for a, b in border:
        for tri in ((b, a, new[a]), (b, new[a], new[b])):
            F.append(tri); U.append([uv_of[a if x in (a, new[a]) else b] for x in tri])
    c.f, c.uv = np.concatenate([c.f, F]), np.concatenate([c.uv, U])
    c.tag = np.ones(len(c.f), int)
    skin.tag = np.zeros(len(skin.f), int)
    return merge([skin, c])


def separate(s, cuts, panels, bones, shrink=0.0, fine=0.012):
    """Slice along every joint and panel. Returns {part: triangle mask} and the list of panel masks."""
    table = part_table(bones)
    walls, wall_of = set(), {}
    sides = {}
    for name, (field, near, c, n) in cuts.items():
        if not any(name.endswith(d) for d in fit.DIGITS):
            s.refine(field, 0.004, fine * 1.6, near, 1)
        side = s.cut(field, near)
        owner = {}
        for i in np.flatnonzero(side):
            f = s.f[i]
            for k in range(3):
                e = tuple(sorted((int(f[k]), int(f[(k + 1) % 3]))))
                if e in owner and side[owner[e]] != side[i]:
                    sides.setdefault(name, set()).add(tuple(np.round(s.v[e[0]], 7)) + tuple(np.round(s.v[e[1]], 7)))
                owner[e] = i
    for name, (host, field, near) in panels.items():
        g = lambda p, field=field: field(p) - shrink
        s.refine(g, 0.005, fine, near, 2)
        side = s.cut(g, near)
        s.tag = np.where(side > 0, 100 + list(panels).index(name), s.tag)
    wanted = set().union(*sides.values())
    # Later cuts can split an earlier cut edge, so compare by position along each edge.
    table_v = {}
    for name, es in sides.items():
        for e in es:
            table_v.setdefault(name, set()).update((e[:3], e[3:]))
    key = [tuple(x) for x in np.round(s.v, 7)]
    for a, b in s.edges().tolist():
        for name, pts in table_v.items():
            if key[a] in pts and key[b] in pts:
                walls.add((a, b)); wall_of[(a, b)] = name; break
    comp = s.components(walls)
    votes, pair = {}, {}  # the far side of a cut belongs to the piece that comes off there
    for i, f in enumerate(s.f):
        for k in range(3):
            e = tuple(sorted((int(f[k]), int(f[(k + 1) % 3]))))
            if e in wall_of:
                pair.setdefault(e, []).append(i)
    for e, faces in pair.items():
        d = cuts[wall_of[e]][0](s.v[s.f[faces]].mean(1))
        for i, x in zip(faces, np.where(d == d.max(), 1, -1)):
            tally = votes.setdefault(comp[i], {}); tally[wall_of[e]] = tally.get(wall_of[e], 0) + x
    w = s.a["w"][s.f].sum(1)
    area = np.linalg.norm(np.cross(s.v[s.f[:, 1]] - s.v[s.f[:, 0]], s.v[s.f[:, 2]] - s.v[s.f[:, 0]]), axis=1)
    label = np.empty(len(s.f), object)
    for c in np.unique(comp):
        m = comp == c
        score = {}
        for p, x in zip(table, (w[m] * area[m, None]).sum(0)):
            score[p] = score.get(p, 0) + x
        won = votes.get(c, {})
        best = max(won, key=won.get, default=None)
        label[m] = best if best and won[best] > 2 else max(score, key=score.get)
    for i, (name, (host, _, _)) in enumerate(panels.items()):
        label[s.tag == 100 + i] = name
    return label


def slit(s, spec, depth=None):
    """Open a cut that is invisible until the 'Slit' blend shape is raised. With depth, line it with a groove."""
    c, half, facing, gap = spec
    n = s.normals()
    near = lambda p: (np.abs(p[:, 0] - c[0]) < half + 0.03) & (np.abs(p[:, 1] - c[1]) < 0.05) & (facing * (p[:, 2] - c[2]) > -0.01)
    field = lambda p: p[:, 1] - c[1] - 0.05 * np.abs(p[:, 0] - c[0]) * facing + 0.0012 * noise(p, 90)
    s.refine(field, 0.006, 0.009, near, 2)
    side = s.cut(field, near)
    inner = np.abs(s.v[:, 0] - c[0]) < half
    up, down = set(s.f[side > 0].ravel()), set(s.f[side < 0].ravel())
    line = np.array(sorted(i for i in up & down if inner[i]))
    line = line[np.argsort(s.v[line, 0])]
    wide = (1 - ((s.v[line, 0] - c[0]) / half) ** 2).clip(0)
    base = len(s.v)
    s.v = np.concatenate([s.v, s.v[line]])
    s.a = {k: np.concatenate([x, x[line]]) for k, x in s.a.items()}
    swap = np.arange(base); swap[line] = base + np.arange(len(line))
    s.f = np.where((side < 0)[:, None], swap[s.f], s.f)
    out = unit(s.a["n"][line])
    open_ = np.zeros_like(s.v)
    lift = out * (wide * 0.003)[:, None]
    open_[line] = np.array([0, 1, 0]) * (wide * gap)[:, None] + lift
    open_[swap[line]] = -np.array([0, 1, 0]) * (wide * gap)[:, None] + lift
    if depth:
        b2, L = len(s.v), len(line)
        s.v = np.concatenate([s.v, s.v[line] - out * (wide * depth + 0.0005)[:, None]])
        s.a = {k: np.concatenate([x, x[line]]) for k, x in s.a.items()}
        open_ = np.concatenate([open_, np.zeros((L, 3))])
        F, U = [], []
        for i in range(L - 1):
            t0, t1, d0, d1, m0, m1 = line[i], line[i + 1], swap[line[i]], swap[line[i + 1]], b2 + i, b2 + i + 1
            quad = [(t0, t1, m1), (t0, m1, m0), (m0, m1, d1), (m0, d1, d0)]
            x0, x1 = (0.1 + 0.8 * k / (L - 1) for k in (i, i + 1))
            quv = [((x0, .95), (x1, .95), (x1, .05)), ((x0, .95), (x1, .05), (x0, .05)), ((x0, .05), (x1, .05), (x1, .95)), ((x0, .05), (x1, .95), (x0, .95))]
            U += quv if facing < 0 else [q[::-1] for q in quv]
            F += quad if facing < 0 else [q[::-1] for q in quad]
        s.f = np.concatenate([s.f, F]); s.uv = np.concatenate([s.uv, paint.tile_uv("wound", U)])
        s.tag = np.concatenate([s.tag, np.zeros(len(F), int)])
    s.a["open"] = open_
    return s


# ---------------------------------------------------------------- stumps
def crossings(bone, field, c, r):
    """Where a bone passes through a cut: one (centre, radius) per shaft."""
    v, f = bone
    d = field(v)
    e = np.unique(np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), 1), axis=0)
    e = e[d[e].prod(1) < 0]
    t = (d[e[:, 0]] / (d[e[:, 0]] - d[e[:, 1]]))[:, None]
    p = v[e[:, 0]] * (1 - t) + v[e[:, 1]] * t
    return p[np.linalg.norm(p - c, axis=1) < r]


def tube(path, radius, sides, tile, close=True):
    """Radius may vary along the path."""
    path = np.asarray(path, float); radius = np.broadcast_to(radius, len(path))
    V, F, U = [], [], []
    d = unit(np.gradient(path, axis=0)); ref = np.array([0.31, 0.2, 0.93])
    for i, (p, t, r) in enumerate(zip(path, d, radius)):
        x = unit(np.cross(t, ref)); y = np.cross(t, x)
        a = np.arange(sides) / sides * 2 * np.pi
        V.append(p + r * (np.cos(a)[:, None] * x + np.sin(a)[:, None] * y))
    V = np.concatenate(V)
    for i in range(len(path) - 1):
        for k in range(sides):
            a, b = i * sides + k, i * sides + (k + 1) % sides
            u0, u1, v0, v1 = k / sides, (k + 1) / sides, i / (len(path) - 1), (i + 1) / (len(path) - 1)
            F += [(a, b, b + sides), (a, b + sides, a + sides)]
            U += [[(u0, v0), (u1, v0), (u1, v1)], [(u0, v0), (u1, v1), (u0, v1)]]
    if close:
        V = np.concatenate([V, path[-1:] - d[-1:] * radius[-1] * 0.5])
        e = (len(path) - 1) * sides
        for k in range(sides):
            F.append((e + k, e + (k + 1) % sides, len(V) - 1)); U.append([(k / sides, .9), ((k + 1) / sides, .9), (.5, .99)])
    return Surf(V, F, paint.tile_uv(tile, np.array(U)))


def stump(loops, s, cut, shafts, vessels, scale):
    """Raw end closing one side of a cut: torn meat, broken bone, vessels and hanging strips."""
    c, n = cut[2], cut[3]
    out = []
    for loop, sign in loops:
        d = n * sign
        ring = s.v[loop]; w = s.a["w"][loop]
        m, mid = len(loop), ring.mean(0)
        r = np.linalg.norm(ring - mid, axis=1).mean()
        V, W, rad = [ring], [w], [np.full(m, 1.0)]
        for k, (q, push) in enumerate(((0.90, 0.10), (0.62, 0.02), (0.32, 0.10))):
            p = mid + (ring - mid) * q
            bump = push * r + 0.11 * r * noise(p * (1 + k), 1.3 / r, 2)
            V.append(p + d * bump[:, None]); W.append(w); rad.append(np.full(m, q))
        V.append((mid + d * 0.05 * r)[None]); W.append(w.mean(0, keepdims=True)); rad.append(np.zeros(1))
        V, W, rad = np.concatenate(V), np.concatenate(W), np.concatenate(rad)
        a = np.arctan2(*((ring - mid) @ np.stack([unit(np.cross(n, [.3, .9, .1])), np.cross(n, unit(np.cross(n, [.3, .9, .1])))]).T).T)
        ang = np.concatenate([np.tile(a, 4), [0]])
        uv = np.stack([0.5 + 0.49 * rad * np.cos(ang), 0.5 + 0.49 * rad * np.sin(ang)], 1)
        F = []
        for k in range(3):
            for i in range(m):
                j = (i + 1) % m
                x, y, X, Y = k * m + i, k * m + j, (k + 1) * m + i, (k + 1) * m + j
                F += [(x, y, Y), (x, Y, X)]
        F += [(3 * m + i, 3 * m + (i + 1) % m, 4 * m) for i in range(m)]
        F = np.array(F)
        if (np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]).sum(0) @ d) < 0:
            F = F[:, ::-1]
        out.append(Surf(V, F, paint.tile_uv("stump", uv[F]), {"w": W}))
        if loop is not loops[0][0] and len(loop) < 8:
            continue  # a sliver beside the main cut only needs closing
        core = w.mean(0, keepdims=True)

        def add(x):
            x.a["w"] = np.repeat(core, len(x.v), 0); out.append(x)
        for p, br in shafts:
            length = (0.9 if sign < 0 else 0.45) * min(r, 0.045) * scale + br * 0.5
            jag = tube([p - d * 0.01, p + d * length * 0.6, p + d * length], [br, br * 0.95, br * 0.8], 7, "bone")
            tip = slice(14, 21)
            jag.v[tip] += d * (rng.uniform(-0.5, 0.9, 7) * br)[:, None]
            add(jag)
        for p, vr in vessels:
            k = np.linspace(0, 1, 5)[:, None]; side = unit(rng.normal(size=3)) * 0.35
            add(tube(p - d * 0.006 + (d * k + side * k ** 2 + np.array([0, -0.5, 0]) * k ** 2) * (0.9 * min(r, 0.04)), vr, 5, "artery"))
        strips = 7 if r > 0.03 else 4 if r > 0.015 else 2
        for i in rng.choice(m, min(strips, m), False):
            p, out_dir = ring[i], unit(ring[i] - mid)
            tang = np.cross(d, out_dir); L, wd = r * rng.uniform(0.35, 1.0), r * rng.uniform(0.10, 0.2)
            k = np.linspace(0, 1, 4)
            mid_line = p - out_dir * 0.12 * r + d * (0.05 * r) + (d * 0.8 + out_dir * rng.uniform(-.3, .25)) * (L * k)[:, None] + np.array([0, -0.35 * L, 0]) * (k ** 2)[:, None]
            wdt = wd * (1 - 0.85 * k)
            th = out_dir * (0.05 * r + 0.0006)
            sv = np.concatenate([mid_line + tang * wdt[:, None], mid_line - tang * wdt[:, None], mid_line + th * (1 - k)[:, None] - th * .2])
            sf = []
            for q in range(3):
                for A_, B_ in ((0, 8), (8, 4), (4, 0)):
                    sf += [(A_ + q, A_ + q + 1, B_ + q + 1), (A_ + q, B_ + q + 1, B_ + q)]
            su = rng.uniform(.35, .65, 2) + np.stack([np.concatenate([wdt, -wdt, wdt * 0]) / (r * 2), np.tile(k, 3) * 0.25], 1)
            sf = np.array(sf)
            if (np.cross(sv[sf[:, 1]] - sv[sf[:, 0]], sv[sf[:, 2]] - sv[sf[:, 0]]) * (sv[sf].mean(1) - mid_line.mean(0))).sum() < 0:
                sf = sf[:, ::-1]
            x = Surf(sv, sf, paint.tile_uv("stump", su[sf])); x.a["w"] = np.repeat(w[i:i + 1], len(sv), 0); out.append(x)
    res = merge(out)
    return res


def tooth_row(lo, hi, gum, tip):
    """Separate crooked teeth along the jaw, some of them snapped."""
    out = []
    for a in np.linspace(-76, 76, 14) + rng.normal(0, 1.2, 14):
        t = np.radians(a)
        mid = np.array([hi[0] * 0.97 * np.sin(t), 0, lo[2] + (hi[2] - lo[2]) * (np.cos(t) * 0.97)])
        ahead = unit(np.array([np.sin(t) * 0.8, 0, np.cos(t)])); along = np.cross([0, 1, 0], ahead)
        wide, deep = 0.0027 + 0.0012 * (abs(a) > 45), 0.0022 + 0.0018 * (abs(a) > 45)
        length = (tip - gum) * (rng.uniform(0.35, 0.6) if rng.random() < 0.2 else rng.uniform(0.85, 1.05))
        ring = lambda y, k, lean: [mid + along * (x * wide * k + lean) + ahead * z * deep * k + [0, y, 0] for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        v = np.array(ring(gum, 0.85, 0) + ring(gum + length * 0.6, 1.0, 0) + ring(gum + length, 0.62 if abs(a) < 45 else 0.85, rng.normal(0, 0.0005)))
        f = [t_ for r in (0, 4) for i in range(4) for t_ in ((r + i, r + (i + 1) % 4, r + 4 + (i + 1) % 4), (r + i, r + 4 + (i + 1) % 4, r + 4 + i))] + [(8, 9, 10), (8, 10, 11)]
        f = np.array(f)
        if (np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]) * (v[f].mean(1) - v.mean(0))).sum() < 0:
            f = f[:, ::-1]
        u = rng.uniform(0.1, 0.8) + 0.12 * np.tile([0, 1, 1, 0], 3); k = np.repeat([0.1, 0.6, 0.95], 4)
        out.append(Surf(v, f, paint.tile_uv("teeth", np.stack([u, k], 1)[f])))
    return out


def eyeball(c, r, sx):
    """Eye with a torn optic nerve, and the empty socket behind it."""
    V, F, U = [], [], []
    rings, sides = 7, 12
    for i in range(rings + 1):
        t = np.pi * i / rings
        for k in range(sides):
            a = 2 * np.pi * k / sides
            V.append([r * np.sin(t) * np.cos(a), r * np.sin(t) * np.sin(a), r * np.cos(t)])
            U.append([0.5 + 0.5 * t / np.pi * np.cos(a), 0.5 + 0.5 * t / np.pi * np.sin(a)])
    for i in range(rings):
        for k in range(sides):
            a, b, e, f = i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + k, (i + 1) * sides + (k + 1) % sides
            F += ([(a, e, f)] if i < rings - 1 else []) + ([(a, f, b)] if i else [])
    V, U, F = np.array(V), np.array(U), np.array(F)
    eye = Surf(V + c, F, paint.tile_uv("eye", U[F]))
    k = np.linspace(0, 1, 6)[:, None]
    nerve = tube(c + np.array([0, 0, -r * 0.9]) + k * [-sx * 0.006, 0, -0.022] + k ** 2 * [0, -0.008, 0], [.0022, .002, .0018, .0018, .0016, .001], 5, "artery")
    cup = []
    R = r * 1.14
    for i in range(5):
        t = np.pi / 2 * (1 - i / 4) * 1.12
        a = np.arange(12) / 12 * 2 * np.pi
        cup.append(np.stack([R * np.sin(t) * np.cos(a), R * np.sin(t) * np.sin(a), np.full(12, -R * np.cos(t) * 1.3)], 1))
    cv = np.concatenate(cup); cv += 0.0012 * noise(cv, 160)[:, None] * unit(cv); cf = []
    for i in range(4):
        for j in range(12):
            a, b = i * 12 + j, i * 12 + (j + 1) % 12
            cf += [(a, b, b + 12), (a, b + 12, a + 12)]
    cu = np.stack([0.5 + cv[:, 0] / R * 0.3, 0.5 + cv[:, 1] / R * 0.3], 1); cf = np.array(cf)
    return merge([eye, nerve]), Surf(cv + c, cf, paint.tile_uv("stump", cu[cf]))


def split_inside(inside, cuts, bones):
    """Cut bones and arteries where the body comes apart, and hand each length to the piece it stays with."""
    got = {}

    def give(name, v, f, bone):
        if len(f):
            s = Surf(v, f, np.zeros((len(f), 3, 2))); w = np.zeros((len(v), len(bones))); w[:, bones.index(bone)] = 1
            s.a["w"] = w; got.setdefault(name, []).append(s)

    def divide(v, f, names):
        """Cut by each joint in turn. Returns triangles beyond the cuts, one surface per name, then what is left."""
        s, out = Surf(v, f, np.zeros((len(f), 3, 2))), []
        for n in names:
            side = s.cut(cuts[n][0], lambda p: np.ones(len(p), bool))
            out.append(s.sub(side > 0)); s = s.sub(side <= 0)
        return out, s
    v, f = inside.pop("Bone_Neck")
    (top,), low = divide(v, f, ["Head"])
    give("Bone_NeckTop", top.v, top.f, "Head"); inside["Bone_Neck"] = (low.v, low.f)
    for n in ("Artery_Neck", "Organ_Trachea"):
        _, low = divide(*inside[n], ["Head"]); inside[n] = (low.v, low.f)
    for s, _ in SIDES:
        for kind in ("Bone_", "Artery_"):
            stay = (lambda a, b: a) if kind == "Bone_" else (lambda a, b: b)
            for part, near_cut, far_cut, trunk in (
                    ("UpperArm", "UpperArm", "LowerArm", stay(f"Bone_{s}Shoulder", "Artery_Torso")), ("LowerArm", "LowerArm", "Hand", None),
                    ("Hand", "Hand", None, None), ("UpperLeg", "UpperLeg", "LowerLeg", stay("Bone_Pelvis", "Artery_Torso")),
                    ("LowerLeg", None, "Foot", None), ("Foot", "Foot", None, None)):
                if kind + s + part not in inside:
                    continue
                v, f = inside.pop(kind + s + part)
                if far_cut:
                    (far,), rest = divide(v, f, [s + far_cut])
                    give(kind + s + far_cut, far.v, far.f, s + part); v, f = rest.v, rest.f
                if near_cut:
                    (own,), back = divide(v, f, [s + near_cut])
                    up = trunk or {"LowerArm": f"{kind}{s}UpperArm", "Hand": f"{kind}{s}LowerArm", "Foot": f"{kind}{s}LowerLeg"}[part]
                    give(up, back.v, back.f, s + part); v, f = own.v, own.f
                give(kind + s + part, v, f, s + part)
        for d in fit.DIGITS:
            for seg, bone in (("Metacarpal", "Metacarpal"), ("Proximal", "Proximal"), ("Middle", "Intermediate"), ("Distal", "Distal")):
                if f"{s}{d}_{seg}" not in inside:
                    continue
                v, f = inside.pop(f"{s}{d}_{seg}")
                if seg == "Metacarpal":
                    give(f"Bone_{s}Hand", v, f, f"{s}{d}{bone}")
                elif seg == "Proximal":
                    (own,), back = divide(v, f, [s + d])
                    give(f"Bone_{s}{d}", own.v, own.f, f"{s}{d}{bone}"); give(f"Bone_{s}Hand", back.v, back.f, f"{s}{d}{bone}")
                else:
                    give(f"Bone_{s}{d}", v, f, f"{s}{d}{bone}")
    return {n: merge(x) for n, x in got.items()}


# ---------------------------------------------------------------- scene
def make_rig(B):
    arm = bpy.data.armatures.new("Skeleton")
    rig = bpy.data.objects.new("Zombie", arm)
    bpy.context.collection.objects.link(rig)
    kit.activate(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    for b in B["bones"]:
        e = arm.edit_bones.new(b)
        e.head, e.tail = to_blender([B["head"][b]])[0], to_blender([B["tail"][b]])[0]
        e.align_roll(Vector((0, -1, 0)) if abs(e.vector.normalized().y) < 0.9 else Vector((0, 0, 1)))
    for b, p in zip(B["bones"], B["parents"]):
        if p:
            arm.edit_bones[b].parent = arm.edit_bones[p]
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def skin_to(o, rig, w, bones):
    top = np.argsort(-w, 1)[:, :4]
    val = np.take_along_axis(w, top, 1); val = np.where(val < 0.02, 0, val); val /= val.sum(1, keepdims=True)
    groups = {}
    for i in range(len(w)):
        for b, x in zip(top[i], val[i]):
            if x > 0:
                if b not in groups:
                    groups[b] = o.vertex_groups.new(name=bones[b])
                groups[b].add([i], float(x), "REPLACE")
    o.parent = rig
    o.modifiers.new("Skeleton", "ARMATURE").object = rig


def pin_to(o, rig, bone):
    """Rigid piece that rides on one bone and can be let go."""
    world = o.matrix_world.copy()
    o.parent, o.parent_type, o.parent_bone = rig, "BONE", bone
    bpy.context.view_layer.update()
    o.matrix_world = world


def centre_origin(o):
    me = o.data
    co = np.array([v.co[:] for v in me.vertices]); c = (co.min(0) + co.max(0)) / 2
    normals = [tuple(n.vector) for n in me.corner_normals]
    me.vertices.foreach_set("co", (co - c).ravel()); me.update()
    me.normals_split_custom_set(normals)
    o.location = c
    bpy.context.view_layer.update()


RIGID = {"Bone_Skull": "Head", "Bone_SkullCap": "Head", "Bone_Jaw": "Jaw", "Organ_Brain": "Head",
         "Bone_Sternum": "UpperChest", "Organ_Heart": "UpperChest", "Organ_LungL": "UpperChest", "Organ_LungR": "UpperChest",
         "Organ_Liver": "Chest", "Organ_Stomach": "Chest"}


def build():
    kit.reset()
    B = fit.load_body()
    w, eyes = add_face_bones(B)
    bones = B["bones"]
    raw = body_surface(B)
    full_v, body_faces = B["verts"].astype(float), B["faces"][B["group"] == 0]
    tri = np.concatenate([body_faces[:, [0, 1, 2]], body_faces[:, [0, 2, 3]]])
    print("fitting anatomy")
    inside, muscles, muscle_id = fit.fitted(B)

    # Rot the surface a little before it is simplified.
    n = raw.normals()
    pits = noise(raw.v, 55, 3)
    raw.v = raw.v + n * (np.minimum(0, pits + 0.25) * 0.0022)[:, None]
    hand = (np.abs(raw.v[:, 0]) > 0.45).astype(float)
    face = np.clip((raw.v[:, 1] - 1.50) / 0.05, 0, 1) * np.maximum(np.clip((raw.v[:, 2] - 0.03) / 0.05, 0, 1), np.abs(raw.v[:, 0]) > 0.066)
    keep = np.clip(0.25 + 0.75 * face + 0.4 * hand, 0, 1)

    print("skin, clothes and flesh")
    skin = dress(decimate(raw, SKIN_TRIS, keep))
    skin.a["w"] = transfer(skin.v, full_v, tri, w)
    whole = skin.sub(np.ones(len(skin.f), bool))
    skin.a["n"] = skin.normals()
    flesh = decimate(raw, FLESH_TRIS, 0.3 + 0.3 * hand)
    fn = flesh.normals()
    thin = np.where(np.abs(flesh.v[:, 0]) > 0.45, 0.0016, np.where(flesh.v[:, 1] > 1.52, 0.0034, np.where(flesh.v[:, 1] < 0.09, 0.002, 0.0042)))
    flesh.a["w"] = transfer(flesh.v, full_v, tri, w)
    shell, moved = fit.bvh(skin.v, skin.f), flesh.v - fn * thin[:, None]
    for d in np.unique(thin):  # both layers were simplified separately, so make sure none of the flesh pokes out
        m = thin == d
        moved[m] = fit.keep_under(moved[m], shell, d * 0.9)
    high = flesh.v[:, 1] > 1.53
    on = high[flesh.f].all(1)
    idx = np.flatnonzero(high); back = np.full(len(high), -1); back[idx] = np.arange(len(idx))
    eye_line = np.array([0, B["joint"]["l-eye"][1], 0.03])
    moved[high] = fit.shrink_head(moved[high], back[flesh.f[on]], shell, eye_line, 0.0026)
    body = ~high[flesh.f].any(1)
    low_idx, inv = np.unique(flesh.f[body], return_inverse=True)
    moved[low_idx] = fit.keep_under(moved[low_idx], shell, 0.0022, inv.reshape(-1, 3))
    flesh.v = moved
    flesh.a["n"] = fn
    flesh.uv = paint.tile_uv("flesh", flesh.uv)

    cuts, panels, slits = plan_cuts(B), plan_panels(B), plan_slits(B)
    label = separate(skin, cuts, panels, bones)
    flabel = separate(flesh, cuts, panels, bones, shrink=0.006, fine=0.022)
    parts = {p: skin.sub(label == p) for p in sorted(set(label))}
    meat = {p: flesh.sub(flabel == p) for p in sorted(set(flabel))}

    print("stumps")
    shaft_of = {"Head": "Bone_Neck", "UpperArm": "Bone_{}UpperArm", "LowerArm": "Bone_{}UpperArm", "Hand": "Bone_{}LowerArm",
                "UpperLeg": "Bone_{}UpperLeg", "LowerLeg": "Bone_{}UpperLeg", "Foot": "Bone_{}LowerLeg"}
    parent_part = {"Head": "Torso"}
    for s, _ in SIDES:
        parent_part.update({s + "UpperArm": "Torso", s + "LowerArm": s + "UpperArm", s + "Hand": s + "LowerArm", s + "UpperLeg": "Torso",
                            s + "LowerLeg": s + "UpperLeg", s + "Foot": s + "LowerLeg", **{s + d: s + "Hand" for d in fit.DIGITS}})
    below = lambda p: {p} | {q for c, d in parent_part.items() if d == p for q in below(c)}
    caps = {}
    from scipy.cluster.vq import kmeans2
    for name, cut in cuts.items():
        side = next((s for s, _ in SIDES if name.startswith(s)), ""); kind = name[len(side):]
        gone = np.isin(label.astype(str), list(below(name)) + (["Scalp"] if name == "Head" else []))
        loops = sorted((l for l in skin.rim(gone) if len(l) > 2 and np.linalg.norm(skin.v[l].mean(0) - cut[2]) < 0.09), key=len)[::-1]
        assert loops and len(loops[0]) > 5, (name, [len(x) for x in loops])
        bone = inside[shaft_of[kind].format(side)] if kind in shaft_of else inside[f"{name}_Proximal"]
        pts = crossings(bone, cut[0], cut[2], 0.06)
        two = kind in ("Hand", "Foot")
        groups = [pts]
        if two:
            _, g = kmeans2(pts, 2, seed=1, minit="++"); groups = [pts[g == 0], pts[g == 1]]
        shafts = [(g.mean(0), float(np.clip(np.linalg.norm(g - g.mean(0), axis=1).mean(), 0.0025, 0.016))) for g in groups if len(g)]
        r = np.linalg.norm(skin.v[loops[0]] - skin.v[loops[0]].mean(0), axis=1).mean()
        x = unit(np.cross(cut[3], [0.1, 0.2, 0.9])); y = np.cross(cut[3], x)
        mid = skin.v[loops[0]].mean(0)
        vessels = [(mid + (x * np.cos(a) + y * np.sin(a)) * r * 0.5, 0.045 * r + 0.0006) for a in ((0.6, 2.4, 4.4) if r > 0.02 else (1.0,))]
        if name == "Head":
            vessels.append((mid + np.array([0, 0, r * 0.45]), 0.0085))  # windpipe
        caps[f"Cap_{name}"] = stump([(l, 1) for l in loops], skin, cut, shafts, vessels, 1.0)
        caps[f"CapEnd_{name}"] = stump([(l[::-1], -1) for l in loops], skin, cut, shafts, vessels, 1.0)

    print("slits")
    for p, spec in slits.items():
        parts[p] = slit(parts[p], spec)
        meat[p] = slit(meat[p], (spec[0], spec[1] * 0.92, spec[2], spec[3] * 0.8), depth=0.02)

    # Hollow of the body, seen once the chest or belly is open.
    hollow = decimate(flesh.sub(np.isin(flabel.astype(str), ["Torso", "Chest", "Belly"])), 900)
    hollow.v = hollow.v - hollow.normals() * 0.010
    front = (hollow.v[hollow.f].mean(1)[:, 2] > 0.075) & (hollow.v[hollow.f].mean(1)[:, 1] < 1.40)
    hollow = hollow.sub(~front, flip=True)
    hollow.uv = paint.tile_uv("stump", np.clip(0.5 + (hollow.v[hollow.f][:, :, :2] - [0, 1.15]) * [1.2, 0.9], 0.15, 0.85))
    hollow.a["w"] = transfer(hollow.v, full_v, tri, w)

    teeth = {}
    for g, name in ((3, "Bone_TeethUpper"), (4, "Bone_TeethLower"), (5, "Organ_Tongue")):
        q = B["faces"][B["group"] == g]
        f = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
        x = Surf(full_v, f, np.zeros((len(f), 3, 2))).sub(np.ones(len(f), bool))
        lo, hi = x.v.min(0), x.v.max(0)
        x.uv = paint.tile_uv("tongue", ((x.v - lo) / (hi - lo))[x.f][:, :, [0, 2]])
        if g < 5:
            root, tip = (hi[1], lo[1]) if g == 3 else (lo[1], hi[1])
            x.v[:, 1] = root + (x.v[:, 1] - root) * 0.5  # the strip becomes the gum
            x = merge([x, *tooth_row(lo, hi, root + (tip - root) * 0.35, tip)])
        teeth[name] = x

    print("rig and objects")
    rig = make_rig(B)
    objs, unwrapped = {}, []

    def add(name, s, normals=None):
        o = to_object(name, s, normals); objs[name] = o
        return o
    for prefix, table in (("Part_", parts), ("Flesh_", meat)):
        for p, s in table.items():
            o = add(prefix + p, s, s.a["n"])
            if "open" in s.a:
                o.shape_key_add(name="Basis")
                k = o.shape_key_add(name="Slit")
                k.data.foreach_set("co", to_blender(s.v + s.a["open"]).ravel())
            skin_to(o, rig, s.a["w"], bones)
    for name, s in caps.items():
        skin_to(add(name, s), rig, s.a["w"], bones)
    skin_to(add("Cavity_Torso", hollow), rig, hollow.a["w"], bones)
    for side, sx in SIDES:
        eye, cup = eyeball(*eyes[side], sx)
        o = add(f"Organ_Eye{side[0]}", eye); centre_origin(o); pin_to(o, rig, side + "Eye")
        pin_to(add(f"Cap_{side}Eye", cup), rig, "Head")
    for name, s in teeth.items():
        pin_to(add(name, s), rig, "Head" if name == "Bone_TeethUpper" else "Jaw")
    pieces = split_inside(inside, cuts, bones)
    for name, (v, f) in list(inside.items()):
        if name in pieces or not (name in RIGID or name.startswith("Rib_")):
            x = Surf(v, f, np.zeros((len(f), 3, 2)), {"w": transfer(v, full_v, tri, w)})
            if name == "Bone_Pelvis":
                x.a["w"][:] = 0; x.a["w"][:, bones.index("Hips")] = 1
            pieces[name] = merge([x, pieces[name]]) if name in pieces else x
            del inside[name]
    shell = fit.bvh(skin.v, skin.f)
    for name in [f"Bone_{s}{k}" for s, _ in SIDES for k in ("Foot", *fit.DIGITS)]:  # leave out any tip that does not fit inside its toe or finger
        s = pieces[name]
        ok = np.ones(len(s.v), bool)
        for i, p in enumerate(s.v):
            spot, normal, _, dist = shell.find_nearest(Vector(p))
            ok[i] = (Vector(p) - spot).dot(normal) < 0
        pieces[name] = s.sub(ok[s.f].all(1))
    for name, s in pieces.items():
        skin_to(add(name, s), rig, s.a["w"], bones); unwrapped.append(name)
    for name, (v, f) in inside.items():
        o = add(name, Surf(v, f, np.zeros((len(f), 3, 2)))); unwrapped.append(name)
        centre_origin(o); pin_to(o, rig, RIGID.get(name, "UpperChest"))
    inside.update({n: (s.v, s.f) for n, s in pieces.items()})
    return dict(rig=rig, objs=objs, unwrapped=unwrapped, inside=inside, raw=raw, whole=whole, parent_part=parent_part, muscles=(muscles, muscle_id), B=B, bones=bones,
                eyes=eyes, teeth=teeth)


if __name__ == "__main__":
    import finish
    quick = "--quick" in sys.argv
    finish.run(build(), GAME, quick)
