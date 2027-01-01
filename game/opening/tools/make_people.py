"""Builds the clothed soldiers for the opening from MakeHuman's CC0 base body.
Run: python make_people.py <makehuman checkout>/makehuman/data ../models [names]
Needs: pip install bpy numpy. Every figure is an adult (young = 25, old = 70 in MakeHuman's scale)."""
import json
import sys
from collections import defaultdict
from pathlib import Path

import bpy
import numpy as np

DATA, OUT = Path(sys.argv[1]), Path(sys.argv[2])
rng = np.random.default_rng(4)

PEOPLE = {
    "deck": dict(targets=[("macrodetails/caucasian-male-young", 1), ("macrodetails/universal-male-young-averagemuscle-averageweight", .6),
                          ("macrodetails/universal-male-young-maxmuscle-averageweight", .4), ("chin/chin-width-incr", .4), ("nose/nose-hump-incr", .35)],
                 skin=(.72, .47, .36), hair=(.13, .08, .05), stubble=.35, eye=(.18, .28, .33), head="bare", vest=True),
    "deck_turned": dict(like="deck", gore="smashed", parts=True, head="bare", skin=(.47, .45, .38), eye=(.55, .55, .48)),
    "vega": dict(targets=[("macrodetails/caucasian-female-young", .65), ("macrodetails/caucasian-female-old", .35),
                          ("macrodetails/universal-female-young-averagemuscle-averageweight", 1), ("head/head-square", .3)],
                 skin=(.55, .34, .23), hair=(.04, .03, .03), stubble=0, eye=(.12, .07, .04), head="cap", vest=False),
    "marsh": dict(targets=[("macrodetails/caucasian-male-young", .4), ("macrodetails/caucasian-male-old", .6),
                           ("macrodetails/universal-male-young-averagemuscle-averageweight", .5),
                           ("macrodetails/universal-male-old-averagemuscle-averageweight", .5), ("chin/chin-prominent-incr", .3)],
                  skin=(.68, .45, .36), hair=(.42, .41, .4), stubble=.15, eye=(.25, .33, .38), head="cap", vest=False),
    "hollis": dict(targets=[("macrodetails/african-male-young", .5), ("macrodetails/caucasian-male-young", .5),
                            ("macrodetails/universal-male-young-averagemuscle-averageweight", 1), ("nose/nose-scale-horiz-incr", .3)],
                   skin=(.42, .26, .18), hair=(.03, .025, .02), stubble=.3, eye=(.1, .06, .03), head="flight", vest=True, suit=(.24, .25, .19)),
    "hollis_melted": dict(like="hollis", gore="melted", eye=(.6, .55, .45)),
    "trooper_a": dict(targets=[("macrodetails/african-male-young", 1), ("macrodetails/universal-male-young-maxmuscle-averageweight", 1)],
                      skin=(.27, .16, .11), hair=(.02, .02, .02), stubble=.2, eye=(.08, .05, .03), head="helmet", vest=True, lod=.4),
    "trooper_b": dict(targets=[("macrodetails/asian-male-young", 1), ("macrodetails/universal-male-young-averagemuscle-averageweight", 1)],
                      skin=(.66, .45, .33), hair=(.03, .025, .02), stubble=.1, eye=(.08, .05, .03), head="cap", vest=False, lod=.4),
    "hazmat": dict(targets=[("macrodetails/caucasian-male-young", 1), ("macrodetails/universal-male-young-averagemuscle-averageweight", 1)],
                   skin=(.05, .05, .05), hair=(.05, .05, .05), stubble=0, eye=(.1, .1, .1), head="gas", vest=False, suit=(.62, .55, .2), lod=.4),
}

verts, groups, group = [], defaultdict(list), ""
for line in open(DATA / "3dobjs/base.obj"):
    if line.startswith("v "):
        verts.append([float(x) for x in line.split()[1:4]])
    elif line.startswith("g "):
        group = line[2:].strip()
    elif line.startswith("f "):
        groups[group].append([int(p.split("/")[0]) - 1 for p in line.split()[1:]])
BASE = np.array(verts)
RIG = json.load(open(DATA / "rigs/default.mhskel"))
WEIGHTS = json.load(open(DATA / "rigs/default_weights.mhw"))["weights"]
FINGER = {"1": ("ThumbMetacarpal", "ThumbProximal", "ThumbDistal")}
for n, title in (("2", "Index"), ("3", "Middle"), ("4", "Ring"), ("5", "Little")):
    FINGER[n] = tuple(title + s for s in ("Proximal", "Intermediate", "Distal"))


PIECES = None  # filled instead of parented when a figure is cut into parts


def humanoid(bone):
    name, _, s = bone.partition(".")
    side = {"L": "Left", "R": "Right"}.get(s, "")
    for prefix, to in (("clavicle", "Shoulder"), ("shoulder01", "Shoulder"), ("upperarm", "UpperArm"), ("lowerarm", "LowerArm"),
                       ("wrist", "Hand"), ("metacarpal", "Hand"), ("upperleg", "UpperLeg"), ("lowerleg", "LowerLeg"),
                       ("foot", "Foot"), ("toe", "Toes")):
        if name.startswith(prefix):
            return side + to
    if name.startswith("finger"):
        return side + FINGER[name[6]][int(name[8]) - 1]
    if name in ("root", "pelvis"):
        return "Hips"
    if name in ("spine05", "spine04"):
        return "Spine"
    if name in ("spine03", "spine02"):
        return "Chest"
    if name in ("spine01", "breast"):
        return "UpperChest"
    if name.startswith("neck"):
        return "Neck"
    if name in ("jaw", "special04", "oris01", "oris02") or name.startswith(("tongue", "oris06", "oris07")):
        return "Jaw"
    return "Head"


