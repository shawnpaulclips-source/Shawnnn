class_name WLHouse
extends RefCounted
## One building: its shell, and helpers that put doors, drawers, loot and people
## in it using the building's own coordinates. The front door faces local +Z,
## and the inside runs toward -Z.

const DOOR := Color(0.62, 0.5, 0.42, 0.7)

var level: WLLevel
var b: WLBuild
var base: Transform3D
var id: StringName


func _init(into: WLLevel, title: StringName, at: Vector3, yaw: float) -> void:
	level = into
	b = into.b
	id = title
	base = Transform3D(Basis(Vector3.UP, yaw), at)
	use(&"out")


## Which mesh the next pieces go into. Furniture is only drawn from nearby.
func use(part: StringName) -> void:
	b.xf = base
	b.chunk = StringName("%s_%s" % [id, part])
	if part == &"in":
		b.ranges[b.chunk] = 26.0


func at(p: Vector3, yaw := 0.0) -> Transform3D:
	return base * Transform3D(Basis(Vector3.UP, yaw), p)


func room(from: Vector3, size: Vector3) -> void:
	var box := AABB(from, size)
	b.rooms.append(box)
	level.insides.append(base * box)


func light_from(p: Vector3, out: Vector3, strength := 0.9) -> void:
	b.windows.append({"at": base * p, "out": base.basis * out, "size": strength})


## Hinge at `p`. The door covers `w` metres along local +X of its yaw.
func door(p: Vector3, yaw := 0.0, w := 0.9, swing := 1.0, tex: StringName = &"siding", tint := DOOR, locked := "") -> WLOpenable:
	var d := WLOpenable.make(level, at(p, yaw), WLOpenable.Kind.HINGE, Vector3(w, 2.04, 0.045), 1.85, tex, tint, swing)
	d.locked = locked
	level.guide.doors.append(d)
	return d


## A cupboard door over a space that can hold things.
func cupboard(p: Vector3, yaw: float, w: float, h: float, loot: Array = [], tint := DOOR, deep := 0.25) -> WLOpenable:
	var d := WLOpenable.make(level, at(p + Basis(Vector3.UP, yaw) * Vector3(-w * 0.5, 0, 0), yaw), WLOpenable.Kind.HINGE,
		Vector3(w, h, 0.02), 1.9, &"siding", tint, -1.0)
	for k in loot.size():
		if loot[k]:
			d.put(loot[k], Vector3(w * (k + 1.0) / (loot.size() + 1.0), loot[k].size.y * 0.5 + 0.03, -deep * 0.55))
	return d


func drawer(p: Vector3, yaw: float, w: float, h: float, loot: Array = [], tint := DOOR, deep := 0.34) -> WLOpenable:
	var d := WLOpenable.make(level, at(p, yaw), WLOpenable.Kind.DRAWER, Vector3(w, h, 0.02), deep, &"siding", tint)
	for k in loot.size():
		if loot[k]:
			d.put(loot[k], Vector3(w * ((k + 1.0) / (loot.size() + 1.0) - 0.5), -h * 0.5 + 0.03 + loot[k].size.y * 0.5, -deep * 0.55), true)
	return d


## Hanging cabinet with a door each.
func wall_cabinet(p: Vector3, yaw: float, loot: Array = [], w := 0.5) -> WLOpenable:
	WLFurniture.place(b, p, yaw, func() -> void:
		for x: float in [-1.0, 1.0]:
			b.box(Vector3(x * (w * 0.5 - 0.01), 0.32, 0), Vector3(0.02, 0.64, 0.3), &"siding", DOOR.darkened(0.2), Basis.IDENTITY, false)
		for y: float in [0.01, 0.32, 0.63]:
			b.box(Vector3(0, y, 0), Vector3(w, 0.02, 0.3), &"siding", DOOR.darkened(0.2), Basis.IDENTITY, false)
		b.box(Vector3(0, 0.32, -0.145), Vector3(w, 0.64, 0.01), &"siding", DOOR.darkened(0.45), Basis.IDENTITY, false))
	return cupboard(p + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.16), yaw, w, 0.64, loot)


