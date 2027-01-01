"""Merge the 1,651 source pieces into the named low-detail bones and organs the zombie uses -> source/anatomy.npz."""
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import kit  # noqa: E402  (loads bpy)
import bpy
import bmesh
import numpy as np
from scipy.spatial import cKDTree
from skimage.measure import marching_cubes

HERE = Path(__file__).resolve().parent
src = np.load("/tmp/anatomy_full.npz")
NAMES, SYS = [str(n) for n in src["names"]], src["systems"]
OUT = {}


def pick(pattern, system=None, skip=None):
    v, f, n = [], [], 0
    for i, name in enumerate(NAMES):
        if (system and SYS[i] not in system) or not re.search(pattern, name) or (skip and re.search(skip, name)):
            continue
        a, b = src["v_end"][i:i + 2]
        c, d = src["f_end"][i:i + 2]
        v.append(src["verts"][a:b]); f.append(src["faces"][c:d].astype(int) + n); n += b - a
    assert v, pattern
    return np.concatenate(v).astype(float), np.concatenate(f)


def obj(v, f):
    me = bpy.data.meshes.new("m")
    me.from_pydata(v.tolist(), [], f.tolist())
    o = bpy.data.objects.new("m", me)
    bpy.context.collection.objects.link(o)
    return o


def low(vf, tris, voxel=None, smooth=0, cut=None):
    """Optionally fuse everything into one closed surface, then decimate."""
    o = obj(*vf)
    kit.activate(o)

    def mod(kind, **kw):
        m = o.modifiers.new("x", kind)
        for k, val in kw.items():
            setattr(m, k, val)
        bpy.ops.object.modifier_apply(modifier=m.name)

    if voxel:
        mod("REMESH", mode="VOXEL", voxel_size=voxel)
        bm = bmesh.new(); bm.from_mesh(o.data)
        parts = kit._islands(bm)  # drop inner shells and crumbs
        big = max(parts, key=lambda p: sum(f.calc_area() for f in p))
        keep = {f.index for p in parts for f in p if len(p) > 0.12 * len(big)}
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context="FACES")
        bm.to_mesh(o.data); bm.free()
    else:
        bm = bmesh.new(); bm.from_mesh(o.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(o.data); bm.free()
    if smooth:
        mod("SMOOTH", iterations=smooth, factor=0.5)
    mod("TRIANGULATE")
    mod("DECIMATE", ratio=min(1, tris / max(len(o.data.polygons), 1)))
    mod("TRIANGULATE")
    v = np.array([p.co[:] for p in o.data.vertices])
    f = np.array([p.vertices[:] for p in o.data.polygons])
    bpy.data.objects.remove(o)
    return v, f


def put(name, vf):
    OUT[name] = vf
    print(f"{name:28s}{len(vf[1]):6d}")


def join(*parts):
    v, f, n = [], [], 0
    for a, b in parts:
        v.append(a); f.append(b + n); n += len(a)
    return np.concatenate(v), np.concatenate(f)


def split_cap(vf, point, normal):
    """Cut a closed mesh in two along a plane, filling both cut faces."""
    out = []
    for side in (1, -1):
        bm = bmesh.new(); o = obj(*vf); bm.from_mesh(o.data)
        r = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=point,
                                   plane_no=np.array(normal) * side, clear_inner=True)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.verts.index_update()
        out.append((np.array([v.co[:] for v in bm.verts]), np.array([[v.index for v in f.verts] for f in bm.faces])))
        bm.free(); bpy.data.objects.remove(o)
    return out


def blob(field, lo, hi, step, tris):
    axes = [np.arange(a, b, step) for a, b in zip(lo, hi)]
    grid = np.stack(np.meshgrid(*axes, indexing="ij"), -1)
    val = field(grid.reshape(-1, 3)).reshape(grid.shape[:3])
    v, f, _, _ = marching_cubes(val, 0.0, spacing=(step,) * 3)
    return low((v + lo, f[:, ::-1]), tris, smooth=4)


kit.reset()
put("Skin", low(pick("^Skin$"), 9000))