PARENT = {"Hips": None, "Spine": "Hips", "Chest": "Spine", "UpperChest": "Chest", "Neck": "UpperChest", "Head": "Neck", "Jaw": "Head"}
START = {"Hips": "root", "Spine": "spine05", "Chest": "spine03", "UpperChest": "spine01", "Neck": "neck01", "Head": "head", "Jaw": "jaw"}
for s, side in (("L", "Left"), ("R", "Right")):
    chain = [("Shoulder", "UpperChest", "clavicle"), ("UpperArm", "Shoulder", "upperarm01"), ("LowerArm", "UpperArm", "lowerarm01"),
             ("Hand", "LowerArm", "wrist"), ("UpperLeg", "Hips", "upperleg01"), ("LowerLeg", "UpperLeg", "lowerleg01"),
             ("Foot", "LowerLeg", "foot"), ("Toes", "Foot", "toe2-1")]
    for name, parent, src in chain:
        PARENT[side + name] = parent if parent in ("UpperChest", "Hips") else side + parent
        START[side + name] = f"{src}.{s}"
    for n, names in FINGER.items():
        for i, name in enumerate(names):
            PARENT[side + name] = side + (names[i - 1] if i else "Hand")
            START[side + name] = f"finger{n}-{i + 1}.{s}"
BONES = list(PARENT)
W = np.zeros((len(BASE), len(BONES)))
for bone, pairs in WEIGHTS.items():
    for i, w in pairs:
        W[i, BONES.index(humanoid(bone))] += w
W /= np.maximum(W.sum(1, keepdims=True), 1e-9)


def target(path):
    d = np.zeros_like(BASE)
    for line in open(DATA / "targets" / f"{path}.target"):
        if line.strip() and not line.startswith("#"):
            p = line.split()
            d[int(p[0])] = [float(x) for x in p[1:4]]
    return d


def noise(p, freq, seed=0):
    r = np.random.default_rng(seed)
    out = np.zeros(len(p))
    for _ in range(7):
        d = r.normal(size=3)
        out += np.sin(p @ d * freq + r.uniform(0, 6.28))
    return out / 7


def normals(v, faces):
    n = np.zeros_like(v)
    for f in faces:
        c = np.cross(v[f[1]] - v[f[0]], v[f[2]] - v[f[0]])
        for i in f:
            n[i] += c
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def ramp(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def material(name, rough, metal=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    s = m.node_tree.nodes["Principled BSDF"]
    s.inputs["Roughness"].default_value, s.inputs["Metallic"].default_value = rough, metal
    if not m.node_tree.nodes.get("vc"):
        a = m.node_tree.nodes.new("ShaderNodeVertexColor")
        a.name, a.layer_name = "vc", "Color"
        m.node_tree.links.new(a.outputs[0], s.inputs["Base Color"])
    return m


def level(v, faces, *planes):
    """Pulls a garment's ragged open edge onto straight lines. planes: (axis, value, reach)."""
    count = defaultdict(int)
    for f in faces:
        for a, b in zip(f, f[1:] + f[:1]):
            count[min(a, b), max(a, b)] += 1
    edge = sorted({i for e, c in count.items() if c == 1 for i in e})
    v = v.copy()
    for axis, value, reach in planes:
        for i in edge:
            p = abs(v[i, axis]) if axis == 0 else v[i, axis]
            if abs(p - value) < reach:
                v[i, axis] = value * (np.sign(v[i, 0]) if axis == 0 else 1)
    return v


def add(name, v, faces, colour, weights, mat, arm, lod=1.0, uv_scale=0.0):
    used = sorted({i for f in faces for i in f})
    remap = {o: n for n, o in enumerate(used)}
    v, colour, weights = v[used], np.broadcast_to(colour, (len(v), 3))[used], weights[used]
    faces = [[remap[i] for i in f] for f in faces]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(p[0], -p[2], p[1]) for p in v], [], faces)
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    ca = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    ca.data.foreach_set("color", np.c_[np.clip(colour, 0, 1), np.ones(len(v))].ravel())
    uv = mesh.uv_layers.new(name="UVMap")
    if uv_scale:  # flat projection picked per face from the rest pose
        for poly in mesh.polygons:
            n = np.abs(poly.normal)
            for li in poly.loop_indices:
                p = mesh.vertices[mesh.loops[li].vertex_index].co
                uv.data[li].uv = ((p.y if n[0] > n[1] else p.x) * uv_scale, p.z * uv_scale)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(mat)
    vg = [obj.vertex_groups.new(name=b) for b in BONES]
    for i, row in enumerate(weights):
        top = np.argsort(row)[-4:]
        total = row[top].sum()
        for b in top:
            if row[b] > 0.01:
                vg[b].add([i], row[b] / total, "REPLACE")
    bpy.context.view_layer.objects.active = obj
    if lod < 1.0:
        m = obj.modifiers.new("lod", "DECIMATE")
        m.ratio = lod
        bpy.ops.object.modifier_apply(modifier="lod")
    if PIECES is not None:
        PIECES.append((obj, mat.name))
        return obj
    obj.parent = arm
    obj.modifiers.new("Armature", "ARMATURE").object = arm
    return obj


