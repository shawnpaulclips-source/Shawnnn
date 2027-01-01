class_name BaseLevel
extends OpeningLevel
## The morning before the flight: wake up, eat, draw your gear, hear the
## briefing and walk out to the helicopter. Deck leads, and waits for you.

const HELI_AT := Vector3(0, 0.9, -66)
const TABLE := Vector3(-11.5, 0.76, -13.0)
const COUNTER_X := -11.6

var deck: Person
var vega: Person
var marsh: Person
var hollis: Person
var heli: Node3D
var rotor: Node3D
var tail_rotor: Node3D
## Rotor speed, 0..1.
var spool := 0.0
var gate: Node3D
var gate_wall: StaticBody3D
## "", "hard", "soft" or "ignored".
var high_five := ""
var _five_open := false
var _wrestle := 0.0
var _wrestling := false
var _wrestled := ""
var _saluters: Array[Dictionary] = []
var _hose: CPUParticles3D
var _mug: Item
var _targets: Array[RangeTarget] = []
var _coffee: Item
var _blink: OmniLight3D
var _time := 0.0


func _ready() -> void:
	start = Transform3D(Basis.IDENTITY, Vector3(-1.5, 0, 8.9))
	sky(sky_look({"top": Color(0.10, 0.115, 0.15), "horizon": Color(0.50, 0.33, 0.24), "glow": Color(0.95, 0.42, 0.16),
		"glow_dir": Vector3(0.25, 0, -1), "cloud": 0.75, "plume": 1.0}), Color(0.50, 0.56, 0.68), 0.62, Color(0.36, 0.29, 0.26), 0.006)
	sun(Vector3(-0.30, PI + 0.25, 0), Color(1.0, 0.66, 0.44), 0.85)
	_grounds()
	_barracks()
	_mess()
	_motor_pool()
	_armory()
	_briefing()
	_kennel()
	_airfield()
	_people()
	Sfx.loop(&"room_ambience_loop", self, -18.0)


# --- Buildings ----------------------------------------------------------------

## Four walls, a roof and a floor. `doors` gives openings per side: "n", "s", "e", "w".
## Returns the kit for the room's contents, which _finish() builds.
func _shell(centre: Vector3, size: Vector3, skin: Material, inside: Material, doors := {}) -> SetKit:
	var out := SetKit.new()
	var k := SetKit.new()
	var w := size.x * 0.5
	var d := size.z * 0.5
	var corners := {"n": [Vector3(-w, 0, -d), Vector3(w, 0, -d)], "s": [Vector3(-w, 0, d), Vector3(w, 0, d)],
		"w": [Vector3(-w, 0, -d), Vector3(-w, 0, d)], "e": [Vector3(w, 0, -d), Vector3(w, 0, d)]}
	var inward := {"n": Vector3(0, 0, 0.16), "s": Vector3(0, 0, -0.16), "w": Vector3(0.16, 0, 0), "e": Vector3(-0.16, 0, 0)}
	for s: String in corners:
		out.wall(skin, corners[s][0], corners[s][1], size.y, 0.14, doors.get(s, []))
		k.wall(inside, corners[s][0] + inward[s], corners[s][1] + inward[s], size.y, 0.14, doors.get(s, []))
	k.box(SetKit.surface("concrete", Color(0.72, 0.72, 0.68), 0.35, 0.7), Vector3(size.x, 0.1, size.z), Vector3(0, -0.035, 0))
	var tin := SetKit.surface("corrugated", Color(0.5, 0.52, 0.47), 0.6, 0.7, 0.3)
	out.box(tin, Vector3(size.x + 0.6, 0.12, size.z + 0.6), Vector3(0, size.y + 0.08, 0))
	k.box(tin, Vector3(size.x, 0.02, size.z), Vector3(0, size.y, 0), Vector3.ZERO, false)
	indoors.append(AABB(centre - Vector3(w, 0.2, d), size + Vector3(0, 0.3, 0)))
	var n := Node3D.new()
	n.position = centre
	add_child(n)
	out.build(n)
	k.set_meta("at", n)
	return k


func _finish(k: SetKit) -> Node3D:
	var n: Node3D = k.get_meta("at")
	var inner := k.build(n)
	inner.layers = SHADE
	inner.visibility_range_end = 32.0
	return n


## Strip lights that hum down the middle of a room.
func _tubes(k: SetKit, from: Vector3, to: Vector3, count: int) -> void:
	for i in count:
		var at := from.lerp(to, (i + 0.5) / count)
		k.box(SetKit.glow(Color(1.0, 0.95, 0.82), 1.7), Vector3(0.1, 0.04, 1.2), at, Vector3.ZERO, false)
		k.box(SetKit.surface("steel", Color(0.7, 0.7, 0.66), 1.0), Vector3(0.22, 0.05, 1.3), at + Vector3(0, 0.05, 0), Vector3.ZERO, false)