## Chest of drawers. `loot` is one list per drawer.
func dresser(p: Vector3, yaw: float, loot: Array, w := 0.8, n := 3, h := 0.85) -> Array[WLOpenable]:
	WLFurniture.place(b, p, yaw, func() -> void:
		b.collide(Vector3(0, h * 0.5, 0), Vector3(w, h, 0.42))
		b.box(Vector3(0, h - 0.015, 0), Vector3(w + 0.04, 0.03, 0.46), &"floor", WLFurniture.DARK, Basis.IDENTITY, false)
		b.box(Vector3(0, h * 0.5, -0.21), Vector3(w, h, 0.01), &"floor", WLFurniture.DARK, Basis.IDENTITY, false)
		for x: float in [-1.0, 1.0]:
			b.box(Vector3(x * (w * 0.5 - 0.01), h * 0.5, 0), Vector3(0.02, h, 0.42), &"floor", WLFurniture.DARK, Basis.IDENTITY, false))
	var out: Array[WLOpenable] = []
	var turn := Basis(Vector3.UP, yaw)
	for k in n:
		var tall := (h - 0.08) / n
		out.append(drawer(p + turn * Vector3(0, 0.05 + tall * (k + 0.5), 0.21), yaw, w - 0.05, tall - 0.015,
			loot[k] if k < loot.size() else [], WLFurniture.DARK.lightened(0.15)))
	return out


func fridge(p: Vector3, yaw: float, loot: Array = []) -> WLOpenable:
	WLFurniture.place(b, p, yaw, func() -> void:
		b.collide(Vector3(0, 0.85, 0), Vector3(0.66, 1.7, 0.6))
		for x: float in [-1.0, 1.0]:
			b.box(Vector3(x * 0.32, 0.85, 0), Vector3(0.03, 1.7, 0.6), &"plaster", Color(1.35, 1.35, 1.3, 0.35), Basis.IDENTITY, false)
		b.box(Vector3(0, 0.85, -0.29), Vector3(0.66, 1.7, 0.03), &"plaster", Color(1.35, 1.35, 1.3, 0.35), Basis.IDENTITY, false)
		for y: float in [0.03, 0.45, 0.8, 1.15, 1.69]:
			b.box(Vector3(0, y, 0), Vector3(0.64, 0.02, 0.56), &"tile", Color(0.8, 0.8, 0.7, 0.4), Basis.IDENTITY, false)
		b.stain(Vector3(0, 0.47, 0.05), Vector3.UP, 0.2, &"gore", Color(0.5, 0.7, 0.3, 0.1)))
	var turn := Basis(Vector3.UP, yaw)
	var d := WLOpenable.make(level, at(p + turn * Vector3(-0.33, 0.02, 0.32), yaw), WLOpenable.Kind.HINGE, Vector3(0.66, 1.48, 0.06), 1.9,
		&"plaster", Color(1.35, 1.35, 1.3, 0.35), -1.0)
	for k in loot.size():
		if loot[k]:
			d.put(loot[k], Vector3(0.16 + 0.17 * (k % 3), (0.46 if k < 3 else 0.81) + loot[k].size.y * 0.5 - 0.02, -0.25))
	d.opened.connect(func() -> void: flies(d, Vector3(0.33, 0.9, 0.1)), CONNECT_ONE_SHOT)
	return d


## Food that has sat for days.
func flies(parent: Node3D, where: Vector3, always := false) -> void:
	var p := CPUParticles3D.new()
	p.amount = 14
	p.lifetime = 2.2
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.28
	p.gravity = Vector3.ZERO
	p.spread = 180.0
	p.initial_velocity_min = 0.25
	p.initial_velocity_max = 0.7
	p.orbit_velocity_min = 0.1
	p.visibility_range_end = 9.0
	var dot := QuadMesh.new()
	dot.size = Vector2(0.007, 0.005)
	var m := Props._mat(Color(0.02, 0.02, 0.02))
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot.material = m
	p.mesh = dot
	p.position = where
	parent.add_child(p)
	WLSounds.at(&"flies_loop", p, -4.0, 6.0)
	if not always:
		Sfx.play(&"organ_squish", parent.global_position, -8.0)


