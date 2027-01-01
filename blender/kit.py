"""Headless modeling helpers: catch broken geometry, fix it, and export game-ready GLB files."""
import math
import os
from pathlib import Path

HERE = Path(__file__).resolve().parent
(HERE / "addons/scripts/addons").mkdir(parents=True, exist_ok=True)
os.environ.setdefault("BLENDER_USER_RESOURCES", str(HERE / "addons"))

import bpy  # must load first; it provides bmesh and mathutils
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from PIL import Image, ImageDraw


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def enable(addon):
    """Turn on an add-on from setup.sh: 'building_tools' or 'treegen'."""
    import addon_utils
    addon_utils.modules(refresh=True)
    if not addon_utils.enable(addon):
        raise RuntimeError(f"{addon} did not load; run setup.sh")


def meshes():
    return [o for o in bpy.context.scene.objects if o.type == "MESH"]


def activate(obj):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def from_cad(part, name, tolerance=0.001, angle=0.2):
    """Turn a build123d part (in metres) into a Blender object."""
    verts, tris = part.tessellate(tolerance, angle)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts], [], tris)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def bake_modifiers(obj):
    """Apply modifiers, rotation and scale so checks see what the game will see."""
    if obj.data.users > 1:
        obj.data = obj.data.copy()
    activate(obj)
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)


def repair(obj, fill_holes=True, merge=1e-5):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=merge)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=merge)
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    if fill_holes:
        bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()


def retopo(obj, faces, sharp=False):
    """Rebuild as clean quads. QuadriFlow rejects some voxel meshes until they are lightly smoothed."""
    activate(obj)
    for attempt in range(3):
        result = bpy.ops.object.quadriflow_remesh(mode="FACES", target_faces=faces, use_preserve_sharp=sharp)
        if "FINISHED" in result:
            return
        mod = obj.modifiers.new("relax", "SMOOTH")
        mod.iterations = 3
        bpy.ops.object.modifier_apply(modifier=mod.name)
    raise RuntimeError(f"{obj.name}: could not be rebuilt as quads")


def unwrap(obj, margin=0.005):
    activate(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=margin)
    bpy.ops.object.mode_set(mode="OBJECT")


def _islands(bm):
    bm.faces.ensure_lookup_table()
    seen, out = set(), []
    for start in bm.faces:
        if start.index in seen:
            continue
        seen.add(start.index)
        stack, faces = [start], []
        while stack:
            f = stack.pop()
            faces.append(f)
            for v in f.verts:
                for g in v.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        stack.append(g)
        out.append(faces)
    return out


def _uv_overlap(obj, size=1024):
    uv = obj.data.uv_layers.active.data
    obj.data.calc_loop_triangles()
    img = Image.new("1", (size, size))
    draw, area = ImageDraw.Draw(img), 0.0
    for t in obj.data.loop_triangles:
        a, b, c = (uv[i].uv for i in t.loops)
        area += abs((b - a).cross(c - a)) / 2
        draw.polygon([(p.x * size, p.y * size) for p in (a, b, c)], fill=1)
    return area / max(float(np.asarray(img).mean()), 1e-9)


