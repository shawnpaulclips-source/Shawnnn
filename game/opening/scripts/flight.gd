class_name FlightLevel
extends OpeningLevel
## Over the valley. The cabin never leaves the spot: the land slides, tilts and
## spins around it, which is far kinder to the stomach than moving the player.

const SPEED := 32.0
const ROAD_X := 46.0
const HOLLIS_SEAT := Vector3(0.52, 0.0, -2.38)
const STICK := Vector3(0.52, 0, -3.05)

var deck: Person
var hollis: Person
var cabin: Node3D
var land: Node3D
var watcher: Person
var stick: Node3D
## The helicopter's place over the valley.
var along := 0.0
var height := 1.0
var side := 0.0
var yaw := 0.0
var roll := 0.0
var pitch := 0.0
var spin_rate := 0.0
var shake := 0.15
var speed := 0.0
## Comfort keeps the spin slow and the horizon level. Set Game.flags[&"comfort"] = false for the full ride.
var comfort := true
var holding_deck := false
var _since_held := 9.0

var _rotor: Node3D
var _alarm: OmniLight3D
var _alarm_mat: StandardMaterial3D
var _alarm_on := false
var _time := 0.0
var _lean: Area3D
var _wind_buzz := 0.0
var _reach_open := false
var _old_face: Node3D
var _eyes: Array[StandardMaterial3D] = []
var _sky: ShaderMaterial
var _engine: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _spinning := false


func _ready() -> void:
	start = Transform3D(Basis.IDENTITY, Vector3(-0.32, 0.0, 0.15))
	comfort = Game.flags.get(&"comfort", true)
	_sky = sky_look({"top": Color(0.13, 0.11, 0.09), "horizon": Color(0.46, 0.34, 0.21), "glow": Color(0.85, 0.42, 0.14),
		"cloud": 0.8, "plume": 1.0, "drift": 0.006})
	sky(_sky, Color(0.60, 0.54, 0.46), 0.60, Color(0.36, 0.27, 0.18), 0.0011)
	sun(Vector3(-0.6, 2.4, 0), Color(1.0, 0.74, 0.5), 0.8)
	_build_cabin()
	_build_land()
	_people()
	_ash()
	_move_land()


# --- The cabin ----------------------------------------------------------------