func _grounds() -> void:
	var k := SetKit.new()
	k.box(SetKit.surface("asphalt", Color(1.0, 0.98, 0.94), 0.3, 0.9, 0.0, 0.0, 0.12, 1.5), Vector3(52, 0.2, 120), Vector3(0, -0.1, -34))
	k.box(SetKit.surface("ash", Color(0.62, 0.66, 0.5), 0.25, 1.0), Vector3(400, 0.2, 400), Vector3(0, -0.16, -60), Vector3.ZERO, false)
	# Painted path the whole base walks.
	var paint := SetKit.surface("concrete", Color(0.95, 0.75, 0.25), 0.7, 0.8)
	for i in 13:
		for s: float in [-1.9, 1.9]:
			k.box(paint, Vector3(0.1, 0.006, 2.4), Vector3(s, 0.003, -4.5 - i * 3.3), Vector3.ZERO, false)
	# Fence, towers and hills.
	var steel := SetKit.surface("steel", Color(0.6, 0.62, 0.6), 1.0, 0.6, 0.4)
	for side: float in [-25.0, 25.0]:
		for i in 31:
			k.tube(steel, Vector3(side, 0, 16 - i * 3.5), Vector3(side, 2.6, 16 - i * 3.5), 0.035, 0.035, Color.WHITE, 6)
			k.tube(steel, Vector3(side, 2.6, 16 - i * 3.5), Vector3(side * 1.015, 3.0, 16 - i * 3.5), 0.025, 0.025, Color.WHITE, 6)
		for y: float in [0.4, 1.0, 1.6, 2.2, 2.6, 2.8, 3.0]:
			k.box(steel, Vector3(0.015, 0.015, 105), Vector3(side * (1.0 + maxf(0.0, y - 2.6) * 0.037), y, -36.5), Vector3.ZERO, false)
	k.build(self)
	for w: Array in [[Vector3(0.3, 4, 110), Vector3(-25, 2, -35)], [Vector3(0.3, 4, 110), Vector3(25, 2, -35)], [Vector3(52, 4, 0.3), Vector3(0, 2, 17)], [Vector3(52, 4, 0.3), Vector3(0, 2, -86)]]:
		_barrier(w[0], w[1])
	var hills := SetKit.new()
	var far := SetKit.surface("ash", Color(0.5, 0.45, 0.42), 0.03, 1.0)
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in 46:
		var a := i / 46.0 * TAU
		var at := Vector3(sin(a) * r.randf_range(150, 185), -3, -40 + cos(a) * r.randf_range(150, 185))
		hills.tube(far, at, at + Vector3(r.randf_range(-5, 5), r.randf_range(12, 34), 0), r.randf_range(26, 42), 3.0, Color.WHITE, 7)
	hills.build(self)
	_trees(r)
	for x: float in [-22.0, 22.0]:
		prop("watchtower", Vector3(x, 0, -48), 0.0, Vector3(2, 7, 2))
		prop("floodlight", Vector3(x * 0.55, 0, -46), 0.0, Vector3(0.3, 4, 0.3))


func _trees(r: RandomNumberGenerator) -> void:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer in 4:
		var c := CylinderMesh.new()
		c.bottom_radius = 1.7 - layer * 0.36
		c.top_radius = 0.1
		c.height = 2.6
		c.radial_segments = 7
		c.rings = 1
		c.cap_top = false
		s.append_from(c, 0, Transform3D(Basis(Vector3.UP, layer * 0.5), Vector3(0, 2.2 + layer * 1.6, 0)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = s.commit()
	mm.instance_count = 260
	for i in 260:
		var side := -1.0 if i % 2 else 1.0
		var at := Vector3(side * r.randf_range(31, 95), 0, r.randf_range(-150, 45))
		if i % 5 == 0:
			at = Vector3(r.randf_range(-90, 90), 0, r.randf_range(24, 60))
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.8, 1.7)), at))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = Props._mat(Color(0.055, 0.075, 0.05), 1.0)
	add_child(n)