def rigid(bone, n):
    w = np.zeros((n, len(BONES)))
    w[:, BONES.index(bone)] = 1
    return w


def ball(rings, segs):
    v, f = [(0, 1, 0)], []
    for i in range(1, rings):
        a = np.pi * i / rings
        v += [(np.sin(a) * np.sin(b), np.cos(a), np.sin(a) * np.cos(b)) for b in np.linspace(0, 2 * np.pi, segs, endpoint=False)]
    v.append((0, -1, 0))
    for j in range(segs):
        k = (j + 1) % segs
        f.append([0, 1 + j, 1 + k])
        for i in range(rings - 2):
            a = 1 + i * segs
            f.append([a + j, a + segs + j, a + segs + k, a + k])
        a = 1 + (rings - 2) * segs
        f.append([a + j, len(v) - 1, a + k])
    return np.array(v, float), f


def block(size, at):
    s = np.array(size) / 2
    c = np.array([[x, y, z] for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float)
    return c * s + at, [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]


def part_of(bone):
    """The detachable piece a bone belongs to, in the names the zombie code uses."""
    if bone in ("Head", "Jaw", "Neck"):
        return "Head"
    for side in ("Left", "Right"):
        if bone.startswith(side):
            end = bone[len(side):]
            for p in ("UpperArm", "LowerArm", "UpperLeg", "LowerLeg"):
                if end == p:
                    return bone
            if end in ("Foot", "Toes"):
                return side + "Foot"
            if end != "Shoulder":
                return side + "Hand"
    return "Torso"


def cut_apart(pieces, arm, camo):
    """Joins the clothed figure and cuts it into Part_<Bone> meshes with one painted texture:
    left half seen from the front, right half from the back."""
    from PIL import Image
    size = 1024
    sheet, parts = np.zeros((size, size, 3)), defaultdict(lambda: ([], [], [], [], {}))
    depth = np.full((size, size), -9.0)
    for obj, mat in pieces:
        mesh = obj.data
        if obj.name.startswith("Eye"):
            obj.name = "Organ_" + obj.name.replace("_", "")
            obj.parent = arm
            obj.modifiers.new("Armature", "ARMATURE").object = arm
            continue
        co = np.array([(v.co.x, v.co.z, -v.co.y) for v in mesh.vertices])
        col = np.array([c.color[:3] for c in mesh.color_attributes["Color"].data])
        wt = np.zeros((len(co), len(BONES)))
        for v in mesh.vertices:
            for g in v.groups:
                wt[v.index, g.group] = g.weight
        mesh.calc_loop_triangles()
        for t in mesh.loop_triangles:
            i = list(t.vertices)
            p = co[i]
            n = np.cross(p[1] - p[0], p[2] - p[0])
            back = n[2] < 0
            uv = np.c_[(p[:, 0] * (-1 if back else 1) + 1) / 4 + (.5 if back else 0), p[:, 1] / 2]
            px = uv * size
            lo, hi = np.floor(px.min(0)).astype(int) - 1, np.ceil(px.max(0)).astype(int) + 2
            lo, hi = np.clip(lo, 0, size - 1), np.clip(hi, 0, size)
            gy, gx = np.mgrid[lo[1]:hi[1], lo[0]:hi[0]]
            (x0, y0), (x1, y1), (x2, y2) = px
            d = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
            if abs(d) > 1e-9 and gx.size:
                a = ((y1 - y2) * (gx + .5 - x2) + (x2 - x1) * (gy + .5 - y2)) / d
                b = ((y2 - y0) * (gx + .5 - x2) + (x0 - x2) * (gy + .5 - y2)) / d
                w = np.dstack([a, b, 1 - a - b])
                slack = -1.2 / max(np.sqrt(abs(d)), 1)
                z = (w @ p[:, 2]) * (-1 if back else 1)
                inside = (w > slack).all(2) & (z > depth[lo[1]:hi[1], lo[0]:hi[0]] - .004)
                c = np.clip(w, 0, 1) @ col[i]
                if mat == "Cloth":
                    at = w @ p
                    c = c * camo[(at[..., 1] * 1.6 * len(camo)).astype(int) % len(camo), (at[..., 0] * 1.6 * len(camo)).astype(int) % len(camo)] * 1.34
                sheet[lo[1]:hi[1], lo[0]:hi[0]][inside] = c[inside]
                depth[lo[1]:hi[1], lo[0]:hi[0]][inside] = z[inside]
            who = part_of(BONES[int(wt[i].sum(0).argmax())])
            vv, ff, uu, ww, seen = parts[who]
            face = []
            for k in range(3):
                key = (obj.name, i[k], bool(back))
                if key not in seen:
                    seen[key] = len(vv)
                    vv.append(p[k]); uu.append(uv[k]); ww.append(wt[i[k]])
                face.append(seen[key])
            ff.append(face)
        bpy.data.objects.remove(obj)
    path = Path(bpy.app.tempdir) / "turned.png"
    srgb = np.clip(sheet, 0, 1)
    Image.fromarray((srgb[::-1] * 255).astype(np.uint8)).save(path)
    mat = bpy.data.materials.new("Body")
    mat.use_nodes = True
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(path))
    tex.image.pack()
    mat.node_tree.links.new(tex.outputs[0], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    for who, (vv, ff, uu, ww, _) in parts.items():
        obj = add(f"Part_{who}", np.array(vv), ff, np.ones(3), np.array(ww), mat, arm)
        layer = obj.data.uv_layers.active.data
        for loop in obj.data.loops:
            layer[loop.index].uv = uu[loop.vertex_index]


def build(name):
    global PIECES
    spec = dict(PEOPLE[name])
    if "like" in spec:
        spec = {**PEOPLE[spec["like"]], **spec}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    PIECES = [] if spec.get("parts") else None
    v = BASE.copy()
    for path, w in spec["targets"]:
        v += target(path) * w
    v *= 0.1
    v[:, 1] -= v[[i for f in groups["body"] for i in f], 1].min()
    v[:, 1] += 0.03  # boot soles
    joint = {k: v[idx].mean(0) for k, idx in RIG["joints"].items()}
    head_of = {b: joint[RIG["bones"][START[b]]["head"]] for b in BONES}
    tail_of = {b: joint[RIG["bones"][START[b]]["tail"]] for b in BONES}

    bpy.ops.object.armature_add()
    arm = bpy.context.object
    arm.name = "Rig"
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    eb.remove(eb[0])
    z = lambda p: (p[0], -p[2], p[1])
    for b in BONES:
        e = eb.new(b)
        e.head = z(head_of[b])
        kids = [k for k in BONES if PARENT[k] == b and not k.endswith(("Jaw", "Shoulder", "UpperLeg", "ThumbMetacarpal"))]
        end = head_of[kids[0]] if len(kids) == 1 else tail_of[b]
        e.tail = z(end if np.linalg.norm(end - head_of[b]) > .005 else head_of[b] + [0, .05, 0])
        if PARENT[b]:
            e.parent = eb[PARENT[b]]
    bpy.ops.object.mode_set(mode="OBJECT")

    lod = spec.get("lod", 1.0)
    body, tights = groups["body"], groups["helper-tights"]
    main = W.argmax(1)
    is_ = lambda *names: np.isin(main, [i for i, b in enumerate(BONES) if any(n in b for n in names)])
    headish, handish = is_("Head", "Jaw", "Neck"), is_("Hand", "Thumb", "Index", "Middle", "Ring", "Little")
    n_body, n_t = normals(v, body), normals(v, tights)

    # --- skin: face, neck and hands. Everything else is under cloth ---
    eye = {s: v[sorted({i for f in groups[f"helper-{s}-eye"] for i in f})] for s in "lr"}
    eye_c = {s: (e.min(0) + e.max(0)) / 2 for s, e in eye.items()}
    eye_r = {s: (e.max(0) - e.min(0)).max() / 2 for s, e in eye.items()}
    brow_y, eye_z = eye_c["l"][1], eye_c["l"][2]
    teeth = v[sorted({i for f in groups["helper-upper-teeth"] for i in f})]
    mouth = np.array([0, teeth[:, 1].min() + .002, teeth[:, 2].max() + .01])
    col = np.tile(np.array(spec["skin"]), (len(v), 1))
    mottled = noise(v, 90, 1) * .5 + noise(v, 220, 2) * .5
    col *= (1 + mottled * .09)[:, None]
    face = ramp(v[:, 2], eye_z - .05, eye_z)
    warm = np.zeros(len(v))  # cheeks, nose and ears run redder
    for c, r in (((.036, brow_y - .035, eye_z + .01), .03), ((-.036, brow_y - .035, eye_z + .01), .03), ((0, brow_y - .035, eye_z + .035), .022)):
        warm += np.exp(-((v - np.array(c)) ** 2).sum(1) / r ** 2)
    warm += ramp(np.abs(v[:, 0]), .072, .085) * headish * .8
    col *= 1 + np.clip(warm, 0, 1)[:, None] * np.array([.03, -.08, -.08])
    for s in "lr":  # sockets
        d = np.linalg.norm((v - eye_c[s]) * [1, 1.3, .6], axis=1)
        col *= (1 - .32 * np.exp(-(d / .021) ** 2) * headish)[:, None]
        sx = np.sign(eye_c[s][0])
        bx = (v[:, 0] * sx - abs(eye_c[s][0])) / .024
        arch = brow_y + .019 - .006 * bx ** 2
        b = np.exp(-((v[:, 1] - arch) / .0055) ** 2) * ramp(1.15 - np.abs(bx), 0, .3) * face
        col = col * (1 - .8 * b[:, None]) + np.array(spec["hair"]) * .8 * b[:, None]
    lips = np.exp(-(((v[:, 0]) / .025) ** 4 + ((v[:, 1] - mouth[1]) / .0095) ** 4)) * face
    col = col * (1 - .6 * lips[:, None]) + np.array(spec["skin"]) * [.78, .52, .52] * .6 * lips[:, None]
    line = np.exp(-((v[:, 1] - mouth[1]) / .0028) ** 2) * ramp(.026 - np.abs(v[:, 0]), 0, .004) * face
    col *= (1 - .55 * line)[:, None]
    beard = ramp(brow_y - .045 - v[:, 1], 0, .02) * ramp(v[:, 1], brow_y - .15, brow_y - .11) * ramp(v[:, 2], eye_z - .085, eye_z - .05) * (1 - lips)
    st = beard * spec["stubble"] * (.8 + .5 * noise(v, 700, 3))
    col = col * (1 - st[:, None]) + np.array(spec["hair"]) * st[:, None]
    crown = brow_y + .062 - ramp(eye_z - v[:, 2], .015, .1) * .085 - ramp(eye_z - v[:, 2], .1, .15) * .035
    scalp = ramp(v[:, 1] - crown, -.006, .006) * headish * (np.abs(v[:, 0]) < .079)
    hair_amount = scalp * (.93 + .07 * noise(v, 800, 5))
    col = col * (1 - hair_amount[:, None]) + np.array(spec["hair"]) * hair_amount[:, None]
    sv = v + n_body * (scalp * .007)[:, None]
    gloves = spec.get("gloves", True)
    if gloves:
        col = np.where((handish & ~is_("Distal"))[:, None], np.array([.13, .125, .085]) * (1 + .2 * mottled[:, None]), col)
        sv = np.where((handish & ~is_("Distal"))[:, None], sv + n_body * .002, sv)
    eyes_gone = []
    if spec.get("gore") == "smashed":
        sv, col, eyes_gone = smash(sv, col, n_body, headish, brow_y, eye_z, eye_c, mouth)
    elif spec.get("gore") == "melted":
        sv, col, eyes_gone = melt(sv, col, n_body, headish, brow_y, eye_z, eye_c, mouth)
    keep = headish | handish | (is_("LowerArm") & (v[:, 0] * 0 + np.abs(v[:, 0]) > np.abs(head_of["LeftHand"][0]) - .05))
    low_neck = v[:, 1] > head_of["Neck"][1] - .09
    near_neck = (np.abs(v[:, 0]) < .11) & low_neck & is_("Neck", "UpperChest", "Shoulder", "Chest")
    skin = material("Skin", .55)
    add("Skin", sv, [f for f in body if all(keep[i] or near_neck[i] for i in f)], col, W, skin, arm, max(lod, .35) if lod < 1 else .62)
    for s in "lr":
        if s in eyes_gone:
            continue
        bv, bf = ball(12, 20)
        look = bv[:, [0, 2, 1]] * [1, -1, 1]  # pole to +Z, which is the pupil
        c = np.where((bv[:, 1] > .955)[:, None], .01, np.where((bv[:, 1] > .84)[:, None], np.array(spec["eye"]), np.array([.72, .69, .65])))
        add(f"Eye_{s.upper()}", look * eye_r[s] * .97 + eye_c[s], bf, c, rigid("Head", len(bv)), material("Eye", .08), arm)

    # --- uniform, grown off the body so it bends exactly where he does ---
    y_hip, y_knee, y_ank = head_of["LeftUpperLeg"][1], head_of["LeftLowerLeg"][1], head_of["LeftFoot"][1]
    boot = (is_("Foot", "Toes") | (v[:, 1] < y_ank + .15)) & ~handish
    legs = is_("UpperLeg", "LowerLeg", "Hips", "Spine") & ~boot & (v[:, 1] < y_hip + .16)
    top = (is_("Chest", "Shoulder", "UpperArm", "LowerArm", "Spine", "Hips") | (is_("UpperLeg") & (v[:, 1] > y_hip - .05))) & (v[:, 1] > y_hip - .07)
    top |= is_("Neck") & (v[:, 1] < head_of["Neck"][1] + .03)
    wr = noise(v * [1, 2.6, 1], 42, 8) * .6 + noise(v * [1, 2, 1], 95, 9) * .4
    bend = sum(np.exp(-((v - head_of[j]) ** 2).sum(1) / .09 ** 2) for j in
               ("LeftLowerArm", "RightLowerArm", "LeftLowerLeg", "RightLowerLeg", "LeftUpperArm", "RightUpperArm"))
    fold = wr * (.0045 + .006 * np.clip(bend, 0, 1))
    suit = np.array(spec.get("suit", (.62, .62, .62)))
    shade = 1 + np.clip(wr, -1, 1) * .28 - .15 * np.clip(bend, 0, 1)
    plain = "suit" in spec
    cloth = material("Suit" if plain else "Cloth", .92)
    trouser = .014 + .014 * np.exp(-((v[:, 1] - y_ank - .17) / .05) ** 2) + .008 * ramp(y_knee - v[:, 1], -.1, .1)
    jacket = .018 + .014 * ramp(y_hip + .1 - v[:, 1], 0, .15) * ~is_("Arm") + .01 * is_("LowerArm", "UpperArm")
    pick = lambda m: [f for f in tights if all(m[i] for i in f)]
    add("Trousers", v + n_t * (trouser + fold)[:, None], pick(legs | (boot & (v[:, 1] > y_ank + .1) & is_("LowerLeg"))), suit * shade[:, None], W, cloth, arm, lod if lod < 1 else .8, 1.6)
    jf = pick(top)
    add("Jacket", level(v + n_t * (jacket + fold)[:, None], jf, (1, y_hip - .06, .05), (1, head_of["Neck"][1] + .012, .05)), jf, suit * shade[:, None] * .97, W, cloth, arm, lod if lod < 1 else .8, 1.6)
    bv = v + n_t * .011
    sole = bv[:, 1] < .045
    bv[:, 1] = np.where(sole, np.minimum(bv[:, 1], .02) * .0 + .0, bv[:, 1])
    laces = 1 + .5 * (np.sin(v[:, 1] * 300) > .5) * (np.abs(v[:, 0] - np.sign(v[:, 0]) * head_of["LeftFoot"][0]) < .02) * (v[:, 2] > head_of["LeftFoot"][2])
    add("Boots", bv, pick(boot), np.where(sole[:, None], .03, np.array([.16, .115, .07]) * laces[:, None]), W, material("Leather", .6), arm, lod if lod < 1 else .7)
    gear = material("Gear", .85)
    gv, gf, gc, gw = [], [], [], []

    def put(pv, pf, c, w):
        base = sum(len(a) for a in gv)
        gv.append(pv); gf.extend([[i + base for i in f] for f in pf])
        gc.append(np.broadcast_to(np.array(c, float), (len(pv), 3)).copy()); gw.append(w)

    def shell(mask, off, c, thick=.022):
        """A hard layer over part of the torso, with closed edges."""
        faces = pick(mask)
        used = sorted({i for f in faces for i in f})
        m = {o: k for k, o in enumerate(used)}
        flat = level(v, faces, (0, .15, .035), (1, y_hip + .185, .03), (1, chest_y + .06, .03))
        outer, inner = flat[used] + n_t[used] * (off + thick), flat[used] + n_t[used] * off
        n = len(used)
        ff = [[m[i] for i in f] for f in faces]
        edges = defaultdict(int)
        for f in ff:
            for a, b in zip(f, f[1:] + f[:1]):
                edges[a, b] += 1
        rim = [[b, a, a + n, b + n] for a, b in edges if (b, a) not in edges]
        put(np.r_[outer, inner], ff + rim, c, np.r_[W[used], W[used]])

    def strap(bone, r, y, h, c, centre):
        seg = 24
        ring = [(np.sin(a), np.cos(a)) for a in np.linspace(0, 2 * np.pi, seg, endpoint=False)]
        pv = np.array([[centre[0] + x * r[0], y + d, centre[2] + zz * r[1]] for d in (-h / 2, h / 2) for x, zz in ring])
        put(pv, [[j, (j + 1) % seg, seg + (j + 1) % seg, seg + j] for j in range(seg)], c, rigid(bone, len(pv)))

    chest_y = head_of["UpperChest"][1]
    torso = is_("Spine", "Chest", "Shoulder", "Hips")
    tv = v[sorted({i for f in pick(torso & (np.abs(v[:, 1] - y_hip - .12) < .03)) for i in f})]
    waist_c, waist_r = (tv.min(0) + tv.max(0)) / 2, (tv.max(0) - tv.min(0)) / 2
    web = (.115, .12, .075)
    strap("Hips", (waist_r[0] + .036, waist_r[2] + .036), y_hip + .1, .05, (.07, .07, .05), waist_c)
    nb = v[[i for i in np.where(is_("Neck"))[0] if abs(v[i, 1] - head_of["Neck"][1] - .01) < .02]]
    nc, nr = (nb.min(0) + nb.max(0)) / 2, (nb.max(0) - nb.min(0)) / 2
    strap("UpperChest", (nr[0] * .5 + .052, nr[2] + .024), head_of["Neck"][1] + .008, .034, np.array(spec.get("suit", (.2, .21, .14))) * .8, nc)
    if spec["vest"]:
        plate = torso & (v[:, 1] > y_hip + .17) & (v[:, 1] < chest_y + .075) & (np.abs(v[:, 0]) < .155)
        shell(plate, .024, web)
        front = lambda x, y: v[[i for f in pick(torso) for i in f]][
            ((v[[i for f in pick(torso) for i in f]][:, :2] - [x, y]) ** 2).sum(1) < .05 ** 2][:, 2].max()
        for x in (-.085, 0, .085):
            put(*block((.068, .135, .035), (x, y_hip + .25, front(x, y_hip + .25) + .062)), (.13, .135, .09), rigid("Chest", 8))
            put(*block((.07, .04, .04), (x, y_hip + .31, front(x, y_hip + .3) + .063)), (.10, .105, .07), rigid("Chest", 8))
        put(*block((.09, .05, .012), (.05, chest_y + .03, front(.05, chest_y + .03) + .052)), (.2, .2, .15), rigid("UpperChest", 8))
        for s in (-1, 1):
            put(*block((.07, .16, .14), (s * (waist_r[0] + .07), y_hip + .03, waist_c[2])), web, rigid("Hips", 8))
    top_v = v[headish & (v[:, 1] > brow_y)]
    hc, hr = (top_v.min(0) + top_v.max(0)) / 2, (top_v.max(0) - top_v.min(0)) / 2
    hc = np.array([0, brow_y + .012, hc[2]])
    hr = np.array([min(hr[0], .082), top_v[:, 1].max() - hc[1], hr[2]])
    if spec["head"] in ("helmet", "flight"):
        bv, bf = ball(16, 28)
        flight = spec["head"] == "flight"
        grow = .03 if flight else .024
        h = bv * (hr + grow) + hc
        back = ramp(-bv[:, 2], -.35, .25)
        low = brow_y + .032 - back * (.10 if flight else .075)
        keep_f = [f for f in bf if any(h[i, 1] > low[i] for i in f)]
        h[:, 1] = np.maximum(h[:, 1], low)
        put(h, keep_f, (.2, .21, .15) if flight else (.19, .195, .13), rigid("Head", len(h)))
        for s in (-1, 1):
            e, ef = ball(8, 14)
            put(e * (.022, .05, .042) + (s * (hr[0] + .012), brow_y - .012, hc[2] - .005), ef, (.05, .05, .05), rigid("Head", len(e)))
        if flight:
            vis = bv * (hr + grow + .006) + hc
            put(vis, [f for f in bf if all(vis[i, 1] > brow_y + .04 and vis[i, 1] < brow_y + .10 and bv[i, 2] > .25 for i in f)], (.015, .015, .02), rigid("Head", len(vis)))
            put(*block((.008, .008, .07), (hr[0] * .8, mouth[1] + .004, mouth[2] - .005)), (.03, .03, .03), rigid("Head", 8))
    elif spec["head"] == "cap":
        bv, bf = ball(14, 28)
        h = bv * (hr + [.016, .006, .016]) + hc
        low = brow_y + .05 - ramp(-bv[:, 2], 0, .8) * .03
        keep_f = [f for f in bf if any(h[i, 1] > low[i] for i in f)]
        h[:, 1] = np.maximum(h[:, 1], low)
        h[:, 1] = np.minimum(h[:, 1], top_v[:, 1].max() + .004)
        put(h, keep_f, (.17, .175, .115), rigid("Head", len(h)))
        a = np.linspace(-1.05, 1.05, 12)
        rim = [(np.sin(t) * (hr[0] + .016), brow_y + .052, np.cos(t) * (hr[2] + .016) + hc[2]) for t in a]
        out = [(np.sin(t) * (hr[0] + .012), brow_y + .044 - .006 * np.cos(t), np.cos(t) * (hr[2] + .016) + hc[2] + .055 * np.cos(t) ** .5) if np.cos(t) > 0 else rim[k] for k, t in enumerate(a)]
        pv = np.array(rim + out)
        bq = [[i, i + 12, i + 13, i + 1] for i in range(11)]
        put(np.r_[pv, pv - [0, .004, 0]], bq + [[i + 24 for i in f[::-1]] for f in bq], (.15, .155, .1), rigid("Head", 48))
        if spec["hair"][0] < .1 and "female" in spec["targets"][0][0]:
            e, ef = ball(10, 16)
            put(e * (.036, .036, .03) + (0, brow_y + .02, hc[2] - hr[2] - .016), ef, spec["hair"], rigid("Head", len(e)))
    elif spec["head"] == "gas":
        bv, bf = ball(16, 28)
        h = bv * (hr + .03) + hc - [0, .05, 0]
        h = (bv * np.array([hr[0] + .03, .165, hr[2] + .015])) + hc - [0, .035, .012]
        put(h, bf, np.array(spec["suit"]) * .95, rigid("Head", len(h)))
        m = bv * (.072, .095, .05) + (0, brow_y - .03, eye_z + .035)
        put(m, bf, (.03, .032, .03), rigid("Head", len(m)))
        for s in (-1, 1):
            e, ef = ball(8, 16)
            put(e * (.027, .027, .012) + (s * .032, brow_y, eye_z + .076), ef, (.35, .4, .38), rigid("Head", len(e)))
        e, ef = ball(8, 16)
        put(e * (.032, .032, .035) + (0, mouth[1] - .005, eye_z + .09), ef, (.1, .11, .1), rigid("Head", len(e)))
    allv = np.concatenate(gv)
    gearw = np.concatenate(gw)
    add("Gear", allv, gf, np.concatenate(gc) * (1 + .12 * noise(allv, 130, 4))[:, None], gearw, gear, arm, 1.0)
    if spec.get("gore") == "melted":
        drip_strands(arm, mouth, brow_y, eye_z)
    if PIECES is not None:
        from PIL import Image
        camo = np.asarray(Image.open(OUT.parent / "textures/camo.png").convert("RGB")) / 255.0
        pieces, PIECES = PIECES, None
        cut_apart(pieces, arm, camo)
    tris = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.data.polygons)
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_format="GLB", export_vertex_color="ACTIVE",
                              export_all_vertex_colors=False, export_animations=False)
    print(f"{name}: {tris} triangles, {v[headish, 1].max():.2f} m tall")


