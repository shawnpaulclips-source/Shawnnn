class_name WLBuild
extends RefCounted
## Collects boxes, tubes and sheets into a few big meshes, so a furnished house
## costs one or two draw calls. Also gathers the collision and the map the dead
## use to find their way around walls.

const LAYERS: Array[StringName] = [&"ash", &"asphalt", &"brick", &"char", &"cloth", &"concrete",
	&"floor", &"gore", &"metal", &"paint", &"plaster", &"rust", &"siding", &"tile", &"wallpaper", &"plain"]

static var _mat: ShaderMaterial

## Where local coordinates sit in the level. Set before building each piece.
var xf := Transform3D.IDENTITY
## Insides of rooms, in local space. Faces looking into one get no sunlight.
var rooms: Array[AABB] = []
## Meshes are kept apart by chunk name, so each can be culled on its own.
var chunk: StringName = &"main"
## Distance past which a chunk is not drawn. Missing means always.
var ranges: Dictionary[StringName, float] = {}
## Windows and open doors, in the level's space: {at, out, size}. Light falls in from them.
var windows: Array[Dictionary] = []
## Blocked ground, as world rectangles, for WLGuide.
var blocked: Array[Rect2] = []

var _chunks: Dictionary[StringName, Dictionary] = {}
var _shapes: Array[Dictionary] = []


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://wasteland/surfaces.gdshader")
		_mat.set_shader_parameter("surfaces", load("res://wasteland/tex/surfaces.png"))
	return _mat


func indoors(at: Vector3) -> bool:
	for r in rooms:
		if r.has_point(at):
			return true
	return false


## Treats whatever comes next as wholly inside or wholly outside.
func all_indoors(yes: bool) -> void:
	var all: Array[AABB] = []
	if yes:
		all.append(AABB(Vector3.ONE * -12, Vector3.ONE * 24))
	rooms = all


func _arrays() -> Dictionary:
	if not _chunks.has(chunk):
		_chunks[chunk] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(),
			"uv": PackedVector2Array(), "uv2": PackedVector2Array(), "s": PackedFloat32Array(), "i": PackedInt32Array()}
	return _chunks[chunk]


## One flat face. Corners go clockwise seen from the front.
func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tex: StringName, tint := Color(1, 1, 1, 0.9),
		tile := 1.6, emit := 0.0) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-9:
		n = (d - a).cross(c - a)
	n = n.normalized()
	var flat := n.abs()
	var sky := 0.0 if indoors((a + b + c + d) * 0.25 + n * 0.06) else 1.0
	var m := _arrays()
	var at: int = m.v.size()
	for p: Vector3 in [a, b, c, d]:
		var uv := Vector2(p.x, p.z) if flat.y > 0.7 else (Vector2(p.z, -p.y) if flat.x > flat.z else Vector2(p.x, -p.y))
		_vertex(m, p, n, tint, uv / tile, tex, emit, sky)
	m.i.append_array(PackedInt32Array([at, at + 1, at + 2, at, at + 2, at + 3]))


func _vertex(m: Dictionary, p: Vector3, n: Vector3, tint: Color, uv: Vector2, tex: StringName, emit: float, sky: float) -> void:
	m.v.append(xf * p)
	m.n.append(xf.basis * n)
	m.c.append(tint)
	m.uv.append(uv)
	m.uv2.append(Vector2(LAYERS.find(tex), emit))
	m.s.append(sky)
	m.s.append(leak(xf * p, xf.basis * n) if sky < 0.5 else 0.0)


## Daylight reaching a point indoors.
func leak(p: Vector3, n: Vector3) -> float:
	var sum := 0.05
	for w in windows:
		var to: Vector3 = w.at - p
		var far := to.length()
		if far > 6.5 or absf(to.y) > 2.3:
			continue
		to /= maxf(far, 0.01)
		# Strongest on the floor and the wall facing the window.
		sum += float(w.size) * maxf(0.12, n.dot(to) * 0.6 + 0.4) * maxf(0.15, to.dot(w.out)) / (1.0 + far * far * 0.55)
	return minf(sum * 1.7, 1.0)