func _build_cabin() -> void:
	cabin = Node3D.new()
	add_child(cabin)
	var model: Node3D = load("res://opening/models/helicopter.glb").instantiate()
	cabin.add_child(model)
	dress_heli(model)
	_rotor = model.get_node("Rotor")
	_rotor.position = Vector3(0, 2.8, 0)
	# At speed the blades are only a blur.
	for c in _rotor.find_children("*", "MeshInstance3D", true, false) + [_rotor]:
		if c is MeshInstance3D:
			c.visible = false
	var disc := Props._can(7.4, 0.01)
	disc.radial_segments = 40
	var blur := Props._mat(Color(0.03, 0.03, 0.03, 0.16))
	blur.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blur.cull_mode = BaseMaterial3D.CULL_DISABLED
	Props._add(cabin, disc, blur, Vector3(0, 2.85, 0))
	(model.get_node("TailRotor") as Node3D).position = Vector3(0.08, 3.0, 9.2)
	stick = model.get_node("Stick")
	stick.position = STICK
	# Something to stand on and bump into.
	var body := StaticBody3D.new()
	for b: Array in [[Vector3(2.5, 0.2, 5.4), Vector3(0, -0.1, -0.7)], [Vector3(2.5, 2, 0.2), Vector3(0, 1, 2.0)],
			[Vector3(0.1, 1.0, 1.0), Vector3(-0.95, 0.5, -2.3)], [Vector3(0.36, 0.5, 1.5), Vector3(0, 0.25, -2.75)],
			[Vector3(2.4, 0.45, 0.5), Vector3(0, 0.22, 1.5)]]:
		var c := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = b[0]
		c.shape = s
		c.position = b[1]
		body.add_child(c)
	add_child(body)
	_alarm_mat = SetKit.glow(Color(1.0, 0.06, 0.03), 0.0)
	Props._add(cabin, Props._can(0.05, 0.05), _alarm_mat, Vector3(0, 1.84, -1.62))
	_alarm = lamp(Vector3(0, 1.72, -1.2), Color(1.0, 0.10, 0.05), 0.0, 4.5, cabin)
	lamp(Vector3(0, 1.8, 0.9), Color(0.75, 0.9, 0.7), 0.35, 2.6, cabin)
	# Loose rounds on the floor. They roll when the floor tilts.
	_lean = Area3D.new()
	var zone := CollisionShape3D.new()
	var room := BoxShape3D.new()
	room.size = Vector3(4, 4, 8)
	zone.shape = room
	_lean.add_child(zone)
	_lean.collision_mask = 2
	_lean.gravity_space_override = Area3D.SPACE_OVERRIDE_REPLACE
	_lean.gravity = 9.8
	_lean.gravity_direction = Vector3.DOWN
	add_child(_lean)
	for i in 12:
		var r := Item.new()
		r.title = "Loose round"
		r.size = Vector3(0.012, 0.012, 0.05)
		r.mass = 0.02
		Props._add(r, Props._can(0.005, 0.034), Props._mat(Color(0.68, 0.47, 0.16), 0.3, 0.9), Vector3(0, 0, 0.006), Vector3(PI / 2, 0, 0))
		Props._add(r, Props._can(0.0042, 0.018, 0.001), Props._mat(Color(0.5, 0.22, 0.1), 0.3, 0.9), Vector3(0, 0, -0.019), Vector3(-PI / 2, 0, 0))
		var c := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.006
		cyl.height = 0.05
		c.shape = cyl
		c.rotation.x = PI / 2
		r.add_child(c)
		add_child(r)
		r.position = Vector3(randf_range(-0.9, 0.9), 0.03, randf_range(-1.2, 1.0))
		r.rotation.y = randf() * TAU


func _people() -> void:
	deck = person("deck", Vector3(0.78, 0, -0.62), PI + 0.5, "Deck")
	hollis = person("hollis", HOLLIS_SEAT, PI, "Hollis")
	hollis.pose = Person.Pose.SIT
	hollis.reach(0, STICK + Vector3(0.0, 0.64, 0.10), Vector3(0.6, 0.2, -1), Vector3(1, 0, 0))
	hollis.reach(1, Vector3(0.95, 0.72, -2.75), Vector3(0, 0, -1), Vector3.DOWN)
	hollis.curl(0, 1.0)
	for e: MeshInstance3D in deck.find_children("Eye*", "MeshInstance3D", true, false):
		var m: StandardMaterial3D = e.mesh.surface_get_material(0).duplicate()
		e.material_override = m
		_eyes.append(m)