func _barrier(size: Vector3, at: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	b.position = at
	add_child(b)
	return b


func _barracks() -> void:
	var inside := SetKit.surface("concrete", Color(0.86, 0.92, 0.80), 0.4, 0.9, 0.0, 0.5, 0.0, 1.25)
	var k := _shell(Vector3(0, 0, 5), Vector3(8, 2.9, 14), SetKit.surface("corrugated", Color(0.62, 0.66, 0.54), 0.6, 0.8, 0.2, 0.4), inside,
		{"n": [[3.2, 4.8, 0.0, 2.25]], "e": [[2.5, 3.9, 1.2, 2.0], [9.5, 10.9, 1.2, 2.0]], "w": [[2.5, 3.9, 1.2, 2.0], [9.5, 10.9, 1.2, 2.0]]})
	_tubes(k, Vector3(0, 2.75, 6), Vector3(0, 2.75, -6), 3)
	_finish(k)
	lamp(Vector3(0, 2.4, 8.5), Color(1.0, 0.9, 0.72), 1.5, 8.0)
	lamp(Vector3(0, 2.4, 1.5), Color(1.0, 0.9, 0.72), 1.3, 8.0)
	for i in 4:
		for s: float in [-1.0, 1.0]:
			var z := 9.6 - i * 3.0
			if s > 0 and i == 1:
				continue
			prop("bunk_bed", Vector3(s * 2.9, 0, z), -s * PI / 2, Vector3(1.0, 0.5, 2.0))
			prop("footlocker", Vector3(s * 1.75, 0, z + 0.9), -s * PI / 2, Vector3(0.8, 0.4, 0.4))
			prop("locker", Vector3(s * 3.45, 0, z - 1.35), -s * PI / 2, Vector3(0.45, 1.8, 0.45))
	# One bunk is stripped to the frame, and nobody will say whose it was.
	var bare := SetKit.new()
	var iron := SetKit.surface("steel", Color(0.45, 0.45, 0.42), 1.0, 0.5, 0.5)
	for x: float in [1.95, 3.85]:
		for z: float in [6.15, 7.05]:
			bare.tube(iron, Vector3(x, 0, z), Vector3(x, 1.0, z), 0.02)
	for z: float in [6.15, 7.05]:
		bare.tube(iron, Vector3(1.95, 0.45, z), Vector3(3.85, 0.45, z), 0.02)
	for i in 12:
		bare.tube(iron, Vector3(2.0 + i * 0.16, 0.45, 6.15), Vector3(2.0 + i * 0.16, 0.45, 7.05), 0.006, 0.006, Color.WHITE, 5)
	bare.box(SetKit.surface("camo", Color(1, 1, 1), 2.0, 1.0), Vector3(0.36, 0.1, 0.3), Vector3(3.55, 0.52, 6.6), Vector3.ZERO, false)
	bare.build(self)
	_paper("Hey you,\n\nIf they fly you over Halden,\ndon't look at the road by the mill.\nYour brother was driving home.\n\nEat something.\n\nMom", Vector3(-1.75, 0.45, 10.5), "letter")


## A sheet you can read, pack or leave.
func _paper(words: String, at: Vector3, title: String) -> Item:
	var i := plain_item(title.capitalize(), Vector3(0.15, 0.004, 0.2), 0.02, Color(0.80, 0.77, 0.68))
	var l := Label3D.new()
	l.text = words
	l.font_size = 40
	l.pixel_size = 0.00021
	l.outline_size = 0
	l.modulate = Color(0.08, 0.08, 0.16)
	l.position.y = 0.0026
	l.rotation.x = -PI / 2
	l.double_sided = false
	i.add_child(l)
	add_child(i)
	i.position = at
	return i


func _mess() -> void:
	var inside := SetKit.surface("concrete", Color(0.95, 0.90, 0.78), 0.4, 0.8, 0.0, 0.4, 0.0, 1.25)
	var k := _shell(Vector3(-12, 0, -13), Vector3(12, 3.0, 10), SetKit.surface("corrugated", Color(0.62, 0.66, 0.54), 0.6, 0.8, 0.2, 0.4), inside,
		{"e": [[4.3, 5.7, 0.0, 2.25]], "n": [[2, 4, 1.1, 2.1], [8, 10, 1.1, 2.1]]})
	_tubes(k, Vector3(-3, 2.85, 0), Vector3(3, 2.85, 0), 3)
	_finish(k)
	lamp(Vector3(-12, 2.5, -13), Color(1.0, 0.88, 0.68), 1.9, 11.0)
	for z: float in [-15.6, -13.0, -10.4]:
		prop("mess_table", Vector3(-11.5, 0, z), 0.0, Vector3(1.8, 0.74, 0.75))
	prop("serving_counter", Vector3(-16.9, 0, -13), PI / 2, Vector3(4.0, 0.95, 0.7))
	var tray := plain_item("Tray", Vector3(0.38, 0.02, 0.28), 0.4, Color(0.45, 0.46, 0.45))
	add_child(tray)
	tray.position = TABLE + Vector3(0.45, 0.03, -0.18)
	tray.freeze = true
	for i in 3:
		var food := Breakfast.new()
		food.kind = i
		add_child(food)
		food.position = TABLE + Vector3(0.34 + i * 0.11, 0.075, -0.2)
	sign_text("MESS", Vector3(-5.9, 2.5, -12.2), PI / 2, 0.3, Color(0.85, 0.82, 0.7))


func _motor_pool() -> void:
	var k := SetKit.new()
	var post := SetKit.surface("steel", Color(0.55, 0.57, 0.5), 0.8, 0.7, 0.3)
	for z: float in [-20.0, -13.0, -6.0]:
		for x: float in [9.0, 20.0]:
			k.box(post, Vector3(0.22, 4.2, 0.22), Vector3(x, 2.1, z))
	k.box(SetKit.surface("corrugated", Color(0.55, 0.57, 0.5), 0.5, 0.8, 0.3), Vector3(13, 0.12, 15.5), Vector3(14.5, 4.26, -13), Vector3(0, 0, 0.04))
	k.wall(SetKit.surface("corrugated", Color(0.6, 0.63, 0.53), 0.6, 0.8, 0.2, 0.5), Vector3(20.2, 0, -20.5), Vector3(20.2, 0, -5.5), 4.0, 0.1)
	k.box(SetKit.surface("asphalt", Color(0.35, 0.36, 0.42), 0.4, 0.12, 0.0, 0.0, 0.0, 1.0), Vector3(5.5, 0.006, 7.5), Vector3(11.2, 0.004, -10), Vector3.ZERO, false)
	k.build(self)
	sign_text("MOTOR POOL", Vector3(7.98, 4.0, -13), -PI / 2, 0.35, Color(0.85, 0.82, 0.7))
	prop("cargo_truck", Vector3(13.0, 0, -10), 0.0, Vector3(2.4, 2.8, 6.5), Color(0.17, 0.18, 0.12))
	prop("humvee", Vector3(14.5, 0, -17), 0.4, Vector3(2.2, 1.8, 4.6), Color(0.18, 0.19, 0.13))
	for i in 4:
		prop("oil_drum", Vector3(19.2, 0, -7.5 - i * 0.7), i, Vector3(0.58, 0.88, 0.58), Color(0.3, 0.12, 0.05))
	lamp(Vector3(13, 3.8, -11), Color(0.9, 1.0, 0.85), 2.0, 9.0)
	_hose = CPUParticles3D.new()
	_hose.amount = 46
	_hose.lifetime = 0.55
	_hose.direction = Vector3(1, 0.22, 0)
	_hose.spread = 7.0
	_hose.initial_velocity_min = 5.5
	_hose.initial_velocity_max = 7.0
	_hose.scale_amount_min = 0.4
	_hose.scale_amount_max = 1.2
	var drop := QuadMesh.new()
	drop.size = Vector2(0.07, 0.07)
	var wet := Props._mat(Color(0.75, 0.82, 0.85, 0.4))
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	drop.material = wet
	_hose.mesh = drop
	_hose.position = Vector3(8.7, 1.25, -9.4)
	add_child(_hose)


func _armory() -> void:
	var inside := SetKit.surface("concrete", Color(0.74, 0.76, 0.72), 0.4, 0.9, 0.0, 0.5)
	var k := _shell(Vector3(-11, 0, -29), Vector3(10, 3.0, 10), SetKit.surface("concrete", Color(0.72, 0.72, 0.62), 0.35, 0.9, 0.0, 0.5), inside,
		{"e": [[4.3, 5.7, 0.0, 2.25]]})
	_tubes(k, Vector3(0.5, 2.85, 0), Vector3(2.5, 2.85, 0), 2)
	var top := SetKit.surface("wood", Color(0.9, 0.85, 0.75), 0.8, 0.6)
	var dark := SetKit.surface("steel", Color(0.3, 0.32, 0.28), 0.8, 0.6, 0.4)
	# Counter with a cage above it. Local space: the room centre is the origin.
	k.box(top, Vector3(0.75, 0.06, 6.4), Vector3(-0.6, 0.95, 0))
	k.box(dark, Vector3(0.6, 0.92, 6.4), Vector3(-0.65, 0.46, 0))
	for i in 33:
		if i < 5 or i > 27:
			k.tube(dark, Vector3(-0.9, 0.98, -4.8 + i * 0.3), Vector3(-0.9, 3.0, -4.8 + i * 0.3), 0.012, 0.012, Color.WHITE, 5)
	# Racked rifles along the back wall.
	for i in 14:
		var z := -4.0 + i * 0.6
		k.box(dark, Vector3(0.05, 0.62, 0.06), Vector3(-4.6, 1.35, z), Vector3(0, 0, 0.12), false, Color(0.3, 0.3, 0.3))
		k.box(dark, Vector3(0.05, 0.28, 0.09), Vector3(-4.58, 0.92, z), Vector3(0, 0, 0.12), false, Color(0.25, 0.25, 0.25))
		k.box(dark, Vector3(0.10, 0.16, 0.03), Vector3(-4.5, 1.12, z), Vector3(0, 0, 0.3), false, Color(0.2, 0.2, 0.2))
	k.box(top, Vector3(0.22, 0.05, 9), Vector3(-4.6, 0.74, 0), Vector3.ZERO, false)
	k.box(top, Vector3(0.12, 0.05, 9), Vector3(-4.68, 1.5, 0), Vector3.ZERO, false)
	_finish(k)
	lamp(Vector3(-9.6, 2.5, -29), Color(1.0, 0.92, 0.75), 1.9, 8.0)
	lamp(Vector3(-14, 2.5, -29), Color(1.0, 0.78, 0.5), 1.0, 6.0)
	for i in 3:
		prop("ammo_crate", Vector3(-7.0, 0, -32.6 + i * 0.75), PI / 2, Vector3(0.6, 0.4, 0.4))
	sign_text("ARMORY", Vector3(-5.9, 2.5, -28.0), PI / 2, 0.3, Color(0.85, 0.82, 0.7))
	sign_text("CHECK THE CHAMBER", Vector3(-15.75, 2.35, -29), PI / 2, 0.2, Color(0.75, 0.16, 0.1))
	# The range outside, so every gun can be tried first.
	var lane := SetKit.new()
	lane.box(SetKit.surface("ash", Color(0.9, 0.85, 0.7), 0.4, 1.0), Vector3(2.0, 2.6, 8), Vector3(-24, 1.0, -39.5))
	lane.box(top, Vector3(0.5, 0.06, 5), Vector3(-7.4, 0.95, -39.5))
	lane.box(dark, Vector3(0.4, 0.92, 4.8), Vector3(-7.4, 0.46, -39.5))
	lane.build(self)
	sign_text("RANGE", Vector3(-6.2, 1.4, -36.6), PI / 2, 0.25, Color(0.85, 0.82, 0.7))
	for i in 3:
		var t := RangeTarget.new()
		t.position = Vector3(-14.0 - i * 3.6, 0, -41.4 + i * 1.9)
		t.rotation.y = PI / 2
		add_child(t)
		_targets.append(t)


func _briefing() -> void:
	var inside := SetKit.surface("concrete", Color(0.70, 0.75, 0.78), 0.4, 0.9, 0.0, 0.5)
	var k := _shell(Vector3(11, 0, -29), Vector3(10, 3.0, 10), SetKit.surface("concrete", Color(0.68, 0.70, 0.62), 0.35, 0.9, 0.0, 0.5), inside,
		{"w": [[4.3, 5.7, 0.0, 2.25]]})
	# The map, with one town painted out.
	k.box(SetKit.surface("wood", Color(0.8, 0.78, 0.7), 1.0, 0.8), Vector3(0.06, 1.7, 3.0), Vector3(4.72, 1.6, 0), Vector3.ZERO, false)
	_finish(k)
	var map := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.8, 1.55)
	map.mesh = quad
	map.material_override = ShaderMaterial.new()
	(map.material_override as ShaderMaterial).shader = load("res://opening/map.gdshader")
	(map.material_override as ShaderMaterial).set_shader_parameter("noise_tex", ZombieModel.noise())
	map.position = Vector3(15.68, 1.6, -29)
	map.rotation.y = -PI / 2
	add_child(map)
	sign_text("FORT HALDEN", Vector3(15.66, 1.95, -28.3), -PI / 2, 0.07, Color(0.08, 0.06, 0.05))
	sign_text("LANTERN TWO", Vector3(15.66, 1.12, -30.0), -PI / 2, 0.06, Color(0.5, 0.05, 0.03))
	lamp(Vector3(13.9, 2.6, -29), Color(1.0, 0.86, 0.62), 2.0, 6.0)
	lamp(Vector3(8.5, 2.5, -29), Color(0.7, 0.8, 1.0), 0.6, 6.0)
	prop("lectern", Vector3(13.9, 0, -27.4), -PI / 2, Vector3(0.5, 1.1, 0.4))
	for row in 2:
		for i in 4:
			prop("chair_folding", Vector3(9.0 + row * 1.3, 0, -31.2 + i * 1.3 + (0.5 if i > 1 else 0.0)), PI / 2, Vector3(0.45, 0.45, 0.45))
	sign_text("BRIEFING", Vector3(5.9, 2.5, -28.0), -PI / 2, 0.3, Color(0.85, 0.82, 0.7))
	# The wall of the lost. The last name is in pencil, and it is yours.
	var names := "LOST\n\nALVAREZ, R.\nBECK, T.\nCHOWDHURY, A.\nDUNN, M.\nEKBERG, S.\nFOWLER, J.\nGREAVES, L.\nHARMON, D.\nIBARRA, C."
	var board := SetKit.new()
	board.box(SetKit.surface("wood", Color(0.5, 0.42, 0.35), 1.0, 0.7), Vector3(0.05, 1.9, 1.3), Vector3(5.86, 1.5, -31.6), Vector3.ZERO, false)
	board.build(self)
	sign_text(names, Vector3(5.82, 1.62, -31.6), -PI / 2, 0.085, Color(0.88, 0.80, 0.55))
	sign_text("you", Vector3(5.82, 0.76, -31.5), -PI / 2, 0.07, Color(0.55, 0.52, 0.48))