def check(objs=None, max_tris=10000, max_materials=2, size=None, allow_open=False, touch=0.002):
    """Return a list of faults. size is the expected (x, y, z) in metres, matched within 10%."""
    objs = objs or meshes()
    faults, parts, tris, mats = [], [], 0, set()
    lo, hi = Vector([math.inf] * 3), Vector([-math.inf] * 3)
    if not objs:
        return ["no meshes in the scene"]
    for o in objs:
        say = lambda text: faults.append(f"{o.name}: {text}")
        if any(abs(s - 1) > 1e-4 for s in o.matrix_world.to_scale()):
            say("scale is not applied")
        mats |= {m.name for m in o.data.materials if m}
        if not any(o.data.materials):
            say("no material")
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.transform(o.matrix_world)
        bm.normal_update()
        tris += sum(len(f.verts) - 2 for f in bm.faces)
        for v in bm.verts:
            lo, hi = Vector(map(min, lo, v.co)), Vector(map(max, hi, v.co))
        for text, n in (
            ("open edges (holes)", 0 if allow_open else sum(e.is_boundary for e in bm.edges)),
            ("edges shared by 3+ faces", sum(len(e.link_faces) > 2 for e in bm.edges)),
            ("flipped neighbours", sum(len(e.link_faces) == 2 and not e.is_contiguous for e in bm.edges)),
            ("zero-area faces", sum(f.calc_area() < 1e-10 for f in bm.faces)),
            ("loose vertices", sum(not v.link_faces for v in bm.verts)),
        ):
            if n:
                say(f"{n} {text}")
        for faces in _islands(bm):
            index, verts, polys = {}, [], []
            for f in faces:
                for v in f.verts:
                    if v.index not in index:
                        index[v.index] = len(verts)
                        verts.append(v.co.copy())
                polys.append([index[v.index] for v in f.verts])
            closed = all(e.is_manifold for f in faces for e in f.edges)
            volume = sum(
                f.verts[0].co.dot(f.verts[i].co.cross(f.verts[i + 1].co))
                for f in faces for i in range(1, len(f.verts) - 1)
            ) / 6
            if closed and volume < 0:
                say("a closed part is inside out")
            parts.append((o.name, verts, [(f.calc_center_median(), f.normal.copy(), f.calc_area()) for f in faces],
                          BVHTree.FromPolygons(verts, polys)))
        bm.free()
        if not o.data.uv_layers:
            say("no UVs")
        else:
            uv = np.array([tuple(l.uv) for l in o.data.uv_layers.active.data])
            if uv.min() < -1e-3 or uv.max() > 1.001:
                say("UVs go outside the texture")
            elif _uv_overlap(o) > 1.1:
                say("UVs overlap")
    faults += _floating(parts, touch) + _z_fighting(parts)
    if tris > max_tris:
        faults.append(f"{tris} triangles, budget is {max_tris}")
    if len(mats) > max_materials:
        faults.append(f"{len(mats)} materials, budget is {max_materials} (each one is a draw call)")
    if size and any(abs(g - w) > 0.1 * w for g, w in zip(hi - lo, size)):
        faults.append("size is %.3f x %.3f x %.3f m" % tuple(hi - lo) + ", expected %.3f x %.3f x %.3f m" % tuple(size))
    return faults


def _near(a, b, limit):
    if a[3].overlap(b[3]):
        return True
    return any(b[3].find_nearest(v, limit)[0] for v in a[1]) or any(a[3].find_nearest(v, limit)[0] for v in b[1])


def _floating(parts, limit):
    group = list(range(len(parts)))

    def root(i):
        while group[i] != i:
            i = group[i]
        return i

    for i in range(len(parts)):
        for j in range(i):
            if root(i) != root(j) and _near(parts[i], parts[j], limit):
                group[root(i)] = root(j)
    sizes = {}
    for i, p in enumerate(parts):
        sizes[root(i)] = sizes.get(root(i), 0) + sum(a for _, _, a in p[2])
    main = max(sizes, key=sizes.get)
    return [f"{parts[i][0]}: a part is floating, touching nothing" for i in sizes if i != main]


def _z_fighting(parts):
    hits = {}
    for i, a in enumerate(parts):
        for j, b in enumerate(parts):
            if i == j:
                continue
            for centre, normal, area in a[2]:
                if area < 1e-6:
                    continue
                spot, other, _, _ = b[3].find_nearest(centre, 1e-4)
                if spot and normal.dot(other) > 0.999:
                    key = tuple(sorted((a[0], b[0])))
                    hits[key] = hits.get(key, 0) + 1
    return [f"{a} / {b}: {n} faces flicker in the same plane" for (a, b), n in hits.items()]