def smash(v, col, n, headish, brow_y, eye_z, eye_c, mouth):
    """Deck's left side hit the door frame: cheek and socket driven in, jaw swung off line, bone through."""
    v, col = v.copy(), col.copy()
    hit = np.array([.03, brow_y - .022, eye_z + .012])
    d = np.linalg.norm((v - hit) * [1, .8, .8], axis=1)
    rough = noise(v, 260, 11) * .5 + noise(v, 620, 12) * .5
    crater = np.exp(-(d / (.043 + .006 * rough)) ** 4) * headish
    v[:, 2] -= crater * (.036 + .010 * rough)
    v[:, 0] -= crater * .012
    lip = np.exp(-((d - .05) / .010) ** 2) * headish * ramp(v[:, 2], eye_z - .05, eye_z)
    v += n * (lip * (.006 + .006 * rough))[:, None]
    nose = np.exp(-(((v - [0, brow_y - .035, eye_z + .035]) / [.02, .03, .03]) ** 2).sum(1)) * headish
    v[:, 0] -= nose * .014
    v[:, 2] -= nose * .014
    jaw = ramp(mouth[1] + .002 - v[:, 1], 0, .012) * ramp(v[:, 2], eye_z - .07, eye_z - .02) * ramp(v[:, 1], mouth[1] - .09, mouth[1] - .05) * headish
    v += jaw[:, None] * np.array([-.017, -.016, -.004])
    meat = np.array([.28, .018, .016])
    col = col * (1 - crater[:, None]) + meat * (1 + .7 * rough[:, None]) * crater[:, None]
    bone = np.exp(-((d - .035) / .006) ** 2) * (rough > .12) * headish
    col = col * (1 - .85 * bone[:, None]) + np.array([.72, .64, .48]) * .85 * bone[:, None]
    bruise = np.exp(-(d / .085) ** 2) * headish * (1 - crater)
    col = col * (1 - .7 * bruise[:, None]) + np.array([.16, .035, .065]) * .7 * bruise[:, None]
    run = headish * ramp(hit[1] - v[:, 1], 0, .02) * np.clip(noise(v * [1, .08, .3], 300, 14) * 2.2, 0, 1) * ramp(v[:, 2], eye_z - .09, eye_z - .03)
    col = col * (1 - .85 * run[:, None]) + np.array([.15, .006, .008]) * .85 * run[:, None]
    gap = np.exp(-(((v - mouth - [-.008, -.006, 0]) / [.022, .009, .03]) ** 2).sum(1)) * headish
    return v, col * (1 - .9 * gap[:, None]), ["l"]


