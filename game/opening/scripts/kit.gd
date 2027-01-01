class_name SetKit
extends RefCounted
## Gathers boxes and tubes into one mesh per material, so a whole building costs
## a handful of draw calls. Add shapes, then build() once.

static var _mats: Dictionary[String, ShaderMaterial] = {}

var _tools: Dictionary[Material, SurfaceTool] = {}
var _body := StaticBody3D.new()


## A surface from res://opening/textures. Same arguments give the same material.
static func surface(tex: String, tint := Color.WHITE, scale := 0.5, rough := 0.85, metal := 0.0,
		floor_dirt := 0.0, ash := 0.0, gain := 1.0) -> ShaderMaterial:
	var key := "%s %s %s %s %s %s %s %s" % [tex, tint, scale, rough, metal, floor_dirt, ash, gain]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://opening/surface.gdshader")
		var values := {"albedo_tex": load("res://opening/textures/%s.png" % tex),
			"normal_tex": load("res://opening/textures/%s_n.png" % tex), "noise_tex": ZombieModel.noise(),
			"tint": tint, "scale": scale, "rough": rough, "metal": metal, "floor_dirt": floor_dirt, "ash": ash, "gain": gain}
		for p in values:
			m.set_shader_parameter(p, values[p])
		_mats[key] = m
	return _mats[key]


static func glow(color: Color, strength := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = strength
	return m


func _tool(mat: Material) -> SurfaceTool:
	if not _tools.has(mat):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[mat] = s
	return _tools[mat]


## A box. `turn` is Euler angles in radians. Solid boxes stop the player.
func box(mat: Material, size: Vector3, at: Vector3, turn := Vector3.ZERO, solid := true, tint := Color.WHITE) -> void:
	var s := _tool(mat)
	var t := Transform3D(Basis.from_euler(turn), at)
	for axis in 3:
		for way in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = way
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := n.cross(u)
			var quad: Array[Vector3] = [n - u - v, n + u - v, n + u + v, n - u + v]
			for i: int in [0, 2, 1, 0, 3, 2]:
				s.set_normal(t.basis * n)
				s.set_color(tint)
				s.add_vertex(t * (quad[i] * size * 0.5))
	if solid:
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = size
		c.shape = b
		c.transform = t
		_body.add_child(c)


## A round bar between two points.
func tube(mat: Material, from: Vector3, to: Vector3, r0: float, r1 := -1.0, tint := Color.WHITE, seg := 10) -> void:
	if r1 < 0.0:
		r1 = r0
	var s := _tool(mat)
	var d := (to - from).normalized()
	var u := d.cross(Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.UP).normalized()
	var v := d.cross(u)
	for i in seg:
		var a := TAU * i / seg
		var b := TAU * (i + 1) / seg
		var na := u * cos(a) + v * sin(a)
		var nb := u * cos(b) + v * sin(b)
		for p: Array in [[from + na * r0, na], [to + na * r1, na], [to + nb * r1, nb], [from + na * r0, na], [to + nb * r1, nb], [from + nb * r0, nb],
				[to + nb * r1, d], [to + na * r1, d], [to, d], [from + na * r0, -d], [from + nb * r0, -d], [from, -d]]:
			s.set_normal(p[1])
			s.set_color(tint)
			s.add_vertex(p[0])


## A straight wall on the floor with holes cut in it.
## openings: [from, to, bottom, top] measured along the wall from `a`.
func wall(mat: Material, a: Vector3, b: Vector3, height: float, thick := 0.2, openings: Array = []) -> void:
	var d := (b - a).normalized()
	var yaw := atan2(-d.z, d.x)
	var x := 0.0
	var piece := func(x0: float, x1: float, y0: float, y1: float) -> void:
		if x1 - x0 > 0.01 and y1 - y0 > 0.01:
			box(mat, Vector3(x1 - x0, y1 - y0, thick), a + d * (x0 + x1) * 0.5 + Vector3(0, (y0 + y1) * 0.5, 0), Vector3(0, yaw, 0))
	for o: Array in openings:
		piece.call(x, o[0], 0.0, height)
		piece.call(o[0], o[1], 0.0, o[2])
		piece.call(o[0], o[1], o[3], height)
		x = o[1]
	piece.call(x, a.distance_to(b), 0.0, height)


func build(parent: Node3D) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for mat in _tools:
		_tools[mat].commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	var n := MeshInstance3D.new()
	n.mesh = mesh
	parent.add_child(n)
	parent.add_child(_body)
	return n