func _kennel() -> void:
	var k := SetKit.new()
	var bars := SetKit.surface("steel", Color(0.5, 0.52, 0.5), 1.0, 0.5, 0.5)
	k.box(SetKit.surface("corrugated", Color(0.5, 0.52, 0.45), 0.6, 0.8, 0.2), Vector3(5, 0.08, 2.4), Vector3(9, 1.7, -41), Vector3(0.1, 0, 0))
	for x: float in [6.5, 9.0, 11.5]:
		k.box(SetKit.surface("concrete", Color(0.6, 0.6, 0.55), 0.5), Vector3(0.12, 1.6, 2.0), Vector3(x, 0.8, -41))
	k.box(SetKit.surface("concrete", Color(0.45, 0.45, 0.42), 0.5), Vector3(5, 1.6, 0.12), Vector3(9, 0.8, -42))
	for i in 24:
		k.tube(bars, Vector3(6.6 + i * 0.21, 0, -40), Vector3(6.6 + i * 0.21, 1.6, -40), 0.01, 0.01, Color.WHITE, 5)
	k.build(self)
	if ResourceLoader.exists("res://creatures/dog.gd"):
		var d := Game.make("creatures/dog")
		d.position = Vector3(7.7, 0, -41)
		add_child(d)


func _airfield() -> void:
	var k := SetKit.new()
	var tarmac := SetKit.surface("concrete", Color(0.55, 0.55, 0.53), 0.22, 0.9)
	var white := SetKit.surface("concrete", Color(1.25, 1.25, 1.2), 0.7, 0.8)
	k.box(tarmac, Vector3(24, 0.01, 24), Vector3(0, 0.005, -66), Vector3.ZERO, false)
	for s: float in [-1.0, 1.0]:
		k.box(white, Vector3(0.5, 0.012, 6), Vector3(s * 9.5, 0.007, -60), Vector3.ZERO, false)
	# Fence with a gate that stays shut until you have been briefed.
	var steel := SetKit.surface("steel", Color(0.6, 0.62, 0.6), 1.0, 0.6, 0.4)
	for x in range(-24, 25, 3):
		if absi(x) > 2:
			k.tube(steel, Vector3(x, 0, -46), Vector3(x, 2.4, -46), 0.035, 0.035, Color.WHITE, 6)
	for y: float in [0.4, 1.0, 1.6, 2.2]:
		for s: float in [-1.0, 1.0]:
			k.box(steel, Vector3(22, 0.015, 0.015), Vector3(s * 14, y, -46), Vector3.ZERO, false)
	# A hangar and the tower behind the pad.
	var tin := SetKit.surface("corrugated", Color(0.55, 0.58, 0.5), 0.45, 0.8, 0.2, 0.4)
	k.box(tin, Vector3(18, 7, 8), Vector3(-13, 3.5, -82))
	k.box(SetKit.surface("steel", Color(0.1, 0.1, 0.1), 0.4), Vector3(12, 5.2, 0.2), Vector3(-13, 2.6, -77.95), Vector3.ZERO, false)
	k.box(SetKit.surface("concrete", Color(0.7, 0.7, 0.62), 0.4), Vector3(4, 9, 4), Vector3(12, 4.5, -82))
	k.box(SetKit.glow(Color(0.35, 0.55, 0.5), 0.5), Vector3(4.8, 1.4, 4.8), Vector3(12, 9.6, -82), Vector3.ZERO, false)
	k.box(tin, Vector3(5.4, 0.2, 5.4), Vector3(12, 10.4, -82), Vector3.ZERO, false)
	k.build(self)
	_barrier(Vector3(23, 3, 0.3), Vector3(-13.5, 1.5, -46))
	_barrier(Vector3(23, 3, 0.3), Vector3(13.5, 1.5, -46))
	gate_wall = _barrier(Vector3(5, 3, 0.3), Vector3(0, 1.5, -46))
	gate = Node3D.new()
	gate.position = Vector3(-2.2, 1.05, -46)
	add_child(gate)
	for i in 8:
		Props._add(gate, Props._box(0.56, 0.1, 0.06), Props._mat(Color(0.75, 0.72, 0.65) if i % 2 else Color(0.6, 0.06, 0.04), 0.6), Vector3(0.3 + i * 0.56, 0, 0))
	Props._add(gate, Props._box(0.3, 1.1, 0.3), Props._mat(Color(0.2, 0.2, 0.18), 0.6), Vector3(0, -0.5, 0))
	prop("guard_booth", Vector3(-4.2, 0, -46.3), 0.0, Vector3(1.6, 2.4, 1.6))

	heli = Node3D.new()
	heli.position = HELI_AT
	heli.rotation.y = PI / 2
	add_child(heli)
	var model: Node3D = load("res://opening/models/helicopter.glb").instantiate()
	heli.add_child(model)
	dress_heli(model)
	rotor = model.get_node("Rotor")
	rotor.position = Vector3(0, 2.8, 0)
	tail_rotor = model.get_node("TailRotor")
	tail_rotor.position = Vector3(0.08, 3.0, 9.2)
	(model.get_node("Stick") as Node3D).position = Vector3(0.52, 0, -3.05)
	sign_text("LANTERN 2", Vector3(-0.49, 1.28, 4.9), -PI / 2, 0.3, Color(0.03, 0.03, 0.03), heli)
	_barrier(Vector3(9, 3, 2.4), HELI_AT + Vector3(0, 0.6, 0))
	_blink = lamp(HELI_AT + Vector3(-4, 1.5, 2.2), Color(1, 0.1, 0.05), 0.0, 9.0)
	_coffee = _mug_item()
	_coffee.freeze = true
	_coffee.position = Vector3(-4.4, 1.2, -60.5)
	_coffee.visible = false
	add_child(_coffee)