func _ash() -> void:
	var p := CPUParticles3D.new()
	p.amount = 130
	p.lifetime = 3.0
	p.preprocess = 3.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(9, 5, 7)
	p.position = Vector3(0, -2, -11)
	p.direction = Vector3(0, 0.28, 1)
	p.spread = 6.0
	p.gravity = Vector3(0, 1.1, 0)
	p.initial_velocity_min = 7.0
	p.initial_velocity_max = 10.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.6
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 0.035)
	var m := Props._mat(Color(0.62, 0.58, 0.5, 0.75), 1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = m
	p.mesh = q
	# The middle of the cloud is the cabin, so keep flakes to the two sides.
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	var pts := PackedVector3Array()
	for i in 400:
		var s := -1.0 if i % 2 else 1.0
		pts.append(Vector3(s * randf_range(1.9, 9.0), randf_range(-4, 4.5), randf_range(-7, 9)))
	p.emission_points = pts
	add_child(p)


# --- The valley ---------------------------------------------------------------

static func ground_height(x: float, z: float) -> float:
	var walls := pow(maxf(0.0, absf(x + sin(z * 0.004) * 30.0) - 120.0) / 120.0, 1.5) * 24.0
	var bumps := sin(x * 0.05 + z * 0.021) * 1.6 + sin(z * 0.043 - x * 0.03) * 1.3
	return walls + bumps * clampf((absf(x - ROAD_X) - 24.0) / 30.0, 0.0, 1.0) * clampf(-z / 120.0, 0.0, 1.0)


func _build_land() -> void:
	land = Node3D.new()
	add_child(land)
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var nx := 44
	var nz := 130
	for j in nz + 1:
		for i in nx + 1:
			var x := lerpf(-460, 460, i / float(nx))
			var z := lerpf(160, -3400, j / float(nz))
			var burnt := smoothstep(-350.0, -900.0, z)
			var live := Color(0.42, 0.46, 0.30).lerp(Color(0.66, 0.60, 0.52), burnt)
			var patch := 0.72 + 0.5 * absf(sin(x * 0.021 + sin(z * 0.013) * 2.0))
			s.set_color(live * patch * (0.85 + 0.3 * r.randf()))
			s.add_vertex(Vector3(x, ground_height(x, z), z))
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			for k: int in [a, a + nx + 1, a + 1, a + 1, a + nx + 1, a + nx + 2]:
				s.add_index(k)
	s.generate_normals()
	var g := MeshInstance3D.new()
	g.mesh = s.commit()
	g.material_override = SetKit.surface("ash", Color(1, 1, 1), 0.06, 1.0, 0.0, 0.0, 0.0, 1.5)
	land.add_child(g)

	var k := SetKit.new()
	var road := SetKit.surface("asphalt", Color(1, 1, 1), 0.12, 0.95, 0.0, 0.0, 0.35)
	for i in 84:
		k.box(road, Vector3(8, 0.3, 40.5), Vector3(ROAD_X, 0.1, 100 - i * 40.0), Vector3.ZERO, false)
	# The base you left.
	var tin := SetKit.surface("corrugated", Color(0.5, 0.52, 0.47), 0.4, 0.8, 0.2)
	for b: Array in [[Vector3(12, 3, 10), Vector3(-12, 1.5, 40)], [Vector3(10, 3, 10), Vector3(-11, 1.5, 20)], [Vector3(10, 3, 10), Vector3(11, 1.5, 20)],
			[Vector3(18, 7, 8), Vector3(-22, 3.5, -4)], [Vector3(13, 4, 15), Vector3(14, 2, 40)], [Vector3(4, 10, 4), Vector3(14, 5, -10)]]:
		k.box(tin, b[0], b[1], Vector3.ZERO, false)
	# Houses with their walls still up and nothing inside.
	var wall := SetKit.surface("concrete", Color(0.42, 0.37, 0.33), 0.3, 1.0, 0.0, 0.6, 0.5)
	for i in 46:
		var x := ROAD_X + (-1.0 if i % 2 else 1.0) * r.randf_range(12, 30)
		var z := -1150.0 - i * 21.0
		var y := ground_height(x, z)
		var turn := Vector3(0, r.randf_range(-0.2, 0.2), 0)
		var t := Basis.from_euler(turn)
		for w: Array in [[Vector3(7, 0, 0.3), Vector3(0, 0, -4)], [Vector3(7, 0, 0.3), Vector3(0, 0, 4)], [Vector3(0.3, 0, 8), Vector3(-3.5, 0, 0)], [Vector3(0.3, 0, 8), Vector3(3.5, 0, 0)]]:
			var tall := r.randf_range(0.6, 4.2)
			k.box(wall, w[0] + Vector3(0, tall, 0), Vector3(x, y + tall * 0.5, z) + t * (w[1] as Vector3), turn, false)
	k.build(land)
	_scatter(r)
	watcher = person("trooper_b", Vector3.ZERO)
	remove_child(watcher)
	land.add_child(watcher)
	watcher.position = Vector3(ROAD_X - 1.0, 0.25, -1020.0)
	watcher.scale = Vector3.ONE * 1.25


func _many(mesh: Mesh, mat: Material, places: Array[Transform3D], tints: Array[Color] = []) -> void:
	# In strips, so what is far behind or ahead is not drawn.
	var strips: Dictionary[int, Array] = {}
	for i in places.size():
		var key := int(-places[i].origin.z / 420.0)
		if not strips.has(key):
			strips[key] = []
		strips[key].append(i)
	for key in strips:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = not tints.is_empty()
		mm.mesh = mesh
		mm.instance_count = strips[key].size()
		for n in strips[key].size():
			mm.set_instance_transform(n, places[strips[key][n]])
			if not tints.is_empty():
				mm.set_instance_color(n, tints[strips[key][n]])
		var m := MultiMeshInstance3D.new()
		m.multimesh = mm
		m.material_override = mat
		m.visibility_range_end = 820.0
		land.add_child(m)


func _scatter(r: RandomNumberGenerator) -> void:
	# Living pines, then the line where every one of them is lying down.
	var up: Array[Transform3D] = []
	var flat: Array[Transform3D] = []
	for i in 5200:
		var x := r.randfn(0, 75.0)
		var z := r.randf_range(90, -2300)
		if absf(x - ROAD_X) < 9.0 or (absf(x) < 34 and z > -30.0):
			continue
		var at := Vector3(x, ground_height(x, z), z)
		var big := r.randf_range(0.8, 1.7)
		if z > -420.0 + r.randf_range(-50, 50):
			up.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * big), at))
		else:
			# Combed away from where the sun came down.
			var away := (at - Vector3(0, 0, -3300)) * Vector3(1, 0, 1)
			var dir := (away.normalized() + Vector3(r.randfn(0, 0.07), 0, r.randfn(0, 0.07))).normalized()
			var b := Basis(dir.cross(Vector3.UP), dir, Vector3.UP) * big
			flat.append(Transform3D(b, at + Vector3(0, 0.25, 0)))
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer in 3:
		var c := Props._can(1.8 - layer * 0.45, 3.2, 0.05)
		c.radial_segments = 6
		c.rings = 1
		c.cap_top = false
		c.cap_bottom = false
		s.append_from(c, 0, Transform3D(Basis(Vector3.UP, layer * 0.5), Vector3(0, 2.4 + layer * 2.0, 0)))
	_many(s.commit(), Props._mat(Color(0.05, 0.068, 0.045), 1.0), up)
	s = SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := Props._can(0.38, 10.0, 0.09)
	trunk.radial_segments = 4
	trunk.cap_top = false
	trunk.cap_bottom = false
	trunk.rings = 1
	s.append_from(trunk, 0, Transform3D(Basis.IDENTITY, Vector3(0, 4.5, 0)))
	for n in 4:
		var twig := Props._can(0.11, 2.4, 0.02)
		twig.radial_segments = 3
		twig.rings = 1
		twig.cap_top = false
		twig.cap_bottom = false
		s.append_from(twig, 0, Transform3D(Basis.from_euler(Vector3(0, n * 1.9, 0)) * Basis(Vector3.RIGHT, 1.1), Vector3(0, 3.2 + n * 1.5, 0)).translated_local(Vector3(0, 1.2, 0)))
	_many(s.commit(), Props._mat(Color(0.035, 0.028, 0.024), 1.0), flat)
	# Cars that stopped all at once, nose to tail, leaving.
	var car := SetKit.new()
	var body := StandardMaterial3D.new()
	body.vertex_color_use_as_albedo = true
	body.roughness = 0.9
	car.box(body, Vector3(1.8, 0.65, 4.3), Vector3(0, 0.62, 0), Vector3.ZERO, false)
	car.box(body, Vector3(1.55, 0.6, 2.1), Vector3(0, 1.22, 0.2), Vector3.ZERO, false, Color(0.22, 0.22, 0.22))
	for x: float in [-0.85, 0.85]:
		for z: float in [-1.35, 1.35]:
			car.tube(body, Vector3(x - 0.1, 0.33, z), Vector3(x + 0.1, 0.33, z), 0.33, 0.33, Color(0.08, 0.08, 0.08), 8)
	var holder := Node3D.new()
	var mesh := car.build(holder).mesh
	var cars: Array[Transform3D] = []
	var paint: Array[Color] = []
	var z := -460.0
	while z > -2400.0:
		z -= r.randf_range(5.5, 13.0)
		if absf(z + 1020.0) < 24.0:
			continue
		var wild := r.randf() < 0.15
		cars.append(Transform3D(Basis(Vector3.UP, r.randfn(0, 1.0 if wild else 0.07)), Vector3(ROAD_X + (1.9 if r.randf() < 0.75 else -1.9), 0.25, z)))
		paint.append([Color(0.16, 0.14, 0.13), Color(0.26, 0.10, 0.07), Color(0.20, 0.22, 0.24), Color(0.30, 0.27, 0.22)][r.randi() % 4])
	_many(mesh, body, cars, paint)
	holder.free()


