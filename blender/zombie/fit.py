"""Move the real anatomy from its own body into the zombie's body, and keep it all under the skin."""
from pathlib import Path

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
GODOT = {  # MakeHuman joint -> Godot humanoid name, without the side
    "Root": "Root", "pelvis": "Hips", "spine_01": "Spine", "spine_02": "Chest", "spine_03": "UpperChest", "neck_01": "Neck",
    "head": "Head", "clavicle": "Shoulder", "upperarm": "UpperArm", "lowerarm": "LowerArm", "hand": "Hand", "thigh": "UpperLeg",
    "calf": "LowerLeg", "foot": "Foot", "ball": "Toes", "thumb_01": "ThumbMetacarpal", "thumb_02": "ThumbProximal",
    "thumb_03": "ThumbDistal",
    **{f"{a}_{n}": f"{b}{c}" for a, b in (("index", "Index"), ("middle", "Middle"), ("ring", "Ring"), ("pinky", "Little"))
       for n, c in (("01", "Proximal"), ("02", "Intermediate"), ("03", "Distal"))}}
DIGITS = ("Thumb", "Index", "Middle", "Ring", "Little")


def godot_name(n):
    for suffix, side in (("_l", "Left"), ("_r", "Right")):
        if n.endswith(suffix):
            return side + GODOT[n[:-2]]
    return GODOT[n]


def load_body():
    h = np.load(HERE / "source/human.npz")
    b = {k: h[k] for k in h.files}
    b["bones"] = [godot_name(n) for n in b["bones"]]
    b["parents"] = [godot_name(p) if p else "" for p in b["parents"]]
    b["head"] = dict(zip(b["bones"], b["heads"].astype(float)))
    b["tail"] = dict(zip(b["bones"], b["tails"].astype(float)))
    b["joint"] = dict(zip(b["joint_names"], b["joints"].astype(float)))
    return b


def load_anatomy():
    a = np.load(HERE / "source/anatomy.npz")
    out = {}
    for i, n in enumerate(a["names"]):
        v, f = a["v_end"][i:i + 2], a["f_end"][i:i + 2]
        out[str(n)] = (a["verts"][v[0]:v[1]].astype(float), a["faces"][f[0]:f[1]].astype(int))
    return out, a["muscle_points"].astype(float), a["muscle_id"]


def bvh(v, f):
    return BVHTree.FromPolygons(v.tolist(), f.tolist())


def _reach(tree, origin, direction, far):
    hit = tree.ray_cast(Vector(origin), Vector(direction), far)
    return hit[3] if hit[0] is not None else None


def _unit(v):
    return v / np.linalg.norm(v)


def _frame(a, b, hint):
    """Axes along a->b, with the second axis as close to hint as possible."""
    y = _unit(b - a)
    z = _unit(hint - y * (hint @ y))
    return np.stack([np.cross(y, z), y, z])


def _segment(p, a, b, hint, a2, b2, hint2, radial):
    f, g = _frame(a, b, hint), _frame(a2, b2, hint2)
    s = np.linalg.norm(b2 - a2) / np.linalg.norm(b - a)
    return a2 + ((p - a) @ f.T * np.array([radial, s, radial])) @ g