func _mug_item() -> Item:
	return item(["props/mug"], func() -> Item:
		var i := plain_item("Mug", Vector3(0.08, 0.1, 0.08), 0.3, Color(0, 0, 0))
		i.get_child(0).queue_free()
		Props._add(i, Props._can(0.04, 0.1), Props._mat(Color(0.75, 0.73, 0.66), 0.4), Vector3.ZERO)
		return i)


# --- People -------------------------------------------------------------------

func _people() -> void:
	deck = person("deck", Vector3(-0.95, 0, 7.55), -0.35, "Deck")
	vega = person("vega", Vector3(-12.5, 0, -29.0), PI / 2, "Vega")
	marsh = person("marsh", Vector3(14.4, 0, -29.6), -PI / 2, "Marsh")
	hollis = person("hollis", Vector3(-6.0, 0, -58.5), 0.0, "Hollis")
	# Quiet people who stop and stare.
	for p: Array in [["trooper_a", Vector3(3.3, 0, -9), -1.2], ["trooper_b", Vector3(-3.6, 0, -21.5), 0.9],
			["trooper_a", Vector3(3.4, 0, -36.5), -0.8], ["trooper_b", Vector3(-3.0, 0, -44.6), 0.6]]:
		var t := person(p[0], p[1], p[2])
		_saluters.append({"who": t, "state": 0, "left": 0.0})
	for p: Array in [[Vector3(-12.3, 0, -15.1), 0.0], [Vector3(-10.9, 0, -9.9), PI], [Vector3(-12.2, 0, -9.9), PI]]:
		var t := person("trooper_b" if p[1] == 0.0 else "trooper_a", p[0] + Vector3(0, 0, -1.0 if p[1] == 0.0 else 0.15), p[1])
		t.pose = Person.Pose.SIT
		t.look_point = p[0] + Vector3(0, 0.7, 0.6 if p[1] == 0.0 else -0.6)
	for p: Array in [[Vector3(8.1, 0, -9.4), PI / 2], [Vector3(9.6, 0, -14.6), 0.4]]:
		var h := person("hazmat", p[0], p[1])
		if p[1] == PI / 2:
			h.reach(1, h.position + Vector3(0.45, 1.25, -0.05), Vector3(1, 0, 0.2))
			h.reach(0, h.position + Vector3(0.38, 1.2, 0.12), Vector3(1, 0, -0.2))
			h.curl(0, 1.0)
			h.curl(1, 1.0)