func bed(p: Vector3, yaw: float, hidden: Array = [], w := 1.4) -> WLOpenable:
	WLFurniture.bed(b, p, yaw, w, hidden.is_empty())
	if hidden.is_empty():
		return null
	var turn := Basis(Vector3.UP, yaw)
	# Hinged along the wall side: lift the near edge.
	var d := WLOpenable.make(level, at(p + turn * Vector3(-w * 0.5 + 0.03, 0.36, 0), yaw + PI / 2), WLOpenable.Kind.LID,
		Vector3(1.88, 0.2, w - 0.06), 1.1, &"cloth", Color(0.75, 0.7, 0.62, 0.95))
	for k in hidden.size():
		d.put(hidden[k], Vector3(0.3 * k - 0.15, -0.08, w * 0.45))
	return d


func loot(item: Node3D, p: Vector3, yaw := 0.0) -> Node3D:
	return level.loose(item, base * p, base.basis.get_euler().y + yaw)


func weapon(name: String, p: Vector3, yaw := 0.0) -> Node3D:
	return loot(WLLevel._try_make("weapons/" + name), p, yaw)


func body(p: Vector3, yaw: float, pose: StringName, kind: StringName = &"burnt", seed_by := 0) -> void:
	WLBodies.add(b, p, yaw, pose, kind, seed_by)


func dead(p: Vector3, yaw := 0.0, job: StringName = &"", tint := Color.WHITE, near := 12.0, more := {}) -> Dictionary:
	return level.dead(base * p, base.basis.get_euler().y + yaw, job, tint, near, more)


func words(text: String, p: Vector3, yaw: float, points: int, color: Color) -> Label3D:
	return level.sign_text(text, base * p, base.basis.get_euler().y + yaw, points, color)


func window(along: float, w := 1.1, low := 0.95, high := 2.05) -> Dictionary:
	return {"at": along, "w": w, "low": low, "high": high}


## Frame, cross bars, and what is left of the glass. `boards` are nailed over it.
func dress_window(mid: Vector3, yaw: float, w := 1.1, h := 1.1, boards := 0, tint := Color(0.8, 0.76, 0.7, 0.8)) -> void:
	var was := b.xf
	b.xf = base * Transform3D(Basis(Vector3.UP, yaw), mid)
	for y: float in [-1.0, 1.0]:
		b.box(Vector3(0, y * h * 0.5, 0), Vector3(w + 0.12, 0.07, 0.2), &"siding", tint, Basis.IDENTITY, false)
	for x: float in [-1.0, 1.0]:
		b.box(Vector3(x * w * 0.5, 0, 0), Vector3(0.07, h + 0.07, 0.2), &"siding", tint, Basis.IDENTITY, false)
	b.box(Vector3(0, 0.02, 0), Vector3(w, 0.03, 0.04), &"siding", tint, Basis.IDENTITY, false)
	b.box(Vector3.ZERO, Vector3(0.03, h, 0.04), &"siding", tint, Basis.IDENTITY, false)
	# Nobody climbs through these.
	b.collide(Vector3.ZERO, Vector3(w, h, 0.06))
	var pane := Color(0.35, 0.42, 0.4, 0.04)
	for s: Array in [[Vector3(-.5, -.5, 0), Vector3(-.5, -.1, 0), Vector3(-.3, -.5, 0)], [Vector3(.5, .5, 0), Vector3(.5, .1, 0), Vector3(.36, .5, 0)],
			[Vector3(.5, -.5, 0), Vector3(.2, -.5, 0), Vector3(.5, -.36, 0)]]:
		var q: Array[Vector3] = []
		for v: Vector3 in s:
			q.append(v * Vector3(w, h, 1))
		b.face(q[0], q[1], q[2], q[2], &"plain", pane)
		b.face(q[0], q[2], q[1], q[1], &"plain", pane)
	for k in boards:
		b.box(Vector3(sin(k * 4.0) * 0.05, h * ((k + 0.5) / boards - 0.5), 0.11), Vector3(w + 0.35, 0.15, 0.025), &"siding",
			Color(0.75, 0.62, 0.5, 0.95).darkened(fmod(k * 0.3, 0.25)), Basis(Vector3.BACK, sin(k * 2.3) * 0.12), false)
	b.xf = was