def warp_maps(A, B):
    """Return {region: function} taking source-body points to zombie points."""
    skin_v, skin_f = A["Skin"]
    body_v, body_f = B["verts"].astype(float), B["faces"][B["group"] == 0]
    src, dst = bvh(skin_v, skin_f), bvh(body_v, body_f)
    H, J = B["head"], B["joint"]
    ends = lambda n, side=1: A[n][0]
    maps = {}

    # Trunk: match heights at known joints, then match width, front and back at every height.
    femur = {s: A[f"Bone_{s}UpperLeg"][0] for s in ("Left", "Right")}
    hip_src = np.mean([v[v[:, 1] > v[:, 1].max() - 0.03].mean(0) for v in femur.values()], 0)
    neck_v, jaw_v, cap_v = A["Bone_Neck"][0], A["Bone_Jaw"][0], A["Bone_SkullCap"][0]
    c7, c1 = neck_v[:, 1].min(), neck_v[:, 1].max()
    chin_src, top_src = jaw_v[:, 1].min() - 0.008, skin_v[:, 1].max()
    head_body = body_v[body_v[:, 1] > 1.5]
    teeth = B["verts"][np.unique(B["faces"][np.isin(B["group"], (3, 4))])]
    chin = head_body[(np.abs(head_body[:, 0]) < 0.01) & (head_body[:, 2] > 0.1) & (head_body[:, 1] < teeth[:, 1].min())]
    chin_y = chin[:, 1].min()
    ys = np.array([hip_src[1] - 0.15, hip_src[1], c7])
    yd = np.array([H["LeftUpperLeg"][1] - 0.15, H["LeftUpperLeg"][1], H["Neck"][1]])
    to_y = lambda y: np.interp(y, ys, yd) + np.where(y > ys[-1], y - ys[-1], 0) + np.where(y < ys[0], y - ys[0], 0)

    table = []
    spine = np.concatenate([A["Bone_Spine"][0], neck_v])
    for y in np.linspace(hip_src[1] - 0.05, c7, 30):
        mid = spine[np.abs(spine[:, 1] - y) < 0.03][:, 2].mean() if (np.abs(spine[:, 1] - y) < 0.03).any() else spine[:, 2].min()
        o, q = np.array([0, y, mid + 0.03]), None
        y2 = to_y(y)
        b2, f2 = (_reach(dst, (0.012, y2, z), (0, 0, d), 1) for z, d in ((0.02, -1), (0.02, 1)))
        b1, f1 = (_reach(src, (0.012, y, mid + 0.03), (0, 0, d), 1) for d in (-1, 1))
        w1, w2 = (_reach(t, c, (1, 0, 0), 1) for t, c in ((src, o), (dst, (0, y2, 0.02))))
        if None in (b1, b2, f1, f2, w1, w2):
            continue
        table.append([y, o[2] - b1, o[2] + f1, 0.02 - b2, 0.02 + f2, w1, w2])
    t = np.array(table)
    armpit = A["Bone_LeftShoulder"][0][:, 1].min() + 0.03  # above this the arms join on, so hold the last clean width
    clean = t[:, 0] < armpit
    wr = np.where(clean, t[:, 6] / t[:, 5], (t[clean][-1, 6] / t[clean][-1, 5]))

    def trunk(p):
        y = p[:, 1]
        zb, zf, zb2, zf2, s = (np.interp(y, t[:, 0], c) for c in (t[:, 1], t[:, 2], t[:, 3], t[:, 4], wr))
        return np.stack([p[:, 0] * s, to_y(y), zb2 + (p[:, 2] - zb) / (zf - zb) * (zf2 - zb2)], 1)

    maps["Torso"] = trunk
    ribs = np.concatenate([A[n][0] for n in A if n.startswith("Rib_")])
    for k, row in enumerate(t):  # bones sit 15 mm under the skin at the sides
        near = ribs[np.abs(ribs[:, 1] - row[0]) < 0.02]
        if len(near) and ribs[:, 1].min() + 0.06 < row[0] < armpit:
            wr[k] = (row[6] - 0.015) / np.abs(near[:, 0]).max()
    wr[t[:, 0] >= armpit] = wr[t[:, 0] < armpit][-1]
    wr[:] = np.convolve(np.pad(wr, 2, "edge"), np.ones(5) / 5, "valid")

    # Head: match brow-to-chin and front-to-back on the skull, then blend down the neck.
    up = body_v[body_v[:, 1] > H["Head"][1] + 0.05]
    skull = np.concatenate([A["Bone_Skull"][0], cap_v])
    teeth_src = np.array([0, 1.5455, 0.083])  # where the front teeth meet in the source body
    teeth_dst = np.array([0, teeth[:, 1].mean(), teeth[:, 2].max()])
    y_s = np.array([chin_src, teeth_src[1], top_src - 0.006]); y_d = np.array([chin_y, teeth_dst[1], up[:, 1].max() - 0.006])
    sx = (up[np.abs(up[:, 1] - up[:, 1].max() + 0.07) < 0.02][:, 0].max() - 0.007) / cap_v[:, 0].max()
    zs = np.array([skull[:, 2].min(), teeth_src[2]]); zd = np.array([up[:, 2].min() + 0.006, teeth_dst[2]])
    lin = lambda v, a, b: b[0] + (v - a[0]) * (b[-1] - b[0]) / (a[-1] - a[0])

    def head(p):
        y = np.interp(p[:, 1], y_s, y_d) + np.where(p[:, 1] < y_s[0], p[:, 1] - y_s[0], 0) + np.where(p[:, 1] > y_s[-1], p[:, 1] - y_s[-1], 0)
        return np.stack([p[:, 0] * sx, y, lin(p[:, 2], zs, zd)], 1)

    maps["Head"] = head

    def neck(p):
        w = np.clip((p[:, 1] - c7) / (c1 - 0.02 - c7), 0, 1)[:, None]
        w = w * w * (3 - 2 * w)
        return trunk(p) * (1 - w) + head(p) * w

    maps["Neck"] = neck

    fwd = np.array([0, 0, 1.0])
    for side, sx_ in (("Left", 1), ("Right", -1)):
        hum, ra, hand = (A[f"Bone_{side}{n}"][0] for n in ("UpperArm", "LowerArm", "Hand"))
        sh = hum[hum[:, 1] > hum[:, 1].max() - 0.025].mean(0)
        el = hum[hum[:, 1] < hum[:, 1].min() + 0.02].mean(0)
        wr_ = ra[ra[:, 1] < ra[:, 1].min() + 0.02].mean(0)
        S, E, W = (H[side + n] for n in ("UpperArm", "LowerArm", "Hand"))
        knuckles = lambda get: (get("Index"), get("Little"))
        ki, kl = knuckles(lambda d: A[f"{side}{d}_Proximal"][0][np.argmax(A[f"{side}{d}_Proximal"][0][:, 1])])
        KI, KL = knuckles(lambda d: H[f"{side}{d}Proximal"])
        across_s, across_d = ki - kl, KI - KL
        bend_s, bend_d = _unit(across_s), _unit(across_d)
        maps[side + "UpperArm"] = lambda p, a=(sh, el, fwd, S, E, fwd, 0.84): _segment(p, *a)
        maps[side + "LowerArm"] = lambda p, a=(el, wr_, bend_s, E, W, bend_d, 0.9): _segment(p, *a)
        mid_s, mid_d = (ki + kl) / 2, (KI + KL) / 2
        rad = np.linalg.norm(across_d) / np.linalg.norm(across_s)
        maps[side + "Hand"] = lambda p, a=(wr_, mid_s, across_s, W, mid_d, across_d, rad): _segment(p, *a)
        for d in DIGITS:
            chain = ["Metacarpal", "Proximal", "Distal"] if d == "Thumb" else ["Proximal", "Intermediate", "Distal"]
            for seg in chain:
                src_seg = {"Intermediate": "Middle"}.get(seg, seg)
                v = A[f"{side}{d}_{src_seg}"][0]
                axis = np.linalg.svd(v - v.mean(0))[2][0]
                axis = axis if axis @ (v.mean(0) - wr_) > 0 else -axis
                k = (v - v.mean(0)) @ axis
                a, b = v.mean(0) + axis * k.min(), v.mean(0) + axis * k.max()
                a2, b2 = H[f"{side}{d}{seg}"], B["tail"][f"{side}{d}{seg}"]
                if seg == "Distal":
                    b2 = a2 + (b2 - a2) * 0.82
                maps[f"{side}{d}_{src_seg}"] = lambda p, q=(a, b, across_s, a2, b2, across_d, 0.62 if d == "Thumb" else 0.75): _segment(p, *q)
        fem, tib, foot = (A[f"Bone_{side}{n}"][0] for n in ("UpperLeg", "LowerLeg", "Foot"))
        hp = fem[(fem[:, 1] > fem[:, 1].max() - 0.045) & (np.abs(fem[:, 0]) < np.abs(fem[:, 0]).min() + 0.045)].mean(0)
        kn = fem[fem[:, 1] < fem[:, 1].min() + 0.03].mean(0)
        an = tib[tib[:, 1] < tib[:, 1].min() + 0.03].mean(0)
        HP, KN, AN = (H[side + n] for n in ("UpperLeg", "LowerLeg", "Foot"))
        maps[side + "UpperLeg"] = lambda p, a=(hp, kn, fwd, HP, KN, fwd, 0.9): _segment(p, *a)
        maps[side + "LowerLeg"] = lambda p, a=(kn, an, fwd, KN, AN, fwd, 0.9): _segment(p, *a)
        fb = body_v[(body_v[:, 1] < 0.07) & (sx_ * body_v[:, 0] > 0)]
        lo, hi, LO, HI = foot.min(0), foot.max(0), fb.min(0) + [0.009, 0.006, 0.01], fb.max(0) - [0.009, 0, 0.009]
        HI[1] = AN[1] + 0.012

        def foot_map(p, lo=lo, hi=hi, LO=LO, HI=HI):
            return LO + (p - lo) / (hi - lo) * (HI - LO)
        maps[side + "Foot"] = foot_map
        # Shoulder blade and collar bone: trunk fit, slid so the socket meets the arm.
        off = S - trunk(sh[None])[0]

        def shoulder(p, off=off, sx_=sx_):
            q = trunk(p)
            w = np.clip((sx_ * q[:, 0] - 0.02) / (sx_ * (S - off)[0] - 0.03), 0, 1)[:, None]
            return q + off * w
        maps[side + "Shoulder"] = shoulder
    return maps