## A box by centre and size, turned by `turn` around its centre.
func box(at: Vector3, size: Vector3, tex: StringName, tint := Color(1, 1, 1, 0.9), turn := Basis.IDENTITY,
		solid := true, tile := 1.6, emit := 0.0) -> void:
	var h := size * 0.5
	var p: Array[Vector3] = []
	for k in 8:
		p.append(at + turn * Vector3(h.x if k & 1 else -h.x, h.y if k & 2 else -h.y, h.z if k & 4 else -h.z))
	face(p[6], p[7], p[5], p[4], tex, tint, tile, emit)
	face(p[3], p[2], p[0], p[1], tex, tint, tile, emit)
	face(p[7], p[3], p[1], p[5], tex, tint, tile, emit)
	face(p[2], p[6], p[4], p[0], tex, tint, tile, emit)
	face(p[2], p[3], p[7], p[6], tex, tint, tile, emit)
	if at.y - h.y > 0.02 or at.y - h.y < -0.05:
		face(p[4], p[5], p[1], p[0], tex, tint, tile, emit)
	if solid:
		collide(at, size, turn)


## Collision only.
func collide(at: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
	_shapes.append({"at": xf * Transform3D(turn, at), "size": size})
	var w := xf * Transform3D(turn, at)
	var half := size * 0.5
	var ext := w.basis.x.abs() * half.x + w.basis.y.abs() * half.y + w.basis.z.abs() * half.z
	if w.origin.y - ext.y < 1.2 and w.origin.y + ext.y > 0.25:
		blocked.append(Rect2(w.origin.x - ext.x, w.origin.z - ext.z, ext.x * 2.0, ext.z * 2.0))


## A rounded bar through points, with a radius at each. Lumpy above zero looks burnt.
func tube(points: Array[Vector3], radii: Array[float], tex: StringName, tint := Color(1, 1, 1, 0.9),
		sides := 8, lumpy := 0.0, caps := true, emit := 0.0) -> void:
	var m := _arrays()
	var first: int = m.v.size()
	var sky := 0.0 if indoors(points[0]) else 1.0
	var side := Vector3.ZERO
	var run := 0.0
	for k in points.size():
		var along := (points[mini(k + 1, points.size() - 1)] - points[maxi(k - 1, 0)]).normalized()
		if side == Vector3.ZERO:
			side = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
		side = (side - along * side.dot(along)).normalized()
		var up := along.cross(side)
		if k > 0:
			run += points[k].distance_to(points[k - 1])
		for s in sides + 1:
			var a := TAU * s / sides
			var n := side * cos(a) + up * sin(a)
			var r := radii[k]
			if lumpy > 0.0:
				r *= 1.0 + lumpy * sin(points[k].dot(Vector3(91, 57, 73)) + (s % sides) * 2.7)
			_vertex(m, points[k] + n * r, n, tint, Vector2(a / TAU * 0.6, run * 0.9), tex, emit, sky)
	for k in points.size() - 1:
		for s in sides:
			var q := first + k * (sides + 1) + s
			m.i.append_array(PackedInt32Array([q, q + 1, q + sides + 1, q + 1, q + sides + 2, q + sides + 1]))
	if caps:
		for e: int in [0, points.size() - 1]:
			if radii[e] < 0.004:
				continue
			var out := (points[0] - points[1]).normalized() if e == 0 else (points[e] - points[e - 1]).normalized()
			var c: int = m.v.size()
			_vertex(m, points[e], out, tint, Vector2.ZERO, tex, emit, sky)
			for s in sides + 1:
				var was: Vector3 = xf.affine_inverse() * (m.v[first + e * (sides + 1) + s] as Vector3)
				_vertex(m, was, out, tint, Vector2(s * 0.1, 0.1), tex, emit, sky)
			for s in sides:
				m.i.append_array(PackedInt32Array([c, c + s + 2, c + s + 1] if e == 0 else [c, c + s + 1, c + s + 2]))


## An upright cylinder by its base.
func can(base: Vector3, radius: float, height: float, tex: StringName, tint := Color(1, 1, 1, 0.9),
		solid := true, top := -1.0, sides := 12) -> void:
	tube([base, base + Vector3(0, height, 0)], [radius, radius if top < 0.0 else top], tex, tint, sides)
	if solid:
		collide(base + Vector3(0, height * 0.5, 0), Vector3(radius * 1.7, height, radius * 1.7))


func ball(at: Vector3, radii: Vector3, tex: StringName, tint := Color(1, 1, 1, 0.9), turn := Basis.IDENTITY,
		rings := 6, sides := 9, lumpy := 0.0, emit := 0.0) -> void:
	var m := _arrays()
	var first: int = m.v.size()
	var sky := 0.0 if indoors(at) else 1.0
	for k in rings + 1:
		var v := PI * k / rings
		for s in sides + 1:
			var a := TAU * s / sides
			var u := Vector3(sin(v) * cos(a), cos(v), sin(v) * sin(a))
			var bump := 1.0 + lumpy * sin(k * 2.3 + (s % sides) * 4.1 + at.x * 9.0)
			_vertex(m, at + turn * (u * radii * bump), turn * (u / radii).normalized(), tint,
				Vector2(a * 0.3, v * 0.3), tex, emit, sky)
	for k in rings:
		for s in sides:
			var q := first + k * (sides + 1) + s
			m.i.append_array(PackedInt32Array([q, q + 1, q + sides + 1, q + 1, q + sides + 2, q + sides + 1]))


## A flat, ragged puddle or scorch lying against a surface.
func stain(at: Vector3, normal: Vector3, radius: float, tex: StringName, tint := Color(0.7, 0.7, 0.7, 0.2)) -> void:
	var side := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := normal.cross(side)
	var m := _arrays()
	var c: int = m.v.size()
	var sky := 0.0 if indoors(at + normal * 0.06) else 1.0
	at += normal * 0.006
	_vertex(m, at, normal, tint, Vector2.ZERO, tex, 0.0, sky)
	var n := 14
	for k in n + 1:
		var a := TAU * (k % n) / n
		var r := radius * (0.72 + 0.28 * sin(a * 3.0 + at.x * 7.0) * cos(a * 2.0 + at.z * 5.0) + 0.14 * sin(a * 7.0 + at.y))
		var p := side * cos(a) * r + up * sin(a) * r
		_vertex(m, at + p, normal, tint, Vector2(p.dot(side), p.dot(up)), tex, 0.0, sky)
	for k in n:
		m.i.append_array(PackedInt32Array([c, c + k + 2, c + k + 1]))


## A wall between two floor points, with openings {at, w, low, high} measured along it.
## `inner` is the texture on faces that look into a room.
func wall(a: Vector3, b: Vector3, height: float, tex: StringName, inner: StringName, openings: Array = [],
		thick := 0.14, tint := Color(1, 1, 1, 0.95), inner_tint := Color(1, 1, 1, 0.95)) -> void:
	var along := b - a
	var length := along.length()
	along /= length
	var out := along.cross(Vector3.UP)
	var t := thick * 0.5
	openings = openings.duplicate()
	openings.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.at < q.at)
	var pieces: Array[Rect2] = []
	var x := 0.0
	for o: Dictionary in openings:
		var from: float = o.at - o.w * 0.5
		if from > x:
			pieces.append(Rect2(x, 0, from - x, height))
		if o.low > 0.0:
			pieces.append(Rect2(from, 0, o.w, o.low))
		if o.high < height:
			pieces.append(Rect2(from, o.high, o.w, height - o.high))
		x = from + o.w
	if x < length:
		pieces.append(Rect2(x, 0, length - x, height))
	for r in pieces:
		var p0 := a + along * r.position.x + Vector3.UP * r.position.y
		var p1 := a + along * r.end.x + Vector3.UP * r.position.y
		var up := Vector3.UP * r.size.y
		var mid := (p0 + p1 + up) * 0.5
		for s: float in [1.0, -1.0]:
			var o := out * t * s
			var inside := indoors(mid + out * (t + 0.06) * s)
			var use := inner if inside else tex
			var col := inner_tint if inside else tint
			# Indoor walls are cut finer, so light can fall across them.
			var cols := maxi(1, roundi(r.size.x / 1.1)) if inside else 1
			var rows := maxi(1, roundi(r.size.y / 1.0)) if inside else 1
			for cx in cols:
				for cy in rows:
					var u0 := p0 + along * r.size.x * cx / cols + up * cy / rows + o
					var u1 := p0 + along * r.size.x * (cx + 1) / cols + up * cy / rows + o
					var v := up / rows
					if s > 0.0:
						face(u0 + v, u1 + v, u1, u0, use, col)
					else:
						face(u1 + v, u0 + v, u0, u1, use, col)
		# Edges of doors and windows.
		face(p1 + up + out * t, p1 + up - out * t, p1 - out * t, p1 + out * t, tex, tint)
		face(p0 + up - out * t, p0 + up + out * t, p0 + out * t, p0 - out * t, tex, tint)
		face(p0 + up - out * t, p1 + up - out * t, p1 + up + out * t, p0 + up + out * t, tex, tint)
		if r.position.y > 0.0:
			face(p0 + out * t, p1 + out * t, p1 - out * t, p0 - out * t, tex, tint)
		var basis := Basis(along, Vector3.UP, out * -1.0) if along.cross(Vector3.UP).dot(out * -1.0) > 0.0 else Basis(along, Vector3.UP, out)
		collide(mid, Vector3(r.size.x, r.size.y, thick), basis.orthonormalized())