func begin(p: Player) -> void:
	player = p
	player.camera.far = 260.0
	Game.flags[&"deck"] = &"alive"
	_take_gear()
	deck.look_node = player.camera
	for q: Person in [vega, marsh, hollis]:
		q.look_node = player.camera
	for s in _saluters:
		s.who.look_node = player.camera
	_story()


## Everything starts on the armory counter instead of on your back.
func _take_gear() -> void:
	var on := Vector3(COUNTER_X + 0.1, 1.02, -29.0)
	var pack := player.pack
	var kit := pack.contents.duplicate()
	pack.worn = false
	pack.collision_layer = 2
	pack.collision_mask = 3
	pack.global_transform = Transform3D(Basis(Vector3.UP, PI / 2), on + Vector3(0.0, 0.27, -1.35))
	pack.open = Backpack.LID_OPEN
	pack.released(Vector3.ZERO, Vector3.ZERO)
	for i in kit.size():
		var thing: Item = kit[i]
		pack.remove(thing)
		thing.global_transform = Transform3D(Basis(Vector3.UP, PI / 2), on + Vector3(-0.12 + 0.24 * (i % 2), thing.size.y * 0.5 + 0.02, -0.75 + (i / 2) * 0.22))
		thing.released(Vector3.ZERO, Vector3.ZERO)
	var knife := player.knife
	knife.remove_meta("sheathed")
	knife.global_transform = Transform3D(Basis(Vector3.UP, 0.3) * Basis(Vector3.BACK, PI / 2), on + Vector3(0.05, 0.04, 0.1))
	knife.released(Vector3.ZERO, Vector3.ZERO)
	var guns: Array[Array] = [
		[["weapons/m4_rifle", "weapons/rifle"], "Rifle", Vector3(0.05, 0.2, 0.8), 3.2, Vector3(0, 0.1, 0.75)],
		[["weapons/m9_pistol", "weapons/pistol"], "Pistol", Vector3(0.035, 0.14, 0.2), 1.0, Vector3(0.08, 0.08, 0.35)]]
	for g: Array in guns:
		var paths: Array[String] = []
		paths.assign(g[0])
		var gun := item(paths, plain_item.bind(g[1], g[2], g[3], Color(0.07, 0.07, 0.075)))
		add_child(gun)
		gun.global_transform = Transform3D(Basis(Vector3.BACK, PI / 2), on + g[4])
	for i in 4:
		var mag := item(["weapons/m4_magazine" if i < 2 else "weapons/m9_magazine"], Props.magazine)
		add_child(mag)
		mag.global_transform = Transform3D(Basis(Vector3.BACK, PI / 2), on + Vector3(-0.1 + 0.2 * (i % 2), 0.05, 1.35 + (i / 2) * 0.2))
	var light := Flashlight.new()
	add_child(light)
	light.global_position = on + Vector3(0.1, 0.06, 1.8)
	# Nobody sees small things from across the base, and the pack alone is 32 draws.
	for i: Node in get_tree().get_nodes_in_group("items"):
		for g: GeometryInstance3D in i.find_children("*", "GeometryInstance3D", true, false):
			if g.visibility_range_end <= 0.0:
				g.visibility_range_end = 18.0


# --- The morning --------------------------------------------------------------