def region(name):
    part = name.split("_", 1)[1] if name.startswith(("Bone_", "Artery_")) else name
    if part in ("SkullCap", "Skull", "Jaw") or name == "Organ_Brain":
        return "Head"
    if part in ("Neck",) or name == "Organ_Trachea":
        return "Neck"
    return part if part.startswith(("Left", "Right")) else "Torso"


def keep_under(v, tree, depth, f=None):
    """Push points that are closer than depth to the skin, or outside it, back inside. With f, also keep the middle of each face in."""
    out = v.copy()

    def push(p, d):
        spot, normal, _, dist = tree.find_nearest(Vector(p))
        inside = dist if (Vector(p) - spot).dot(normal) < 0 else -dist
        return np.array(spot - normal * d) - p if inside < d else None
    for i, p in enumerate(v):
        move = push(p, depth)
        if move is not None:
            out[i] = p + move
    if f is not None:
        spots = [(1, 1, 1), (1, 1, 0), (0, 1, 1), (1, 0, 1)]
        for _ in range(8):
            shift, hits = np.zeros_like(out), np.zeros(len(out))
            for t in f:
                for k in spots:
                    k = np.array(k) / sum(k)
                    move = push(k @ out[t], depth * 0.6)
                    if move is not None:
                        shift[t] += move * 1.3; hits[t] += 1
            if not hits.any():
                break
            out += shift / np.maximum(hits, 1)[:, None]
    return out