def melt(v, col, n, headish, brow_y, eye_z, eye_c, mouth):
    """Hollis flew through the ash: the front of his face has run down like wax."""
    v, col = v.copy(), col.copy()
    front = ramp(v[:, 2], eye_z - .055, eye_z - .005) * ramp(v[:, 1], mouth[1] - .07, mouth[1] - .03) * ramp(brow_y + .065 - v[:, 1], 0, .02) * headish
    strand = noise(v * [1, .05, .4], 230, 21) * .6 + noise(v * [1, .12, .4], 520, 22) * .4
    fine = noise(v, 500, 23)
    sag = front * (.016 + .03 * np.clip(strand, 0, 1))
    v[:, 1] -= sag
    v += n * (front * (strand * .009 + fine * .002))[:, None]
    nose = np.exp(-(((v - [0, brow_y - .045, eye_z + .035]) / [.022, .03, .03]) ** 2).sum(1)) * headish
    v[:, 2] -= nose * .017
    raw = front * np.clip(.62 + .6 * strand, 0, 1)
    tone = np.array([.44, .10, .07]) * (1 + .5 * fine[:, None]) + np.clip(strand, 0, 1)[:, None] * np.array([.30, .27, .17]) - np.clip(-strand, 0, 1)[:, None] * np.array([.3, .09, .06])
    col = col * (1 - raw[:, None]) + tone * raw[:, None]
    bone = np.exp(-((np.linalg.norm((v - [-.036, brow_y - .03, eye_z + .008]) * [1, 1.5, .5], axis=1)) / .012) ** 2) * headish
    col = col * (1 - .8 * bone[:, None]) + np.array([.75, .68, .5]) * .8 * bone[:, None]
    for s in "lr":
        d = np.linalg.norm(v - eye_c[s] + [0, .006, 0], axis=1)
        col *= (1 - .75 * np.exp(-(d / .016) ** 2) * headish)[:, None]
    return v, np.clip(col, 0, 1), ["r"]