# --- The flight ---------------------------------------------------------------

func begin(p: Player) -> void:
	player = p
	player.rooted = true
	player.camera.far = 1500.0
	hollis.look_point = Vector3(0.5, 1.0, -30)
	deck.look_node = player.camera
	_engine = AudioStreamPlayer.new()
	_engine.stream = load("res://audio/sfx/heli_loop.ogg") if ResourceLoader.exists("res://audio/sfx/heli_loop.ogg") else null
	if _engine.stream:
		(_engine.stream as AudioStreamOggVorbis).loop = true
	_engine.volume_db = -9.0
	add_child(_engine)
	_engine.play()
	_story()


func retry(_p: Player) -> void:
	pass


func _story() -> void:
	await wait(1.0)
	await say("F01")
	_glide({"height": 42.0, "speed": SPEED, "pitch": -0.07}, 13.0)
	await say("F02", 0.6)
	await say("F03", 1.2)
	talk.hint("Put a hand out of the door to feel the wind.", 6.0)
	_glide({"pitch": -0.03, "height": 52.0}, 8.0)
	await until(func() -> bool: return along > 400.0, 30.0)
	deck.look_node = null
	deck.look_point = Vector3(60, -14, -25)
	deck.face_to(Vector3(20, 0, -6))
	await say("F04", 0.6)
	await say("F05", 0.3)
	deck.look_node = player.camera
	await say("F06", 1.0)
	_glide({"height": 30.0, "side": 6.0}, 7.0)
	await until(func() -> bool: return along > 950.0, 30.0)
	# The man on the road. He is the only thing down there that moves.
	deck.look_node = watcher
	deck.reach(0, deck.global_position + Vector3(0.45, 1.25, -0.25), Vector3(1, -0.25, -0.3), Vector3.DOWN)
	_glide({"speed": 9.0, "roll": -0.10}, 2.5)
	await say("F07", 0.8)
	deck.relax()
	_glide({"speed": SPEED, "roll": 0.0, "height": 46.0, "side": 0.0}, 6.0)
	await say("F08", 0.5)
	deck.look_node = player.camera
	await say("F09", 1.4)
	await _pilot_dies()


