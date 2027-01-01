"""Breaks models on purpose and makes sure the kit notices. Run: .venv/bin/python test_kit.py"""
import random

import kit
import bpy
import bmesh


def cube(name="cube", size=1, at=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=size, location=at)
    o = bpy.context.object
    o.name = name
    o.data.materials.append(bpy.data.materials.get("m") or bpy.data.materials.new("m"))
    return o


def edit(o, fn):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    fn(bm)
    bm.to_mesh(o.data)
    bm.free()


def expect(word, **rules):
    faults = kit.check(**rules)
    assert any(word in f for f in faults), f"wanted '{word}', got {faults}"


def clean():
    cube()
    assert kit.check() == [], kit.check()


def clean_two_parts():
    cube(), cube("top", 0.5, (0, 0, 0.7))
    assert kit.check() == [], kit.check()


def hole():
    edit(cube(), lambda bm: bm.faces.remove(bm.faces[0]))
    expect("open edges")
    kit.repair(kit.meshes()[0])
    assert not any("open" in f for f in kit.check())


def flipped():
    edit(cube(), lambda bm: bm.faces[2].normal_flip())
    expect("flipped")
    kit.repair(kit.meshes()[0])
    assert not any("flipped" in f for f in kit.check())


def inside_out():
    edit(cube(), lambda bm: [f.normal_flip() for f in bm.faces])
    expect("inside out")


def floating():
    cube(), cube("handle", 0.2, (0, 0, 0.9))
    expect("handle: a part is floating")


def flicker():
    cube(), cube("panel", 0.5, (0, 0, 0.25))
    expect("flicker")


def budgets():
    o = cube()
    expect("triangles", max_tris=5)
    expect("size is", size=(2, 1, 1))
    o.scale = (2, 1, 1)
    bpy.context.view_layer.update()
    expect("scale is not applied")


def uvs():
    o = cube()
    for l in o.data.uv_layers.active.data:
        l.uv *= 3
    expect("outside")
    o.data.uv_layers.remove(o.data.uv_layers.active)
    expect("no UVs")
    kit.unwrap(o)
    assert kit.check() == [], kit.check()
    for i, l in enumerate(o.data.uv_layers.active.data):
        l.uv = ((0, 0), (1, 0), (1, 1), (0, 1))[i % 4]
    expect("overlap")


def quads():
    bpy.ops.mesh.primitive_monkey_add(size=2)
    o = bpy.context.object
    m = o.modifiers.new("v", "REMESH")
    m.mode, m.voxel_size = "VOXEL", 0.04
    kit.bake_modifiers(o)
    random.seed(0)
    kit.retopo(o, 1500)
    assert 1000 < len(o.data.polygons) < 2000
    assert all(len(p.vertices) == 4 for p in o.data.polygons)


def addons():
    kit.enable("building_tools")
    bpy.ops.btools.add_floorplan()
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    assert "FINISHED" in bpy.ops.btools.add_floors()
    bpy.ops.object.mode_set(mode="OBJECT")
    kit.enable("treegen")
    n = len(bpy.data.objects)
    bpy.ops.object.tree_gen()
    assert len(bpy.data.objects) > n


def cad():
    from build123d import Axis, Box, BuildPart, fillet
    with BuildPart() as p:
        Box(0.3, 0.2, 0.1)
        fillet(p.edges().filter_by(Axis.Z), 0.03)
    o = kit.from_cad(p.part, "plate")
    o.data.materials.append(bpy.data.materials.new("m"))
    kit.repair(o)
    kit.unwrap(o)
    assert kit.check(size=(0.3, 0.2, 0.1)) == [], kit.check(size=(0.3, 0.2, 0.1))


if __name__ == "__main__":
    bad = 0
    for t in (clean, clean_two_parts, hole, flipped, inside_out, floating, flicker, budgets, uvs, quads, addons, cad):
        kit.reset()
        try:
            t()
            print("ok  ", t.__name__)
        except Exception as e:
            bad += 1
            print("FAIL", t.__name__, repr(e))
    raise SystemExit(bad)