CRANIUM = "Frontal bone|parietal bone|temporal bone|Occipital bone|Sphenoid|Ethmoid|maxilla$|zygomatic bone|nasal bone|Vomer|palatine bone"
skull = low(pick(CRANIUM, ["skeletal"]), 1700, voxel=0.0016, smooth=2)
top = skull[0][:, 1].max()
cap, base = split_cap(skull, (0, top - 0.055, 0), (0, 1, -0.12))
put("Bone_SkullCap", cap)
put("Bone_Skull", base)
put("Bone_Jaw", low(pick("^Mandible$"), 420))
put("Bone_Neck", low(pick("cervical vertebra$|^Atlas$|^Axis$", ["skeletal"], "Interv"), 420, voxel=0.002))
put("Bone_Spine", low(pick("(thoracic|lumbar) vertebra$|^Sacrum$|Intervertebral", ["skeletal"], "cervical|axis"), 1300, voxel=0.003))
put("Bone_Pelvis", low(pick("hip bone$"), 620))
put("Bone_Sternum", low(pick("sternum|Manubrium|Xiphoid|costal cartilage"), 520, voxel=0.0025))
ORD = "first second third fourth fifth sixth seventh eighth ninth tenth eleventh twelfth".split()
for side in ("Left", "Right"):
    s = side.lower()
    for i, o in enumerate(ORD, 1):
        put(f"Rib_{side[0]}_{i:02d}", low(pick(f"^{side} {o} rib$"), 76 if i > 1 else 50))
    put(f"Bone_{side}Shoulder", join(low(pick(f"^{side} clavicle$"), 90), low(pick(f"^{side} scapula$"), 200, voxel=0.0025)))
    put(f"Bone_{side}UpperArm", low(pick(f"^{side} humerus$"), 180))
    put(f"Bone_{side}LowerArm", join(low(pick(f"^{side} radius$"), 110), low(pick(f"^{side} ulna$"), 110)))
    put(f"Bone_{side}Hand", join(
        low(pick(f"^{side} (capitate|hamate|lunate|scaphoid|trapezium|trapezoid|triquetral)$"), 130, voxel=0.002),
        low(pick(f"^{side} (second|third|fourth|fifth) metacarpal"), 200)))
    for god, src_name, digit in (("Thumb", "thumb", "first"), ("Index", "index finger", "second"), ("Middle", "middle finger", "third"),
                                 ("Ring", "ring finger", "fourth"), ("Little", "little finger", "fifth")):
        segs = (["first metacarpal"] if god == "Thumb" else []) + ["Proximal", "Middle", "Distal"]
        for seg in segs:
            if god == "Thumb" and seg == "Middle":
                continue
            pat = f"^{side} first metacarpal bone$" if "meta" in seg else f"^{seg} phalanx of {s} {src_name}$"
            put(f"{side}{god}_{seg.split()[-1].capitalize()}", low(pick(pat), 36))
    put(f"Bone_{side}UpperLeg", low(pick(f"^{side} femur$"), 220))
    put(f"Bone_{side}LowerLeg", join(low(pick(f"^{side} tibia$"), 160), low(pick(f"^{side} fibula$"), 80), low(pick(f"^{side} patella$"), 40)))
    put(f"Bone_{side}Foot", join(
        low(pick(f"^{side} (calcaneus|talus|cuboid|.*cuneiform bone)|Navicular bone of {s} foot"), 200, voxel=0.0025),
        low(pick(f"^{side} .* metatarsal"), 160), low(pick(f"phalanx of {s} .*toe"), 170)))
    A = ["arterial"]
    put(f"Artery_{side}UpperArm", low(pick(f"^{side} (brachial|deep brachial|superior ulnar collateral) artery$", A), 130))
    put(f"Artery_{side}LowerArm", low(pick(f"^{side} (radial|ulnar|common interosseous|anterior interosseous) artery$", A), 130))
    put(f"Artery_{side}Hand", low(pick(f"^{side} (superficial palmar arterial arch|deep palmar arch|.* common palmar digital artery)$", A), 110))
    put(f"Artery_{side}UpperLeg", low(pick(f"^{side} (femoral|lateral circumflex femoral) artery$", A), 110))
    put(f"Artery_{side}LowerLeg", low(pick(f"^{side} (popliteal|anterior tibial|posterior tibial) artery$", A), 150))

GYRI = "gyrus|parietal lobule|occipital lobe|White matter of|insula$"
put("Organ_Brain", low(pick(GYRI + "|^Cerebellum$|^Pons$|^Medulla|^Midbrain", ["nervous"]), 1100, voxel=0.0016))
put("Organ_Heart", low(pick("Wall of (ventricle|left atrium|right atrium)|[Cc]oronary artery$|interventricular branch of .* coronary artery$|"
                            "^Anterior interventricular vein$|^Ascending aorta$|^Pulmonary trunk$|Cavity of"), 1000, voxel=0.0016))
put("Organ_Stomach", low(pick("^Stomach$"), 220))
put("Organ_Guts", join(low(pick("[Ii]leum$|[Jj]ejunum$|^Duodenum$"), 900, voxel=0.003),
                       low(pick("colon$", ["digestive"], "[Tt]aenia|meso"), 500, voxel=0.004)))