func _story() -> void:
	# Barracks: he is shaking your bunk.
	deck.reach(1, deck.global_position + Vector3(-0.75, 1.15, 0.55), Vector3(-1, 0, 0.4))
	await wait(1.6)
	await say("B01")
	deck.relax()
	await _ask_high_five()
	talk.hint("LEFT STICK  walk      RIGHT STICK  turn\nFollow Deck", 9.0)
	await walk_to(deck, [Vector3(-0.2, 0, 3.0), Vector3(0, 0, -1.0), Vector3(0.2, 0, -5.0)], 0.0)
	await until(func() -> bool: return player.global_position.z < 1.5, 40.0)
	await say("B06")
	await walk_to(deck, [Vector3(-0.5, 0, -9.5), Vector3(-4.4, 0, -12.6)], PI / 2)
	await until(player_near.bind(deck.position, 5.0), 40.0)
	await say("B07")

	# Mess hall: breakfast, and a hand on the table if you want to try him.
	await walk_to(deck, [Vector3(-7.5, 0, -12.7), Vector3(-10.0, 0, -11.7), Vector3(-11.35, 0, -12.05)], PI)
	deck.position = Vector3(-11.35, 0, -12.15)
	deck.pose = Person.Pose.SIT
	deck.look_node = player.camera
	if await until(player_near.bind(TABLE, 2.6), 14.0):
		await _arm_wrestle()
	deck.pose = Person.Pose.STAND
	await walk_to(deck, [Vector3(-10.0, 0, -11.7), Vector3(-7.5, 0, -12.7), Vector3(-4.0, 0, -13.5), Vector3(-2.0, 0, -22.0), Vector3(-4.4, 0, -28.9)], PI / 2)

	# Armory.
	await until(player_near.bind(Vector3(-5, 0, -29), 5.0), 60.0)
	await walk_to(deck, [Vector3(-7.4, 0, -29.0), Vector3(-7.9, 0, -31.4)], -0.9)
	await until(player_near.bind(Vector3(-10, 0, -29), 3.0), 45.0)
	vega.reach(1, Vector3(-11.9, 1.06, -29.2), Vector3(1, 0, -0.3), Vector3.DOWN)
	for id: String in ["B08", "B09", "B10", "B11"]:
		await say(id, 0.5)
	talk.hint("Pick things up with GRIP.\nHold them in the open pack and let go to pack them.\nWear the pack: lift it over your shoulder and let go.", 14.0)
	vega.relax()
	await _hand_over_water()
	await say("B13")
	await until(func() -> bool: return _geared() and not player_near(Vector3(-11, 0, -29), 4.2), 75.0)

	# Briefing.
	await walk_to(deck, [Vector3(-7.4, 0, -29.0), Vector3(-3.0, 0, -29.0), Vector3(3.5, 0, -29.0), Vector3(8.0, 0, -28.9), Vector3(11.5, 0, -28.1)], PI / 2)
	deck.look_node = marsh
	await until(player_near.bind(Vector3(10.5, 0, -29), 4.0), 60.0)
	for id: String in ["R01", "R02"]:
		await say(id, 0.5)
	marsh.reach(0, Vector3(15.2, 1.75, -28.6), Vector3(1, 0.3, 0.3))
	await say("R03", 0.6)
	marsh.relax()
	marsh.look_node = deck
	await say("R04")
	marsh.look_point = Vector3(15, 0.4, -27)
	marsh.look_node = null
	await wait(2.2)
	await say("R05", 0.8)
	marsh.look_node = player.camera
	await say("R06", 0.5)
	deck.look_node = player.camera
	deck.walk([player.global_position.lerp(deck.global_position, 0.45)])
	await wait(0.8)
	await say("R07")

	# Airfield.
	_open_gate()
	await walk_to(deck, [Vector3(8.0, 0, -28.9), Vector3(3.5, 0, -29.5), Vector3(0.5, 0, -44.0), Vector3(0.3, 0, -52.0)], 0.0)
	await until(func() -> bool: return player.global_position.z < -43.0, 90.0)
	_pilot()
	await walk_to(deck, [Vector3(1.6, 0, -60.0), Vector3(1.5, 0, -63.4)], 0.0)
	talk.hint("Walk up to the open door to board", 8.0)
	await until(player_near.bind(HELI_AT + Vector3(0, 0, 1.3), 1.9))
	await wait(0.4)
	finished.emit(&"")


func _ask_high_five() -> void:
	# Close enough to slap, wherever you wandered to.
	var gap := (deck.global_position - player.global_position) * Vector3(1, 0, 1)
	if gap.length() > 0.85:
		await walk_to(deck, [player.global_position + gap.normalized() * 0.85])
	talk.start("B02")
	var palm := func() -> void:
		var to := (player.camera.global_position - deck.global_position) * Vector3(1, 0, 1)
		var ahead := to.normalized()
		deck.reach(1, deck.global_position + ahead * 0.38 + Vector3(0, player.camera.global_position.y - 0.10, 0) + ahead.cross(Vector3.UP) * -0.20, Vector3.UP, ahead)
	deck.curl(1, 0.0)
	_five_open = true
	var left := 7.0
	while left > 0.0 and high_five == "":
		palm.call()
		left -= await tick
	_five_open = false
	if high_five == "":
		high_five = "ignored"
	Game.flags[&"high_five"] = StringName(high_five)
	if high_five == "hard":
		deck.reach(1, deck.global_position + Vector3(-0.15, 1.0, 0.3), Vector3(0.3, 0.6, 1))
		deck.look_point = deck.global_position + Vector3(-0.1, 0.9, 0.4)
		deck.look_node = null
	await say({"hard": "B03", "soft": "B04", "ignored": "B05"}[high_five])
	deck.look_node = player.camera
	deck.relax()
	deck.curl(1, 0.3)


func _check_high_five() -> void:
	var at := deck.joint(&"RightMiddleProximal")
	for h in player.hands:
		if h.item == null and h.global_position.distance_to(at) < 0.15 and h.velocity.length() > 0.5:
			var hard := h.velocity.length() > 2.3
			high_five = "hard" if hard else "soft"
			Sfx.play(&"high_five" if hard else &"slap", at, 3.0 if hard else -10.0)
			h.buzz(1.0 if hard else 0.4, 0.12)
			return


func _arm_wrestle() -> void:
	var rest := TABLE + Vector3(-0.02, 0.30, 0.18)
	deck.reach(1, rest, Vector3(0, 1, -0.25), Vector3(1, 0, 0))
	deck.curl(1, 0.55)
	talk.hint("Grab Deck's hand to arm-wrestle, or eat.\nHold food to your mouth.", 8.0)
	_wrestling = true
	_wrestled = ""
	await until(func() -> bool: return _wrestled != "" or not player_near(TABLE, 4.0), 24.0)
	_wrestling = false
	if _wrestled != "":
		Game.flags[&"arm_wrestle"] = StringName(_wrestled)
		Sfx.play(&"punch", TABLE, -4.0)
		talk.hint("You win." if _wrestled == "won" else "Deck wins.", 3.0)
		await wait(1.5)
	deck.relax()
	deck.curl(1, 0.3)