## A floor or ceiling with rectangular holes. `top` is its upper surface.
func slab(rect: Rect2, top: float, thick: float, tex: StringName, holes: Array[Rect2] = [], tint := Color(1, 1, 1, 0.95),
		tile := 1.6, under: StringName = &"", step := 0.0) -> void:
	var parts: Array[Rect2] = [rect]
	for h in holes:
		var next: Array[Rect2] = []
		for p in parts:
			if not p.intersects(h):
				next.append(p)
				continue
			var i := p.intersection(h)
			next.append(Rect2(p.position, Vector2(p.size.x, i.position.y - p.position.y)))
			next.append(Rect2(p.position.x, i.end.y, p.size.x, p.end.y - i.end.y))
			next.append(Rect2(p.position.x, i.position.y, i.position.x - p.position.x, i.size.y))
			next.append(Rect2(i.end.x, i.position.y, p.end.x - i.end.x, i.size.y))
		parts = next.filter(func(r: Rect2) -> bool: return r.size.x > 0.001 and r.size.y > 0.001)
	for p in parts:
		var cols := 1 if step <= 0.0 else maxi(1, ceili(p.size.x / step))
		var rows := 1 if step <= 0.0 else maxi(1, ceili(p.size.y / step))
		for cx in cols:
			for cz in rows:
				var q := Rect2(p.position + Vector2(p.size.x * cx / cols, p.size.y * cz / rows), p.size / Vector2(cols, rows))
				var a := Vector3(q.position.x, top, q.position.y)
				var b := Vector3(q.end.x, top, q.position.y)
				var c := Vector3(q.end.x, top, q.end.y)
				var d := Vector3(q.position.x, top, q.end.y)
				face(a, b, c, d, tex, tint, tile)
				if under != &"":
					var down := Vector3(0, -thick, 0)
					face(d + down, c + down, b + down, a + down, under, tint, tile)
		_shapes.append({"at": xf * Transform3D(Basis.IDENTITY, Vector3(p.get_center().x, top - thick * 0.5, p.get_center().y)),
			"size": Vector3(p.size.x, thick, p.size.y)})