## Four rooms: living room left, kitchen right, bedroom and bathroom behind.
## `stairs`: 0 none, 1 up to an attic, -1 down to a cellar.
func cottage(outer: StringName, outer_tint: Color, inner: StringName, inner_tint: Color, stairs := 0, boards := 0, broken := false,
		holes: Array[Rect2] = [], lock := "") -> Dictionary:
	const H := 2.6
	room(Vector3(-5, -0.05, -9), Vector3(10, H + 0.05, 9))
	if stairs > 0:
		room(Vector3(-5, H + 0.1, -9), Vector3(10, 2.3, 9))
	if stairs < 0 or not holes.is_empty():
		room(Vector3(-5, -2.65, -9), Vector3(10, 2.55, 9))
	var bright := 0.9 if boards == 0 else 0.35
	for w: Array in [[Vector3(-3.3, 1.5, 0), Vector3.BACK], [Vector3(3.0, 1.5, 0), Vector3.BACK], [Vector3(5, 1.5, -2.5), Vector3.RIGHT],
			[Vector3(-5, 1.5, -7), Vector3.LEFT], [Vector3(-2.4, 1.5, -9), Vector3.FORWARD]] + ([[Vector3(-5, 1.5, -2.6), Vector3.LEFT]] if stairs == 0 else []):
		light_from(w[0], w[1], bright)
	light_from(Vector3(5, 1.7, -7.2), Vector3.RIGHT, bright * 0.5)
	if stairs > 0:
		light_from(Vector3(5, H + 1.2, -4.5), Vector3.RIGHT, 0.7)
	use(&"out")
	var wall_at := func(a: Vector3, c: Vector3, o: Array) -> void:
		b.wall(a, c, H + (0.12 if stairs <= 0 else 0.15), outer, inner, o, 0.16, outer_tint, inner_tint)
	wall_at.call(Vector3(-5, 0, 0), Vector3(5, 0, 0), [window(1.7), {"at": 4.4, "w": 0.94, "low": 0.0, "high": 2.06}, window(8.0)])
	wall_at.call(Vector3(5, 0, 0), Vector3(5, 0, -9), [window(2.5), window(7.2, 0.6, 1.4, 2.0)])
	wall_at.call(Vector3(5, 0, -9), Vector3(-5, 0, -9), [window(2.4, 0.9, 0.0, 2.06) if broken else window(7.4)])
	wall_at.call(Vector3(-5, 0, -9), Vector3(-5, 0, 0), [window(2.0)] if stairs != 0 else [window(2.0), window(6.4)])
	var inside := func(a: Vector3, c: Vector3, o: Array) -> void:
		b.wall(a, c, H, inner, inner, o, 0.1, inner_tint, inner_tint)
	inside.call(Vector3(-5, 0, -5), Vector3(5, 0, -5), [{"at": 2.2, "w": 0.9, "low": 0.0, "high": 2.05}, {"at": 7.4, "w": 0.84, "low": 0.0, "high": 2.05}])
	inside.call(Vector3(1, 0, -5), Vector3(1, 0, 0), [{"at": 2.6, "w": 1.4, "low": 0.0, "high": 2.2}])
	inside.call(Vector3(0.6, 0, -9), Vector3(0.6, 0, -5), [])
	dress_window(Vector3(-3.3, 1.5, 0), 0, 1.1, 1.1, boards)
	dress_window(Vector3(3.0, 1.5, 0), 0, 1.1, 1.1, boards)
	dress_window(Vector3(5, 1.5, -2.5), PI / 2, 1.1, 1.1, boards)
	dress_window(Vector3(5, 1.7, -7.2), PI / 2, 0.6, 0.6, boards / 2)
	if not broken:
		dress_window(Vector3(-2.4, 1.5, -9), PI, 1.1, 1.1, boards)
	dress_window(Vector3(-5, 1.5, -7), -PI / 2, 1.1, 1.1, boards)
	if stairs == 0:
		dress_window(Vector3(-5, 1.5, -2.6), -PI / 2, 1.1, 1.1, boards)

	# Floors. The bathroom and kitchen are tiled.
	var gaps := holes.duplicate()
	if stairs < 0:
		gaps.append(Rect2(-4.95, -4.75, 1.0, 3.5))
	b.slab(Rect2(-5, -9, 5.6, 9), 0.0, 0.14, &"floor", gaps, Color(1, 1, 1, 0.6), 1.6, &"floor" if stairs < 0 or not holes.is_empty() else &"", 1.5)
	b.slab(Rect2(0.6, -9, 4.4, 9), 0.0, 0.14, &"tile", gaps, Color(0.8, 0.78, 0.7, 0.35), 1.2, &"floor" if stairs < 0 or not holes.is_empty() else &"", 1.5)
	var up: Array[Rect2] = []
	if stairs > 0:
		up.append(Rect2(-4.95, -4.7, 1.0, 3.3))
	var ceiling := Color(0.85, 0.83, 0.78, 0.95)
	b.slab(Rect2(-5, -9, 10, 9), H + 0.12, 0.12, &"floor", up, Color(0.7, 0.65, 0.6, 0.9), 1.6, &"plaster", 1.5)
	if stairs > 0:
		b.stairs(Vector3(-4.45, 0, -0.9), Vector3(-4.45, H + 0.12, -4.6), 0.92, &"floor", WLFurniture.WOOD)
		b.tube([Vector3(-3.95, 1.0, -1.1), Vector3(-3.95, H + 1.0, -4.5)], [0.025, 0.025], &"floor", WLFurniture.DARK, 6)
		for k in 6:
			b.can(Vector3(-3.95, k * 0.52, -1.2 - k * 0.66), 0.014, 1.0, &"floor", WLFurniture.DARK, false, -1.0, 5)
		b.collide(Vector3(-3.93, H + 0.55, -3.0), Vector3(0.05, 0.95, 3.3))
	if stairs < 0:
		b.stairs(Vector3(-4.45, 0, -1.15), Vector3(-4.45, -2.5, -4.75), 0.92, &"floor", WLFurniture.WOOD)
		b.collide(Vector3(-3.93, 0.5, -3.0), Vector3(0.05, 1.0, 3.4))
		b.tube([Vector3(-3.93, 0.95, -1.3), Vector3(-3.93, 0.95, -4.7)], [0.025, 0.025], &"floor", WLFurniture.DARK, 6)
		for k in 6:
			b.can(Vector3(-3.93, 0, -1.35 - k * 0.66), 0.014, 0.95, &"floor", WLFurniture.DARK, false, -1.0, 5)
	# Front step and porch roof.
	for x: float in [-1.7, 0.5]:
		b.can(Vector3(x, 0, 1.25), 0.06, 2.35, &"siding", outer_tint, true, -1.0, 7)
	b.box(Vector3(-0.6, 2.42, 0.72), Vector3(2.6, 0.08, 1.5), &"siding", outer_tint.darkened(0.3), Basis(Vector3.RIGHT, 0.1), false)
	b.box(Vector3(-0.6, 0.012, 0.7), Vector3(0.9, 0.02, 0.5), &"cloth", Color(0.35, 0.28, 0.22, 1.0), Basis.IDENTITY, false)
	gable(H + 0.12, 2.2, outer, outer_tint, stairs > 0)
	return {
		"front": door(Vector3(-1.05, 0, 0), 0.0, 0.9, 1.0, &"siding", Color(0.42, 0.2, 0.15, 0.6), lock),
		"bedroom": door(Vector3(-3.25, 0, -5), 0.0, 0.88, 1.0),
		"bath": door(Vector3(1.98, 0, -5), 0.0, 0.82, 1.0),
	}


