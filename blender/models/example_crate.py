import bpy

RULES = dict(max_tris=2000, size=(0.6, 0.4, 0.4))


def box(name, size, at, bevel, material):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at)
    o = bpy.context.object
    o.name, o.scale = name, size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    m = o.modifiers.new("bevel", "BEVEL")
    m.width, m.segments = bevel, 2
    o.data.materials.append(material)
    return o


def paint(name, colour, metal, rough):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    s = m.node_tree.nodes["Principled BSDF"].inputs
    s["Base Color"].default_value = (*colour, 1)
    s["Metallic"].default_value, s["Roughness"].default_value = metal, rough
    return m


def build():
    body = paint("olive", (0.13, 0.16, 0.07), 0.0, 0.7)
    steel = paint("steel", (0.35, 0.35, 0.37), 1.0, 0.4)
    box("body", (0.57, 0.37, 0.38), (0, 0, 0.2), 0.012, body)
    for x in (-0.2, 0.2):
        box(f"strap{x}", (0.05, 0.4, 0.4), (x, 0, 0.2), 0.006, steel)
    for x in (-0.29, 0.29):
        box(f"handle{x}", (0.02, 0.16, 0.03), (x, 0, 0.27), 0.006, steel)