## Steps you can walk: boxes to look at, one smooth ramp underfoot.
func stairs(from: Vector3, to: Vector3, width: float, tex: StringName, tint := Color(1, 1, 1, 0.9)) -> void:
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	var n := maxi(2, roundi(absf(to.y - from.y) / 0.19))
	var dir := flat.normalized()
	var side := dir.cross(Vector3.UP)
	var deep := flat.length() / n
	for k in n:
		var at := from + dir * deep * (k + 0.5)
		at.y = lerpf(from.y, to.y, float(k + 1) / n if to.y > from.y else float(k) / n)
		box(at - Vector3(0, 0.03, 0), Vector3(width, 0.06, deep + 0.03), tex, tint, Basis(side, Vector3.UP, -dir), false)
		box(at - Vector3(0, 0.1, 0) - dir * deep * 0.5 * signf(to.y - from.y), Vector3(width, 0.2, 0.02), tex,
			tint.darkened(0.3), Basis(side, Vector3.UP, -dir), false)
	var slope := (to - from).normalized()
	var up := side.cross(slope)
	_shapes.append({"at": xf * Transform3D(Basis(side, up, -slope).orthonormalized(), (from + to) * 0.5 - up * 0.06),
		"size": Vector3(width, 0.12, from.distance_to(to) + 0.1)})


## Puts everything built so far into the level.
func finish(into: Node3D) -> void:
	for name: StringName in _chunks:
		var m := _chunks[name]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = m.v
		a[Mesh.ARRAY_NORMAL] = m.n
		a[Mesh.ARRAY_COLOR] = m.c
		a[Mesh.ARRAY_TEX_UV] = m.uv
		a[Mesh.ARRAY_TEX_UV2] = m.uv2
		a[Mesh.ARRAY_CUSTOM0] = m.s
		a[Mesh.ARRAY_INDEX] = m.i
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {},
			Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		var node := MeshInstance3D.new()
		node.name = String(name).validate_node_name()
		node.mesh = mesh
		node.material_override = material()
		if ranges.has(name):
			# The range is measured from the node, so put the node in the middle.
			node.visibility_range_end = ranges[name] + mesh.get_aabb().size.length() * 0.5
			node.visibility_range_end_margin = 1.0
		into.add_child(node)
	_chunks.clear()
	if _shapes.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "Solid"
	for s in _shapes:
		var c := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = s.size
		c.shape = shape
		c.transform = (s.at as Transform3D).orthonormalized()
		body.add_child(c)
	_shapes.clear()
	into.add_child(body)


## Triangles built so far, for keeping to the budget.
func triangles() -> int:
	var n := 0
	for name: StringName in _chunks:
		n += _chunks[name].i.size() / 3
	return n