func gable(low: float, rise: float, tex: StringName, tint: Color, open: bool, roof := Color(0.5, 0.42, 0.4, 0.95)) -> void:
	var top := low + rise
	var rooms := b.rooms
	var shell := func(push: float, flip: bool) -> void:
		var a := Vector3(-5.35, low - 0.16, 0.45)
		var c := Vector3(5.35, low - 0.16, 0.45)
		var r0 := Vector3(-5.35, top, -4.5)
		var r1 := Vector3(5.35, top, -4.5)
		var a2 := Vector3(-5.35, low - 0.16, -9.45)
		var c2 := Vector3(5.35, low - 0.16, -9.45)
		var d := Vector3(0, push, 0)
		for k in 3:
			var p := k / 3.0
			var q := (k + 1) / 3.0
			var f := [r0.lerp(r1, p) + d, r0.lerp(r1, q) + d, a.lerp(c, q) + d, a.lerp(c, p) + d]
			var g := [r0.lerp(r1, q) + d, r0.lerp(r1, p) + d, a2.lerp(c2, p) + d, a2.lerp(c2, q) + d]
			for s: Array in [f, g]:
				if flip:
					b.face(s[1], s[0], s[3], s[2], &"floor", Color(0.6, 0.55, 0.5, 0.95))
				else:
					b.face(s[0], s[1], s[2], s[3], &"siding", roof, 0.9)
		for x: float in [-5.0, 5.0]:
			var l := Vector3(x, low, 0) + d
			var m := Vector3(x, low, -9) + d
			var t := Vector3(x, top - 0.1, -4.5) + d
			if (x > 0.0) != flip:
				b.face(t, m, l, l, tex, tint)
			else:
				b.face(t, l, m, m, tex, tint if not flip else Color(0.7, 0.66, 0.6, 0.95))
	b.rooms = []
	shell.call(0.0, false)
	b.rooms = rooms
	if open:
		shell.call(-0.05, true)
		for x: float in [-5.0, 5.0]:
			b.collide(Vector3(x, low + 1, -4.5), Vector3(0.1, 2, 9))
		for z: float in [-0.7, -8.3]:
			b.collide(Vector3(0, low + 1, z), Vector3(10, 2, 0.1))
		for k in 5:
			var x := -4.0 + k * 2.0
			for s: float in [-1.0, 1.0]:
				b.tube([Vector3(x, top - 0.12, -4.5), Vector3(x, low - 0.05, -4.5 + s * 4.7)], [0.05, 0.05], &"floor", WLFurniture.WOOD, 4, 0.0, false)


