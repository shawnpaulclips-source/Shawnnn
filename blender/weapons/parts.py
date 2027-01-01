"""Shape, material and texture-baking helpers for the weapon models.

Axes in Blender: +Y is forward (Godot -Z), +Z is up, origin is the middle of the main hand's grip.
Blades have their cutting edge towards -Z, which is the knuckle side of a closed fist.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import kit  # loads bpy first
import bpy
import bmesh
from mathutils import Matrix, Vector

TAU = math.tau


# ---------------------------------------------------------------- materials

# name: (base colour, second colour, metallic, roughness, worn-edge colour, edge metallic, pattern)
MATS = {
    "gunmetal": ((.025, .026, .03), (.045, .045, .05), .85, .42, (.34, .34, .36), 1, "noise"),
    "parkerized": ((.05, .053, .055), (.03, .032, .034), .6, .62, (.3, .3, .31), 1, "noise"),
    "polymer": ((.022, .022, .024), (.032, .032, .033), 0, .68, (.07, .07, .07), 0, "stipple"),
    "steel": ((.42, .42, .44), (.27, .26, .26), 1, .33, (.7, .7, .72), 1, "brushed"),
    "oldsteel": ((.2, .19, .185), (.13, .07, .035), .8, .55, (.5, .5, .5), 1, "rust"),
    "rust": ((.17, .07, .03), (.09, .045, .025), .3, .85, (.34, .3, .28), .9, "rust"),
    "brass": ((.62, .4, .13), (.45, .27, .09), 1, .33, (.8, .6, .3), 1, "noise"),
    "copper": ((.5, .2, .1), (.38, .15, .08), 1, .35, (.7, .4, .25), 1, "noise"),
    "lead": ((.14, .14, .15), (.1, .1, .11), .7, .6, (.25, .25, .26), .8, "noise"),
    "walnut": ((.16, .065, .025), (.07, .026, .01), 0, .5, (.3, .16, .08), 0, "grain"),
    "ash": ((.48, .29, .13), (.3, .16, .065), 0, .6, (.55, .38, .2), 0, "grain"),
    "redpaint": ((.38, .02, .013), (.27, .015, .01), 0, .42, (.3, .29, .29), 1, "chips"),
    "yellowpaint": ((.62, .33, .015), (.5, .25, .012), 0, .45, (.25, .25, .25), 1, "chips"),
    "orangepaint": ((.62, .13, .012), (.5, .09, .01), 0, .45, (.3, .3, .3), 1, "chips"),
    "bluepaint": ((.02, .09, .2), (.015, .06, .14), 0, .5, (.3, .3, .3), 1, "chips"),
    "rubber": ((.02, .02, .02), (.032, .03, .028), 0, .85, (.06, .06, .06), 0, "stipple"),
    "tape": ((.05, .048, .045), (.09, .085, .075), 0, .9, (.13, .12, .11), 0, "wrap"),
    "bone": ((.66, .55, .38), (.46, .2, .12), 0, .5, (.75, .68, .52), 0, "blood"),
    "flesh": ((.3, .035, .025), (.14, .01, .01), 0, .28, (.42, .1, .07), 0, "blood"),
    "deadskin": ((.27, .27, .19), (.2, .12, .11), 0, .55, (.33, .25, .2), 0, "blood"),
    "glass": ((.1, .15, .08), (.07, .11, .05), 0, .1, (.2, .25, .17), 0, "noise"),
    "cloth": ((.42, .38, .3), (.25, .2, .14), 0, .95, (.5, .46, .38), 0, "wrap"),
    "stone": ((.25, .245, .235), (.17, .17, .165), 0, .9, (.33, .32, .31), 0, "stipple"),
    "lens": ((.85, .83, .7), (.8, .78, .65), 0, .08, (.9, .9, .8), 0, "noise"),
    "redshell": ((.4, .022, .016), (.32, .018, .013), 0, .5, (.48, .1, .08), 0, "noise"),
    "black": ((.006, .006, .006), (.01, .01, .01), 0, .9, (.01, .01, .01), 0, "noise"),
}
PATTERN = {  # noise scale per axis, bump strength
    "noise": ((60, 60, 60), .05), "stipple": ((900, 900, 900), .25), "brushed": ((90, 90, 900), .06),
    "rust": ((70, 70, 70), .35), "grain": ((170, 9, 170), .12), "chips": ((45, 45, 45), .1),
    "wrap": ((60, 420, 60), .4), "blood": ((45, 45, 45), .3),
}


def material(name):
    """Worn procedural material whose colour, roughness, metal and normal can be baked."""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    base, second, metal, rough, edge_col, edge_metal, pattern = MATS[name]
    scale, bump_strength = PATTERN[pattern]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    new, link = nt.nodes.new, nt.links.new

    def math_node(op, a, b=None, clamp=True):
        n = new("ShaderNodeMath")
        n.operation, n.use_clamp = op, clamp
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                link(v, n.inputs[i])
        return n.outputs[0]

    def mix(f, a, b):
        n = new("ShaderNodeMix")
        n.data_type = "RGBA"
        link(f, n.inputs[0])
        for sock, v in ((n.inputs[6], a), (n.inputs[7], b)):
            if isinstance(v, tuple):
                sock.default_value = (*v, 1)
            else:
                link(v, sock)
        return n.outputs[2]

    def noise(s, detail=4):
        mp = new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = s
        link(new("ShaderNodeTexCoord").outputs["Object"], mp.inputs[0])
        n = new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value, n.inputs["Detail"].default_value = 1, detail
        link(mp.outputs[0], n.inputs["Vector"])
        return n.outputs[0]

    def ramp(v, lo, hi):
        n = new("ShaderNodeMapRange")
        link(v, n.inputs[0])
        n.inputs[1].default_value, n.inputs[2].default_value = lo, hi
        return n.outputs[0]

    fine, big = noise(scale), noise((28, 28, 28), 5)
    bevel = new("ShaderNodeBevel")
    bevel.samples, bevel.inputs[0].default_value = 6, .0016
    dot = new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    link(bevel.outputs[0], dot.inputs[0])
    link(new("ShaderNodeNewGeometry").outputs["Normal"], dot.inputs[1])
    edge = ramp(dot.outputs["Value"], .995, .9)
    edge = math_node("MULTIPLY", edge, ramp(big, .42, .58))
    ao = new("ShaderNodeAmbientOcclusion")
    ao.samples, ao.inputs["Distance"].default_value = 8, .02
    col = mix(ramp(fine, .38, .66), base, second)
    if pattern in ("rust", "blood"):
        col = mix(ramp(big, .5, .62), col, second)
    if pattern == "chips":
        chip = ramp(noise((130, 130, 130), 6), .66, .69)
        edge = math_node("MAXIMUM", edge, chip)
    col = mix(edge, col, edge_col)
    grime = ramp(ao.outputs["AO"], .75, .25)
    col = mix(math_node("MULTIPLY", grime, .7), col, (.012, .01, .008))
    r = math_node("ADD", rough - .12, math_node("MULTIPLY", big, .24))
    r = math_node("ADD", r, math_node("MULTIPLY", grime, .25))
    met = math_node("ADD", math_node("MULTIPLY", edge, edge_metal - metal, False), metal)
    met = math_node("MULTIPLY", met, math_node("SUBTRACT", 1, math_node("MULTIPLY", grime, .7)))
    orm = new("ShaderNodeCombineColor")
    link(ao.outputs["AO"], orm.inputs[0]); link(r, orm.inputs[1]); link(met, orm.inputs[2])
    bump = new("ShaderNodeBump")
    bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = bump_strength, .0006
    link(fine, bump.inputs["Height"]); link(bevel.outputs[0], bump.inputs["Normal"])
    e_col, e_orm, pbr = new("ShaderNodeEmission"), new("ShaderNodeEmission"), new("ShaderNodeBsdfPrincipled")
    link(col, e_col.inputs[0]); link(orm.outputs[0], e_orm.inputs[0]); link(bump.outputs[0], pbr.inputs["Normal"])
    e_col.name, e_orm.name, pbr.name = "bake_color", "bake_orm", "bake_normal"
    out = new("ShaderNodeOutputMaterial")
    out.name = "out"
    link(pbr.outputs[0], out.inputs[0])
    return m


# ---------------------------------------------------------------- shapes

def _object(bm, mat, bevel=0.0):
    me = bpy.data.meshes.new("p")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("p", me)
    bpy.context.collection.objects.link(o)
    me.materials.append(material(mat))
    if bevel:
        m = o.modifiers.new("b", "BEVEL")
        m.width, m.segments, m.limit_method, m.angle_limit = bevel, 1, "ANGLE", math.radians(35)
        kit.activate(o)
        bpy.ops.object.modifier_apply(modifier="b")
    return o


def rings(loops, mat, bevel=0.0):
    """Closed skin through a list of equally sized point loops."""
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in l] for l in loops]
    n = len(loops[0])
    for a, b in zip(vs, vs[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(vs[0][::-1])
    bm.faces.new(vs[-1])
    return _object(bm, mat, bevel)


def prof(pts, width, mat, x=0.0, bevel=.0012):
    """Side outline [(y, z), ...] given a thickness in X."""
    return rings([[(x + s * width / 2, y, z) for y, z in pts] for s in (-1, 1)], mat, bevel)


def box(at, size, mat, bevel=.001):
    (x, y, z), (w, l, h) = at, size
    return prof([(y - l / 2, z - h / 2), (y + l / 2, z - h / 2), (y + l / 2, z + h / 2), (y - l / 2, z + h / 2)],
                w, mat, x, bevel)


def _frame(d):
    d = Vector(d).normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 1e-3:
        side = Vector((1, 0, 0))
    side.normalize()
    return side, side.cross(d).normalized()


def rod(a, b, r, mat, r2=None, n=14, bevel=0.0):
    a, b = Vector(a), Vector(b)
    u, v = _frame(b - a)
    circ = lambda c, rr: [c + (u * math.cos(t * TAU / n) + v * math.sin(t * TAU / n)) * rr for t in range(n)]
    return rings([circ(a, r), circ(b, r if r2 is None else r2)], mat, bevel)


def lathe(a, direction, steps, mat, n=16):
    """Turned shape: steps are (distance, radius) along direction. Radii may step back inside for a hollow end."""
    a, d = Vector(a), Vector(direction).normalized()
    u, v = _frame(d)
    return rings([[a + d * s + (u * math.cos(t * TAU / n) + v * math.sin(t * TAU / n)) * r for t in range(n)]
                  for s, r in steps], mat)


def barrel(y0, y1, z, r, bore, mat, x=0.0, n=16):
    return lathe((x, y0, z), (0, 1, 0), [(0, r), (y1 - y0, r), (y1 - y0, bore), (y1 - y0 - .03, bore * .98)], mat, n)


def loft(stations, mat, n=14, power=2.0):
    """Handle-like shape along Y: stations are (y, z centre, width, height[, x centre])."""
    out = []
    for s in stations:
        y, z, w, h = s[:4]
        x = s[4] if len(s) > 4 else 0
        ring = []
        for t in range(n):
            c, q = math.cos(t * TAU / n), math.sin(t * TAU / n)
            ring.append((x + math.copysign(abs(c) ** (2 / power), c) * w / 2, y,
                         z + math.copysign(abs(q) ** (2 / power), q) * h / 2))
        out.append(ring)
    return rings(out, mat)


def tube(path, r, mat, n=8):
    """Round bar along a bent path; r is a number or one radius per point."""
    path = [Vector(p) for p in path]
    rr = r if isinstance(r, (list, tuple)) else [r] * len(path)
    out, side = [], None
    for i, p in enumerate(path):
        d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        if side is None:
            side = _frame(d)[0]
        side = (side - d * side.dot(d)).normalized()
        up = side.cross(d)
        out.append([p + (side * math.cos(t * TAU / n) + up * math.sin(t * TAU / n)) * rr[i] for t in range(n)])
    return rings(out, mat)


def blade(stations, mat, x=0.0):
    """Ground blade along Y: stations are (y, spine z, edge z, thickness). The edge is the lower side."""
    out = []
    for y, top, edge, t in stations:
        mid = edge + (top - edge) * .42
        out.append([(x - t / 2, y, top), (x + t / 2, y, top), (x + t / 2, y, mid), (x + .0002, y, edge),
                    (x - .0002, y, edge), (x - t / 2, y, mid)])
    return rings(out, mat)


def moved(o, matrix):
    o.data.transform(matrix)
    if matrix.determinant() < 0:
        o.data.flip_normals()
    return o


def turned(o, axis, degrees, about=(0, 0, 0)):
    t = Matrix.Translation(Vector(about))
    return moved(o, t @ Matrix.Rotation(math.radians(degrees), 4, axis) @ t.inverted())


def part(name, objs, pivot=(0, 0, 0)):
    """Join pieces into one named part that the game can move or turn around its pivot."""
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    o = objs[0]
    o.name = o.data.name = name
    o.data.transform(Matrix.Translation(-Vector(pivot)))
    o.location = pivot
    return o


def mark(name, at):
    e = bpy.data.objects.new(name, None)
    e.location = at
    bpy.context.collection.objects.link(e)
    return e


# ---------------------------------------------------------------- finishing

def finish(name, out, rules, size=1024):
    """Clean, unwrap, check, bake one texture set and export. Returns the faults."""
    objs = kit.meshes()
    for o in objs:
        kit.repair(o)
        kit.activate(o)
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38))
        if not o.data.uv_layers:
            o.data.uv_layers.new(name="UVMap")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=.004)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.update()
    faults = kit.check(objs, **{"max_materials": 9, **rules})

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 12
    scene.render.bake.margin = 6
    images = {}
    for kind, pass_type in (("color", "EMIT"), ("orm", "EMIT"), ("normal", "NORMAL")):
        img = bpy.data.images.new(f"{name}_{kind}", size, size)
        if kind != "color":
            img.colorspace_settings.name = "Non-Color"
        images[kind] = img
        for m in {m for o in objs for m in o.data.materials}:
            nt = m.node_tree
            tex = nt.nodes.get("target") or nt.nodes.new("ShaderNodeTexImage")
            tex.name, tex.image = "target", img
            nt.nodes.active = tex
            nt.links.new(nt.nodes[f"bake_{kind}"].outputs[0], nt.nodes["out"].inputs[0])
        for o in bpy.context.selected_objects:
            o.select_set(False)
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.bake(type=pass_type, use_clear=True)
        img.pack()

    final = bpy.data.materials.new(f"Weapon_{name}")
    final.use_nodes = True
    nt = final.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tex = {k: nt.nodes.new("ShaderNodeTexImage") for k in images}
    for k, n in tex.items():
        n.image = images[k]
    nt.links.new(tex["color"].outputs[0], bsdf.inputs["Base Color"])
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex["orm"].outputs[0], sep.inputs[0])
    nt.links.new(sep.outputs[1], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs[2], bsdf.inputs["Metallic"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex["normal"].outputs[0], nm.inputs["Color"])
    nt.links.new(nm.outputs[0], bsdf.inputs["Normal"])
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(final)
        for p in o.data.polygons:
            p.material_index = 0
    for o in bpy.context.scene.objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(out / f"{name}.glb"), export_format="GLB", use_selection=True,
                              export_image_format="JPEG", export_image_quality=88, export_tangents=False)
    return faults


def picture(path, px=420):
    """One three-quarter render for the contact sheet."""
    objs, scene = kit.meshes(), bpy.context.scene
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo, hi = (Vector([f(p[i] for p in pts) for i in range(3)]) for f in (min, max))
    mid, size = (lo + hi) / 2, hi - lo
    scene.cycles.samples = 16
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = px, int(px * .62)
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (.2, .215, .24, 1)
    for energy, angle, rot in ((4, .15, (.5, .5, 0)), (2.5, .4, (1.2, 1.1, 0))):
        sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
        sun.data.energy, sun.data.angle, sun.rotation_euler = energy, angle, rot
        scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    d = Vector((1, -.32, .38)).normalized()
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(size.y * 1.04, size.z * 1.75, size.x * 1.5, .01) * 1.06
    reach = size.length
    cam.data.clip_start, cam.data.clip_end = reach * .01, reach * 10
    cam.location = mid + d * reach * 3
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