def lods(obj, ratios=(0.5, 0.2)):
    out = []
    for i, r in enumerate(ratios, 1):
        c = obj.copy()
        c.data = obj.data.copy()
        c.name = f"{obj.name}_LOD{i}"
        bpy.context.collection.objects.link(c)
        activate(c)
        mod = c.modifiers.new("lod", "DECIMATE")
        mod.ratio = r
        bpy.ops.object.modifier_apply(modifier=mod.name)
        out.append(c)
    return out


def collider(objs, max_hulls=8):
    """Split the shape into simple convex blocks for physics and grabbing."""
    import coacd
    coacd.set_log_level("error")
    verts, tris = [], []
    for o in objs:
        o.data.calc_loop_triangles()
        base = len(verts)
        verts += [tuple(o.matrix_world @ v.co) for v in o.data.vertices]
        tris += [[base + i for i in t.vertices] for t in o.data.loop_triangles]
    hulls = coacd.run_coacd(coacd.Mesh(np.array(verts), np.array(tris)), threshold=0.08, max_convex_hull=max_hulls,
                            decimate=True, max_ch_vertex=32)
    out = []
    for i, (v, f) in enumerate(hulls):
        mesh = bpy.data.meshes.new(f"collider_{i}")
        mesh.from_pydata(v.tolist(), [], f.tolist())
        out.append(bpy.data.objects.new(mesh.name, mesh))
        bpy.context.collection.objects.link(out[-1])
    return out


def export(objs, path):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_apply=True)


def preview(objs, path, title="", px=480, samples=24):
    """Render front, side, top and three-quarter views to one picture."""
    scene = bpy.context.scene
    hidden = [o for o in meshes() if o not in objs and not o.hide_render]
    for o in hidden:
        o.hide_render = True
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo, hi = Vector([min(p[i] for p in pts) for i in range(3)]), Vector([max(p[i] for p in pts) for i in range(3)])
    mid, radius = (lo + hi) / 2, max((hi - lo).length / 2, 1e-3)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.render.resolution_x = scene.render.resolution_y = px
    world = scene.world or bpy.data.worlds.new("preview")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.32, 0.35, 0.4, 1)
    sun = bpy.data.objects.new("preview_sun", bpy.data.lights.new("preview_sun", "SUN"))
    sun.data.energy, sun.data.angle, sun.rotation_euler = 3, 0.2, (0.7, 0.2, 0.6)
    cam = bpy.data.objects.new("preview_cam", bpy.data.cameras.new("preview_cam"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", radius * 2.1
    cam.data.clip_start, cam.data.clip_end = radius * 0.01, radius * 10
    for o in (sun, cam):
        scene.collection.objects.link(o)
    scene.camera = cam
    sheet = Image.new("RGB", (px * 2, px * 2 + 40), (24, 26, 30))
    draw = ImageDraw.Draw(sheet)
    dims = "%.2f x %.2f x %.2f m" % tuple(hi - lo)
    draw.text((12, 12), f"{title}   {dims}", fill=(235, 235, 235), font_size=18)
    views = (("front", (0, -1, 0)), ("side", (1, 0, 0)), ("top", (0, 0, 1)), ("three-quarter", (1, -1.3, 0.8)))
    for i, (name, d) in enumerate(views):
        d = Vector(d).normalized()
        cam.location = mid + d * radius * 4
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        tmp = Path(bpy.app.tempdir) / f"view{i}.png"
        scene.render.filepath = str(tmp)
        bpy.ops.render.render(write_still=True)
        at = ((i % 2) * px, 40 + (i // 2) * px)
        sheet.paste(Image.open(tmp).convert("RGB"), at)
        draw.text((at[0] + 10, at[1] + 8), name, fill=(235, 235, 235), font_size=16)
    sheet.save(path)
    for o in (sun, cam):
        bpy.data.objects.remove(o)
    for o in hidden:
        o.hide_render = False