func kitchen(cabinet_loot: Array, drawer_loot: Array, fridge_loot: Array, tap := true) -> void:
	use(&"in")
	WLFurniture.counter(b, Vector3(4.65, 0, -2.5), -PI / 2, 2.2, true)
	WLFurniture.counter(b, Vector3(3.3, 0, -4.64), 0.0, 1.5)
	WLFurniture.stove(b, Vector3(4.63, 0, -4.1), -PI / 2)
	for k in 2:
		drawer(Vector3(3.3 + (k - 0.5) * 0.7, 0.76, -4.33), 0.0, 0.62, 0.16, drawer_loot.slice(k * 2, k * 2 + 2))
		cupboard(Vector3(4.35, 0.12, -2.0 - k * 1.0), -PI / 2, 0.7, 0.5, [cabinet_loot[k]] if k < cabinet_loot.size() else [])
		wall_cabinet(Vector3(3.0 + k * 0.62, 1.5, -4.8), 0.0, [cabinet_loot[k + 2]] if k + 2 < cabinet_loot.size() else [], 0.6)
	fridge(Vector3(1.55, 0, -4.6), 0.0, fridge_loot)
	if tap:
		WLFixtures.Tap.make(level, at(Vector3(4.85, 0.93, -2.5), -PI / 2), 0.16)


func bathroom(cabinet_loot: Array, in_tub: StringName = &"gore") -> void:
	use(&"in")
	WLFurniture.toilet(b, Vector3(4.55, 0, -6.1), -PI / 2)
	WLFurniture.tub(b, Vector3(4.5, 0, -8.1), 0.0, in_tub)
	b.can(Vector3(1.1, 0, -8.6), 0.07, 0.75, &"tile", WLFurniture.WHITE, true)
	b.box(Vector3(1.1, 0.8, -8.62), Vector3(0.52, 0.14, 0.42), &"tile", WLFurniture.WHITE, Basis.IDENTITY, false)
	b.box(Vector3(1.1, 0.872, -8.58), Vector3(0.4, 0.005, 0.28), &"rust", Color(0.5, 0.45, 0.4, 0.2), Basis.IDENTITY, false)
	WLFixtures.Tap.make(level, at(Vector3(1.1, 0.87, -8.78), 0.0), 0.14)
	wall_cabinet(Vector3(1.1, 1.35, -8.78), 0.0, cabinet_loot, 0.5)