func _pilot_dies() -> void:
	# It starts so gently that you notice the trees before you notice the drop.
	_slump()
	_glide({"height": 17.0, "pitch": -0.10, "speed": 24.0}, 21.0)
	await wait(3.4)
	deck.look_point = Vector3(40, -20, -30)
	deck.look_node = null
	await wait(1.0)
	deck.look_node = player.camera
	await say("F10", 0.5)
	_alarm_on = true
	Sfx.loop(&"heli_alarm_loop", self, -15.0)
	deck.walk([Vector3(0.62, 0, -1.02)], PI)
	await wait(0.6)
	deck.look_node = hollis
	deck.reach(1, hollis.joint(&"RightUpperArm") + Vector3(-0.05, 0.02, 0.10), Vector3(0, -0.1, -1), Vector3.DOWN)
	await say("F11", 0.2)
	_turn_face()
	await until(func() -> bool: return _looking_at_pilot(), 3.0)
	await wait(0.4)
	await say("F12", 0.1)
	deck.relax()
	talk.start("F13")
	_spin()
	deck.walk([Vector3(0.50, 0, -0.42)], PI + 0.9)
	deck.look_node = player.camera
	await wait(2.6)
	talk.start("F14", 3.0)
	_reach_open = true
	talk.hint("Grab his hand", 3.5)
	await wait(3.3)
	await _hit_ground()