func _step_wrestle(dt: float) -> void:
	var rest := TABLE + Vector3(-0.02, 0.30, 0.18)
	var at := deck.joint(&"RightHand")
	var pull := 0.0
	var holding := false
	for h in player.hands:
		if h.is_fist() and h.item == null and h.global_position.distance_to(at) < 0.28:
			holding = true
			# How far your real hand leads his is how hard you are pushing.
			pull = clampf((at.x - h.global_position.x) * 9.0, -1.5, 1.5) * player.strength
			h.buzz(clampf(absf(pull) * 0.4, 0.05, 0.6), 0.03)
	if holding:
		_wrestle = clampf(_wrestle + (pull - 0.45 - 0.2 * sin(_time * 3.0)) * dt * 0.9, -1.0, 1.0)
	else:
		_wrestle = move_toward(_wrestle, 0.0, dt)
	var a := _wrestle * 1.15
	deck.reach(1, rest + Vector3(-sin(a) * 0.24, (cos(a) - 1.0) * 0.24, 0), Vector3(-sin(a), cos(a), -0.25), Vector3(cos(a), sin(a), 0))
	if absf(_wrestle) >= 1.0:
		_wrestled = "won" if _wrestle > 0.0 else "lost"
		_wrestling = false


func _hand_over_water() -> void:
	var water := Props.bottle()
	add_child(water)
	water.freeze = true
	vega.reach(0, Vector3(-11.62, 1.14, -28.95), Vector3(1, 0, 0), Vector3(0, 0, -1))
	vega.curl(0, 0.8)
	vega.look_point = Vector3(-7, 1.4, -27)
	vega.look_node = null
	var left := 1.2
	while left > 0.0:
		water.global_position = vega.joint(&"LeftMiddleProximal")
		left -= await tick
	water.global_transform = Transform3D(Basis.IDENTITY, Vector3(-11.55, 1.10, -28.95))
	water.released(Vector3.ZERO, Vector3.ZERO)
	vega.curl(0, 0.2)
	vega.look_node = player.camera
	talk.start("B12", -8.0)
	await wait(2.6)
	vega.relax()


func _geared() -> bool:
	return player.pack.worn and (player.knife.has_meta("sheathed") or player.knife.held_by != null)


func _open_gate() -> void:
	var t := create_tween()
	t.tween_property(gate, "rotation:z", 1.35, 2.0).set_trans(Tween.TRANS_SINE)
	gate_wall.queue_free()
	t = create_tween()
	t.tween_property(self, "spool", 1.0, 22.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	Sfx.loop(&"heli_loop", heli, -14.0)


## He laughs it off, but his hand will not stop shaking.
func _pilot() -> void:
	hollis.curl(1, 0.9)
	var carry := true
	var left := 0.0
	hollis.walk([Vector3(-4.4, 0, -60.5), Vector3(-3.6, 0, -62.4)], 0.4)
	for i in 3:
		Sfx.play(&"zombie_dog_bark", Vector3(8, 0.6, -41), 2.0)
		await wait(0.7)
	_coffee.visible = true
	while carry:
		var shake := Vector3(sin(_time * 31.0), cos(_time * 27.0), 0) * 0.006
		var hand := hollis.global_transform * Vector3(-0.16, 1.18, 0.34) + shake
		hollis.reach(1, hand, hollis.global_basis * Vector3(0.5, 0.1, 1), hollis.global_basis * Vector3(1, 0, -0.3))
		_coffee.global_position = hollis.joint(&"RightMiddleProximal") + hollis.global_basis * Vector3(0.05, 0.02, 0.02)
		_coffee.global_rotation = Vector3.ZERO
		left += await tick
		carry = not (left > 2.0 and (player_near(hollis.position, 9.0) or left > 20.0))
	hollis.curl(1, 0.05)
	_coffee.released(Vector3(0.3, 0, 0.5), Vector3(4, 0, 2))
	await wait(0.35)
	Sfx.play(&"limb_drop", _coffee.global_position, -10.0)
	hollis.look_point = _coffee.global_position
	hollis.look_node = null
	left = 1.6
	while left > 0.0:
		hollis.reach(1, hollis.global_transform * Vector3(-0.10, 1.25, 0.36) + Vector3(sin(_time * 37.0), cos(_time * 33.0), 0) * 0.012, hollis.global_basis * Vector3(0.3, 0.9, 0.3))
		left -= await tick
	hollis.look_node = player.camera
	hollis.relax()
	await walk_to(hollis, [Vector3(-3.2, 0, -63.2)], PI)


# --- Every step ---------------------------------------------------------------

func _step(dt: float) -> void:
	_time += dt
	rotor.rotation.y += dt * spool * 26.0
	tail_rotor.rotation.x += dt * spool * 60.0
	_blink.light_energy = 2.5 if spool > 0.05 and fposmod(_time, 1.2) < 0.12 else 0.0
	if player == null:
		return
	if _five_open and high_five == "":
		_check_high_five()
	if _wrestling:
		_step_wrestle(dt)
	_salutes(dt)


func is_saluting() -> bool:
	var h := player.hands[1]
	var local := player.camera.global_transform.affine_inverse() * h.global_position
	return h.item == null and local.distance_to(Vector3(0.11, 0.04, -0.03)) < 0.16


## They salute first. Answer and they remember. Ignore them and they remember that.
func _salutes(dt: float) -> void:
	for s in _saluters:
		var p: Person = s.who
		match s.state:
			0:
				if player_near(p.global_position, 3.6):
					s.state = 1
					s.left = 4.5
					p.face_to(player.global_position)
					p.curl(1, 0.0)
			1:
				s.left -= dt
				p.reach(1, p.head_position() + p.global_basis * Vector3(-0.13, 0.05, 0.10), p.global_basis * Vector3(0.85, 0.45, 0.1), p.global_basis * Vector3(0.1, -0.7, 0.4))
				var back := is_saluting()
				if back or s.left <= 0.0:
					s.state = 2
					s.left = 1.0
					var key := &"salutes_returned" if back else &"salutes_ignored"
					Game.flags[key] = int(Game.flags.get(key, 0)) + 1
					if back:
						player.hands[1].buzz(0.3, 0.05)
			2:
				s.left -= dt
				if s.left <= 0.0:
					s.state = 3
					p.relax()
					p.curl(1, 0.3)