def drip_strands(arm, mouth, brow_y, eye_z):
    """Skin still stretching off the face."""
    vv, ff, cc = [], [], []
    for k in range(22):
        x = rng.uniform(-.045, .045)
        y0, length = rng.uniform(mouth[1] - .06, mouth[1] + .01), rng.uniform(.02, .075)
        zz = eye_z + .022 - abs(x) * .6
        r = rng.uniform(.0022, .0045)
        base = len(vv)
        for i in range(7):
            t = i / 6
            rad = r * (1 - .75 * np.sin(min(t, .85) / .85 * np.pi / 2)) + (r * .7 if i == 5 else 0)
            for j in range(6):
                a = j / 6 * 2 * np.pi
                vv.append((x + np.cos(a) * rad + .003 * np.sin(t * 5 + k), y0 - t * length, zz + np.sin(a) * rad + .006 * t))
                cc.append(np.array([.52, .2, .14]) * (1 - .55 * t))
        for i in range(6):
            for j in range(6):
                ff.append([base + i * 6 + j, base + (i + 1) * 6 + j, base + (i + 1) * 6 + (j + 1) % 6, base + i * 6 + (j + 1) % 6][::-1])
    add("Drips", np.array(vv), ff, np.array(cc), rigid("Head", len(vv)), material("Wet", .15), arm)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for who in sys.argv[3:] or PEOPLE:
        build(who)