func stage_over() -> bool:
	return player._black > 0.9


func _looking_at_pilot() -> bool:
	var to := hollis.head_position() - player.camera.global_position
	return -player.camera.global_basis.z.dot(to.normalized()) > 0.88


func _glide(to: Dictionary, seconds: float) -> void:
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for k: String in to:
		t.tween_property(self, k, to[k], seconds)


## He goes down on the stick without a sound.
func _slump() -> void:
	hollis.relax(1)
	hollis.look_point = Vector3.INF
	var t := create_tween()
	t.tween_property(hollis, "sway_at", 0.62, 3.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(hollis, "head_turn", Vector3(0.55, 0, 0), 3.0)
	t.parallel().tween_property(stick, "rotation:x", -0.16, 3.0)


## Swaps in the melted face while the helmet hides it, then his head rolls over
## toward you. What was stuck to the stick stays there.
func _turn_face() -> void:
	var was := hollis
	hollis = Person.make("hollis_melted")
	hollis.position = was.position
	hollis.rotation = was.rotation
	hollis.pose = Person.Pose.SIT
	hollis.sway_at = was.sway_at
	hollis.head_turn = was.head_turn
	hollis.hand_goal[0] = was.hand_goal[0]
	hollis.breath = 0.0
	add_child(hollis)
	hollis.curl(0, 1.0)
	talk.speakers["Hollis"] = hollis
	deck.look_node = hollis
	was.queue_free()
	_cheek()
	Sfx.play(&"flesh_tear", hollis.head_position(), 2.0)
	var t := create_tween()
	t.tween_property(hollis, "head_turn", Vector3(-0.35, 1.45, 0.2), 1.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(hollis, "sway_at", 0.30, 1.1)
	# He rolls out into the aisle, or the headrest would hide his face from your seat.
	var upright := hollis.transform
	t.parallel().tween_method(func(a: float) -> void:
		hollis.transform = Transform3D(Basis(Vector3.BACK, a) * Basis(Vector3.UP, a * 1.9) * upright.basis, upright.origin + Vector3(a * 0.25, 0, 0)), 0.0, 0.42, 1.2)


## A strip of his cheek, stretched between the stick and nothing.
func _cheek() -> void:
	var skin := Props._mat(Color(0.50, 0.20, 0.13), 0.2)
	skin.cull_mode = BaseMaterial3D.CULL_DISABLED
	var raw := Props._mat(Color(0.36, 0.03, 0.025), 0.12)
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		for p: Vector2 in [Vector2(0, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var t := (i + p.y) / 12.0
			var w := lerpf(0.055, 0.012, t) * (1.0 + 0.35 * sin(t * 17.0))
			s.add_vertex(Vector3((p.x - 0.5) * w + sin(t * 6.0) * 0.008, 0.70 - t * 0.24, 0.115 + sin(t * 3.0) * 0.022))
	s.generate_normals()
	Props._add(stick, s.commit(), skin, Vector3.ZERO)
	for i in 6:
		Hand._pill(stick, raw, 0.010 + 0.004 * (i % 3), 0.05, Vector3(sin(i * 2.1) * 0.02, 0.60 + i * 0.02, 0.09), Vector3(0.3 * i, 0, 0.5 * i))


func _spin() -> void:
	_spinning = true
	Sfx.play(&"heli_spin", Vector3(0, 1.5, 0), 4.0)
	_glide({"spin_rate": 1.15 if comfort else 3.2, "height": 5.0, "shake": 1.0, "speed": 12.0}, 5.6)
	_glide({"roll": 0.06 if comfort else 0.34, "pitch": -0.08 if comfort else -0.26}, 4.5)


func _hit_ground() -> void:
	# Cut to black on the hit. The fade cannot do it in one frame, so force it.
	Game.flags[&"held_deck"] = holding_deck
	talk.stop()
	player._black = 1.0
	player.fade(1.0)
	_engine.stop()
	Sfx.play(&"heli_crash", player.camera.global_position, 6.0, 0.0)
	for h in player.hands:
		h.buzz(1.0, 0.7)
	speed = 0.0
	spin_rate = 0.0
	await wait(3.2)
	finished.emit(&"")


# --- Every step ---------------------------------------------------------------

func _move_land() -> void:
	var b := Basis.from_euler(Vector3(pitch, yaw, roll), EULER_ORDER_YXZ)
	var here := Transform3D(b, Vector3(side, height + 0.9, -along))
	land.global_transform = here.affine_inverse()
	_sky.set_shader_parameter("glow_dir", b.inverse() * Vector3(0, 0, -1))


func _step(dt: float) -> void:
	_time += dt
	yaw += spin_rate * dt
	along += speed * dt
	_move_land()
	# The cabin trembles. The seat of the world does not.
	var j := shake * (0.004 if comfort else 0.012)
	cabin.position = Vector3(sin(_time * 61.0), sin(_time * 53.0), sin(_time * 47.0)) * j
	cabin.rotation = Vector3(sin(_time * 7.0), 0, cos(_time * 5.3)) * j * 0.8
	var swing := Vector3(sin(_time * 0.9) * 0.05 - spin_rate * 0.28, -1.0, -pitch * 1.2 + cos(_time * 0.7) * 0.03)
	_lean.gravity_direction = swing.normalized()
	var on := 1.0 if _alarm_on and fposmod(_time, 0.66) < 0.33 else 0.0
	_alarm.light_energy = 3.2 * on
	_alarm_mat.emission_energy_multiplier = 4.0 * on
	for m in _eyes:
		m.emission_enabled = _alarm_on
		m.emission = Color(0.9, 0.05, 0.02)
		m.emission_energy_multiplier = 0.5 * on
	if is_instance_valid(watcher) and watcher.is_inside_tree():
		watcher.look_point = Vector3(0, 1, 0)
		var to := land.global_transform.affine_inverse() * Vector3.ZERO - watcher.position
		watcher._face = atan2(to.x, to.z)
		watcher.rotation.y = watcher._face
		watcher.visible = absf(along - 1020.0) < 260.0
	if player == null:
		return
	_feel_wind(dt)
	if _reach_open:
		_offer_hand()


func _feel_wind(dt: float) -> void:
	_wind_buzz -= dt
	for h in player.hands:
		if absf(h.global_position.x) > 1.36 and speed > 4.0 and _wind_buzz <= 0.0:
			_wind_buzz = 0.05
			h.buzz(clampf(speed / 50.0, 0.2, 0.7) * randf_range(0.5, 1.0), 0.05)


func _offer_hand() -> void:
	var eye := player.camera.global_position
	var to := (eye - deck.global_position) * Vector3(1, 0, 1)
	var at := deck.global_position + to * 0.62 + Vector3(0, eye.y - 0.42, 0)
	deck.reach(1, at, to.normalized() + Vector3(0, 0.15, 0), Vector3(-1, 0.3, 0))
	deck.curl(1, 0.8 if holding_deck else 0.15)
	_since_held += 1.0 / 72.0
	holding_deck = _since_held < 0.5
	for h in player.hands:
		if h.is_fist() and h.item == null and h.global_position.distance_to(deck.joint(&"RightHand")) < 0.24:
			holding_deck = true
			_since_held = 0.0
			h.buzz(0.5 + 0.3 * sin(_time * 30.0), 0.04)