## A plain military block: walls around a rectangle, flat roof, openings by side.
## Openings are measured from the west end, or from the south end.
func block(r: Rect2, h: float, outer: StringName, tint: Color, inner: StringName, inner_tint: Color, openings: Dictionary, floor_tex: StringName = &"concrete") -> void:
	room(Vector3(r.position.x, -0.05, r.position.y), Vector3(r.size.x, h + 0.05, r.size.y))
	for side: String in openings:
		for o: Dictionary in openings[side]:
			if o.low < 0.2:
				continue
			var mid: float = (o.low + o.high) * 0.5
			var p := _on(side, r, o.at, mid)
			light_from(p[0], p[1], 0.75)
	use(&"out")
	var x0 := r.position.x
	var x1 := r.end.x
	var z0 := r.position.y
	var z1 := r.end.y
	b.wall(Vector3(x0, 0, z1), Vector3(x1, 0, z1), h + 0.15, outer, inner, openings.get("s", []), 0.2, tint, inner_tint)
	b.wall(Vector3(x1, 0, z0), Vector3(x0, 0, z0), h + 0.15, outer, inner, _flipped(openings.get("n", []), r.size.x), 0.2, tint, inner_tint)
	b.wall(Vector3(x1, 0, z1), Vector3(x1, 0, z0), h + 0.15, outer, inner, openings.get("e", []), 0.2, tint, inner_tint)
	b.wall(Vector3(x0, 0, z0), Vector3(x0, 0, z1), h + 0.15, outer, inner, _flipped(openings.get("w", []), r.size.y), 0.2, tint, inner_tint)
	b.slab(r, 0.0, 0.2, floor_tex, [], Color(0.75, 0.75, 0.72, 0.5), 1.6, &"", 1.5)
	b.slab(r, h + 0.3, 0.3, &"concrete", [], Color(0.7, 0.7, 0.68, 0.95), 2.0, &"concrete", 2.0)
	for side: String in ["s", "n", "e", "w"]:
		var long := r.size.x if side in ["s", "n"] else r.size.y
		var p := _on(side, r, long * 0.5, h + 0.32)
		b.box(p[0], Vector3(long + 0.5, 0.36, 0.3), &"concrete", Color(0.75, 0.74, 0.7, 0.95), Basis(Vector3.UP, 0.0 if side in ["s", "n"] else PI / 2), false)
		for o: Dictionary in openings.get(side, []):
			if o.low >= 0.2:
				var q := _on(side, r, o.at, (o.low + o.high) * 0.5)
				dress_window(q[0], atan2(q[1].x, q[1].z), o.w, o.high - o.low)


func _flipped(list: Array, long: float) -> Array:
	return list.map(func(o: Dictionary) -> Dictionary: return {"at": long - o.at, "w": o.w, "low": o.low, "high": o.high})


func _on(side: String, r: Rect2, along: float, y: float) -> Array[Vector3]:
	match side:
		"s":
			return [Vector3(r.position.x + along, y, r.end.y), Vector3.BACK]
		"n":
			return [Vector3(r.position.x + along, y, r.position.y), Vector3.FORWARD]
		"e":
			return [Vector3(r.end.x, y, r.end.y - along), Vector3.RIGHT]
	return [Vector3(r.position.x, y, r.end.y - along), Vector3.LEFT]


func partition(a: Vector3, c: Vector3, h: float, tex: StringName, tint: Color, openings: Array = []) -> void:
	b.wall(a, c, h, tex, tex, openings, 0.12, tint, tint)


static func gap(along: float, w := 1.0, high := 2.1) -> Dictionary:
	return {"at": along, "w": w, "low": 0.0, "high": high}
