"""Unwrap the insides, paint, and write the GLB files and the parts list."""
import json
import math
import time

import bpy
import numpy as np

import anim
import make as b
import kit
import paint


def pack(objs, names):
    """Unwrap every rigid inside piece into the free half of the inside texture, all at the same detail."""
    u0, v0, u1, v1 = paint.TILES["free"]
    items = []
    for n in names:
        o = objs[n]
        kit.activate(o)
        bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(70), island_margin=0.012, scale_to_bounds=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        uv = np.empty(len(o.data.loops) * 2, np.float32); o.data.uv_layers[0].data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
        uv -= uv.min(0); uv /= uv.max()
        area = sum(p.area for p in o.data.polygons)
        want = math.sqrt(area) * (1.25 if n.startswith("Organ") else .8 if "Artery" in n else 1.0)
        items.append([n, uv, want, uv.max(0)])
    items.sort(key=lambda i: -i[2] * i[3][1])
    lo, hi = 0.01, 5.0
    for _ in range(40):
        k = (lo + hi) / 2; x = y = row = 0; ok, spots = True, {}
        for n, uv, want, ext in items:
            w, h = want * k * ext[0] + .004, want * k * ext[1] + .004
            if x + w > u1 - u0:
                x, y, row = 0, y + row, 0
            spots[n] = (x, y); x += w; row = max(row, h)
            ok &= w <= u1 - u0 and y + row <= v1 - v0
        lo, hi = (k, hi) if ok else (lo, k)
        if ok:
            good = (k, spots)
    k, spots = good
    for n, uv, want, ext in items:
        objs[n].data.uv_layers[0].data.foreach_set("uv", (uv * want * k + spots[n] + [u0 + .002, v0 + .002]).astype(np.float32).ravel())


def material(name, maps, folder, shrink=1):
    if shrink > 1:
        maps = {k: m.resize((max(m.width // shrink, 128),) * 2) for k, m in maps.items()}
    m = bpy.data.materials.new(name); m.use_nodes = True
    m.use_backface_culling = True
    t, s = m.node_tree, m.node_tree.nodes["Principled BSDF"]

    def tex(key, linear):
        path = folder / f"{name}_{key}.jpg"
        maps[key].save(path, quality=94 if key == 'normal' else 90)
        n = t.nodes.new("ShaderNodeTexImage"); n.image = bpy.data.images.load(str(path))
        if linear:
            n.image.colorspace_settings.name = "Non-Color"
        return n
    t.links.new(tex("color", False).outputs[0], s.inputs["Base Color"])
    nm = t.nodes.new("ShaderNodeNormalMap"); t.links.new(tex("normal", True).outputs[0], nm.inputs["Color"]); t.links.new(nm.outputs[0], s.inputs["Normal"])
    sep = t.nodes.new("ShaderNodeSeparateColor"); t.links.new(tex("orm", True).outputs[0], sep.inputs[0])
    t.links.new(sep.outputs["Green"], s.inputs["Roughness"]); t.links.new(sep.outputs["Blue"], s.inputs["Metallic"])
    t.links.new(tex("glow", False).outputs[0], s.inputs["Emission Color"]); s.inputs["Emission Strength"].default_value = 1.0
    return m


def export(path, objs, moves=False):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_apply=False, export_image_format="AUTO",
                              export_morph_normal=False, export_def_bones=False, export_all_influences=False, export_animations=moves,
                              export_animation_mode="ACTIONS", export_morph_animation=False, export_optimize_animation_size=True,
                              export_optimize_animation_keep_anim_armature=False, export_force_sampling=True)


def run(g, out, quick=False):
    t0 = time.time()
    size = 1024 if quick else 2048
    objs, rig = g["objs"], g["rig"]
    print("unwrap"); pack(objs, g["unwrapped"])
    g["unwrapped_uv"] = {}
    for n in g["unwrapped"]:
        me = objs[n].data; me.calc_loop_triangles()
        uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers[0].data.foreach_get("uv", uv)
        loops = np.array([t.loops[:] for t in me.loop_triangles])
        v, _ = g["inside"][n]
        g["unwrapped_uv"][n] = (v, np.array([t.vertices[:] for t in me.loop_triangles]), uv.reshape(-1, 2)[loops])
    out.mkdir(parents=True, exist_ok=True)
    tex = b.HERE / "out"; tex.mkdir(exist_ok=True)
    print(f"paint skin {time.time() - t0:.0f}s")
    a = paint.Canvas(size); paint.skin(a, g, b.hem, b.waist, b.legs); skin = a.finish()
    print(f"paint insides {time.time() - t0:.0f}s")
    c = paint.Canvas(size); paint.inside(c, g); ins = c.finish()
    for m in (skin, ins):
        m["orm"] = m["orm"].resize((size // 2,) * 2); m["glow"] = m["glow"].resize((size // 4,) * 2)
    ms, mi = material("Zombie_Skin", skin, tex), material("Zombie_Inside", ins, tex)
    for n, o in objs.items():
        o.data.materials.append(ms if n.startswith("Part_") else mi)
    print(f"export {time.time() - t0:.0f}s")
    clips = {n: {k: v for k, v in f.items() if k[0] != "_"} for n, f in anim.make(rig).items()}
    export(out / "zombie.glb", [rig, *objs.values()], moves=True)

    # Distance versions: one mesh, one material.
    B, w_src = g["B"], g["whole"]
    add = []
    for k in (1, 2, 3, 4):
        q = B["faces"][B["group"] == k]; fu = B["uvs"][B["face_uvs"][B["group"] == k]]
        s = b.Surf(B["verts"].astype(float), np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]), np.concatenate([fu[:, [0, 1, 2]], fu[:, [0, 2, 3]]]))
        s = s.sub(np.ones(len(s.f), bool)); s.a["w"] = np.zeros((len(s.v), len(g["bones"]))); s.a["w"][:, g["bones"].index("Head" if k < 4 else "Jaw")] = 1
        add.append(s)
    full = b.merge([w_src, *add])
    for level, tris in ((1, 5500), (2, 1800)):
        s = b.decimate(full, tris, np.clip(.3 + .7 * (full.v[:, 1] > 1.5), 0, 1))
        from scipy.spatial import cKDTree
        d, i = cKDTree(full.v).query(s.v, k=3); wt = 1 / (d + 1e-5); wt /= wt.sum(1, keepdims=True)
        o = b.to_object(f"Zombie_LOD{level}", s); o.data.materials.append(material(f"Zombie_Skin_LOD{level}", skin, tex, 2 ** level))
        b.skin_to(o, rig, (full.a["w"][i] * wt[..., None]).sum(1), g["bones"])
        export(out / f"zombie_lod{level}.glb", [rig, o])
        bpy.data.objects.remove(o)
    tri = {n: sum(len(p.vertices) - 2 for p in o.data.polygons) for n, o in objs.items()}
    parents = {f"Part_{k}": f"Part_{v}" for k, v in g["parent_part"].items()}
    (out / "parts.json").write_text(json.dumps({"comes_off": parents, "panel_in": {"Part_Chest": "Part_Torso", "Part_Belly": "Part_Torso", "Part_Scalp": "Part_Head"}, "clips": clips, "triangles": tri}, indent=1))
    bpy.ops.wm.save_as_mainfile(filepath=str(tex / "zombie.blend"))
    grp = {}
    for n, x in tri.items():
        grp[n.split("_")[0]] = grp.get(n.split("_")[0], 0) + x
    print(grp, sum(tri.values()), f"{time.time() - t0:.0f}s")
