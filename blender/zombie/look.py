"""Render the finished GLB in chosen states: look.render([(name, hidden, shown, pose, slit, eye, at, fov, w, h)], out)."""
import math
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import kit  # noqa: E402
import bpy
from mathutils import Euler, Vector
from PIL import Image

GLB = Path(__file__).resolve().parents[2] / "game/models/zombie/zombie.glb"
HIDDEN = r"^(Flesh_|Cap_|CapEnd_|Cavity)"
BLOCKED = re.compile("(?!)")


def load(path=GLB):
    kit.reset()
    bpy.ops.import_scene.gltf(filepath=str(path))
    for o in kit.meshes():
        if not o.data.materials:
            bpy.data.objects.remove(o)
    s = bpy.context.scene
    s.render.engine = "CYCLES"; s.cycles.samples = 20; s.cycles.use_denoising = True
    w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.16, .19, .2, 1)
    for name, kind, e, size, at, col in (("key", "AREA", 90, .8, (1.6, -2.2, 2.7), (1, .93, .82)), ("rim", "AREA", 120, .6, (-1.8, 1.8, 2.4), (.55, .9, .6)),
                                         ("fill", "AREA", 22, 2, (-2.2, -2.0, 1.0), (.6, .7, 1))):
        l = bpy.data.objects.new(name, bpy.data.lights.new(name, kind)); l.data.energy, l.data.size, l.data.color = e, size, col
        l.location = at; l.rotation_euler = (Vector((0, 0, 1.1)) - l.location).to_track_quat("-Z", "Y").to_euler(); s.collection.objects.link(l)
    c = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); c.data.clip_start = .01; s.collection.objects.link(c); s.camera = c


def shot(path, hide="", show="", pose=None, slit=0, eye=(1, 1.2, 3.6), at=(0, .88, 0), fov=32, w=500, h=700):
    rig = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
    for b in rig.pose.bones:
        b.rotation_mode = "XYZ"; b.rotation_euler = Euler([math.radians(x) for x in (pose or {}).get(b.name, (0, 0, 0))])
    for o in kit.meshes():
        o.hide_render = bool((re.search(HIDDEN, o.name) and not (show and re.search(show, o.name))) or (hide and re.search(hide, o.name)))
        if o.data.shape_keys:
            o.data.shape_keys.key_blocks["Slit"].value = slit
    s, c = bpy.context.scene, bpy.context.scene.camera
    e, a = (Vector((p[0], -p[2], p[1])) for p in (eye, at))
    c.location = e; c.rotation_euler = (a - e).to_track_quat("-Z", "Y").to_euler(); c.data.angle = math.radians(fov)
    s.render.resolution_x, s.render.resolution_y = w, h; s.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    return Image.open(path).convert("RGB")


def sheet(shots, out, columns=4):
    ims = [shot(f"/tmp/_s{i}.png", **k) for i, k in enumerate(shots)]
    w, h = max(i.width for i in ims), max(i.height for i in ims)
    rows = math.ceil(len(ims) / columns)
    S = Image.new("RGB", (w * min(columns, len(ims)), h * rows))
    for i, im in enumerate(ims):
        S.paste(im, ((i % columns) * w, (i // columns) * h))
    S.save(out)