def shrink_head(v, f, tree, c, depth):
    """Draw skull points straight in toward the middle of the head until skin covers them. Lips, lids and nostrils cannot fold it."""
    def limit(p):
        d = p - c; r = np.linalg.norm(d); d = d / r
        hit = tree.ray_cast(Vector(c + d * 0.4), Vector(-d), 0.4)
        return (0.4 - hit[3] - depth) / r if hit[0] is not None else 9
    out = v.copy()
    for i, p in enumerate(v):
        out[i] = c + (p - c) * min(1, max(limit(p), 0.3))
    for _ in range(6):
        scale = np.ones(len(out))
        for t in f:
            for k in ((1, 1, 1), (1, 1, 0), (0, 1, 1), (1, 0, 1)):
                q = limit(np.array(k) / sum(k) @ out[t])
                if q < 1:
                    scale[t] = np.minimum(scale[t], max(q, 0.93))
        if scale.min() == 1:
            break
        out = c + (out - c) * scale[:, None]
    return out


def mouth_lining(B, skin, teeth):
    """Faces inside the mouth: near the teeth, and looking straight at another part of the head."""
    v = B["verts"].astype(float)
    tree, out = bvh(v, skin), np.zeros(len(skin), bool)
    for i, f in enumerate(skin):
        c = v[f].mean(0)
        if abs(c[1] - teeth[:, 1].mean()) < 0.05 and c[2] > teeth[:, 2].min() - 0.05 and c[2] < teeth[:, 2].max() + 0.004:
            n = _unit(np.cross(v[f[2]] - v[f[0]], v[f[3]] - v[f[1]]))
            deep = c[2] < teeth[:, 2].max() - 0.03
            out[i] = (deep or n[2] < 0.1) and _reach(tree, c + n * 1e-4, n, 0.08) is not None
    return out


def fitted(B):
    A, mus, mus_id = load_anatomy()
    maps = warp_maps(A, B)
    skin = B["faces"][B["group"] == 0]
    teeth = B["verts"][np.unique(B["faces"][np.isin(B["group"], (3, 4))])]
    mouth = mouth_lining(B, skin, teeth)
    tree = bvh(B["verts"].astype(float), skin[~mouth])  # the lining of the mouth is not the outside of the head
    out, centre = {}, np.array([0, B["joint"]["l-eye"][1], 0.03])
    for name, (v, f) in A.items():
        if name == "Skin":
            continue
        depth = 0.0035 if "_Distal" in name or "Foot" in name or "Hand" in name else 0.006 if name.startswith(("Bone", "Rib", "Left", "Right")) else 0.012
        if name.startswith("Bone") and ("Shoulder" in name or "Sternum" in name):
            depth = 0.010
        p = maps[region(name)](v)
        if name in ("Bone_Skull", "Bone_SkullCap", "Bone_Jaw"):
            out[name] = (shrink_head(p, f, tree, centre, 0.0095), f)
            continue
        soft = any(k in name for k in ("Sternum", "Shoulder", "Foot", "Hand")) and name.startswith("Bone")
        out[name] = (keep_under(p, tree, depth, f if soft else None), f)
    # Muscles: give each point to the limb whose bone it is nearest in the source body.
    from scipy.spatial import cKDTree
    limb = ["Head", "Neck", "Torso"] + [s + n for s in ("Left", "Right") for n in ("UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot")]
    pts, lab = [], []
    for n, (v, _) in A.items():
        r = region(n)
        if n != "Skin" and r in limb:
            pts.append(v); lab.append(np.full(len(v), limb.index(r)))
    near = np.concatenate(lab)[cKDTree(np.concatenate(pts)).query(mus)[1]]
    moved = mus.copy()
    for i, r in enumerate(limb):
        if (near == i).any():
            moved[near == i] = maps[r](mus[near == i])
    return out, moved, mus_id