put("Organ_Trachea", low(pick("^Trachea$|main bronchus$|^Thyroid cartilage|^Cricoid"), 260, voxel=0.002))
put("Artery_Torso", low(pick("^(Ascending|Descending|Abdominal|Descending thoracic) aorta$|^Arch of aorta|^Brachiocephalic artery$|"
                             "(common|external|internal) iliac artery$|(subclavian|axillary|lateral thoracic|internal thoracic) artery$|^(Left|Right) renal artery$",
                             ["arterial"]), 800, voxel=0.0016))
put("Artery_Neck", low(pick("(common|internal|external) carotid artery$|^(Left|Right) vertebral artery$", ["arterial"]), 220))

# The source has airways but no lung tissue, and only one lobe of the liver, so both are moulded from the space inside the ribs.
ribs = np.concatenate([OUT[f"Rib_{s}_{i:02d}"][0] for s in "LR" for i in range(1, 11)])
chest = np.concatenate([ribs, OUT["Bone_Sternum"][0]])
heart = pick("Wall of (ventricle|left atrium|right atrium)")[0]
heart_mid, heart_tree = heart.mean(0), cKDTree(heart)
spine_tree = cKDTree(OUT["Bone_Spine"][0])
levels = np.linspace(chest[:, 1].min(), chest[:, 1].max(), 26)
shape = []
for y in levels:
    p = chest[np.abs(chest[:, 1] - y) < 0.022]
    shape.append([np.abs(p[:, 0]).max(), p[:, 2].min(), p[:, 2].max()])
shape = np.array(shape)


def ribcage(p, inset):
    hx, z0, z1 = (np.interp(p[:, 1], levels, shape[:, i]) for i in range(3))
    hx, c, hz = hx - inset, (z0 + z1) / 2, (z1 - z0) / 2 - inset
    r = np.sqrt((p[:, 0] / hx) ** 2 + (np.abs((p[:, 2] - c) / hz)) ** 2.4)
    return (1 - r) * np.minimum(hx, hz)


def dome(p):  # height above the diaphragm
    return p[:, 1] - (heart_mid[1] - 0.045 - 1.6 * (np.abs(np.abs(p[:, 0]) - 0.07)) ** 1.4 - 0.9 * np.maximum(0, -p[:, 2] + 0.01))


def lung(sign):
    def field(p):
        side = sign * p[:, 0] - 0.012
        d = np.minimum.reduce([ribcage(p, 0.013), side, dome(p) - 0.004, 1.437 - p[:, 1],
                               heart_tree.query(p)[0] - 0.006, spine_tree.query(p)[0] - 0.008])
        inside_heart = ((p - heart_mid) / [0.05, 0.055, 0.04])
        d = np.where((inside_heart ** 2).sum(1) < 1, -0.01, d)
        fissure = np.abs(p[:, 1] - heart_mid[1] - 0.02 + 0.75 * (p[:, 2] - 0.0)) / 1.25  # groove between the lobes
        return np.minimum(d, d * 0.4 + fissure * 0.9 - 0.0015)
    return field


lo, hi = np.array([-0.17, 1.0, -0.15]), np.array([0.17, 1.46, 0.15])
put("Organ_LungL", blob(lung(1), lo, hi, 0.005, 620))
put("Organ_LungR", blob(lung(-1), lo, hi, 0.005, 620))


def liver(p):
    under = -dome(p) - 0.006
    slope = p[:, 1] - (heart_mid[1] - 0.175 + 0.55 * np.maximum(0, p[:, 0] + 0.06))
    return np.minimum.reduce([ribcage(p, 0.014), under, slope, 0.07 - p[:, 0], p[:, 2] + 0.05])


put("Organ_Liver", blob(liver, lo, hi, 0.006, 420))

names = list(OUT)
v_end = np.cumsum([0] + [len(OUT[n][0]) for n in names]); f_end = np.cumsum([0] + [len(OUT[n][1]) for n in names])
# Muscle bellies as points, for painting real muscle borders onto the flesh layer.
mus = [i for i, s in enumerate(SYS) if s == "muscular" and not re.search("papillary|pharyn|lary|rectus$|oblique$|levator ani", NAMES[i])]
pts, pid, seg = [], [], []
for k, i in enumerate(mus):
    a, b = src["v_end"][i:i + 2]
    p = src["verts"][a:b]; p = p[:: max(1, len(p) // 260)]
    pts.append(p); pid.append(np.full(len(p), k))
np.savez_compressed(HERE / "source/anatomy.npz", names=names, verts=np.concatenate([OUT[n][0] for n in names]).astype(np.float32),
                    faces=np.concatenate([OUT[n][1] for n in names]).astype(np.int32), v_end=v_end, f_end=f_end,
                    muscle_points=np.concatenate(pts).astype(np.float32), muscle_id=np.concatenate(pid).astype(np.int16))
