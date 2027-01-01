class_name WLLevel
extends Level
## What the street, the fort and the radio room share: the sky, the dead and
## when they appear, weather, footprints, radiation, voices, and dying.

const MOST_AWAKE := 6

var b := WLBuild.new()
var guide := WLGuide.new()
var survival: WLSurvival
var area := Rect2(-40, -125, 80, 130)
## Where the dead wait: {at, yaw, job, tint, near, dormant, make, enemy, done}.
var spots: Array[Dictionary] = []
## Radiation: {at, radius, rate}.
var hot: Array[Dictionary] = []
## Roofed space, in world metres.
var insides: Array[AABB] = []
var ground_heat := 0.0
var storms := false
var rain := 0.0
var here := "HERE"
var rng := RandomNumberGenerator.new()

var _sun: DirectionalLight3D
var _env: Environment
var _dome: ShaderMaterial
var _dome_node: MeshInstance3D
var _ash: CPUParticles3D
var _drops: CPUParticles3D
var _rain_sound: AudioStreamPlayer
var _weather := 130.0
var _bolt := 8.0
var _thunder := -1.0
var _flash := 0.0
var _look := 0.0
var _crowd: Node3D
var _crowd_shown := 0
var _prints: WLTracks
var _caption: Label3D
var _caption_left := 0.0
var _fell_at := Vector3.INF
var _you: WLTurned
var _inside := false


func _ready() -> void:
	rng.seed = hash(String(name)) + int(Game.flags.get(&"run", 0))
	WLSounds.fill()
	_make_sky()
	build()
	b.finish(self)
	guide.setup(area, b.blocked)
	add_child(guide)
	_prints = WLTracks.new()
	_prints.level = self
	add_child(_prints)
	_caption = Label3D.new()
	_caption.font_size = 44
	_caption.pixel_size = 0.0009
	_caption.outline_size = 14
	_caption.outline_modulate = Color(0, 0, 0, 0.85)
	_caption.modulate = Color(0.95, 0.9, 0.78)
	_caption.width = 1000.0
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.no_depth_test = true
	_caption.render_priority = 50
	_caption.outline_render_priority = 49
	_caption.visible = false
	add_child(_caption)


## Levels put their walls and things here.
func build() -> void:
	pass


func begin(player: Player) -> void:
	survival = WLSurvival.ensure(player)
	player.camera.far = 90.0
	if not player.fell.is_connected(_note_fall):
		player.fell.connect(_note_fall)


func _exit_tree() -> void:
	if Game.player:
		WLHandle.drop_all(Game.player)


# --- Sky and weather ----------------------------------------------------------

func _make_sky() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.16, 0.085, 0.05)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.62, 0.48, 0.4)
	_env.ambient_light_energy = 0.55
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.27, 0.135, 0.07)
	_env.fog_density = 0.016
	var w := WorldEnvironment.new()
	w.environment = _env
	add_child(w)
	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(1.0, 0.62, 0.36)
	_sun.light_energy = 0.9
	_sun.basis = Basis.looking_at(-Vector3(0.4, 0.55, 0.5))
	add_child(_sun)
	var ball := SphereMesh.new()
	ball.radius = 70.0
	ball.height = 140.0
	ball.radial_segments = 32
	ball.rings = 16
	_dome = ShaderMaterial.new()
	_dome.shader = load("res://wasteland/sky.gdshader")
	_dome.set_shader_parameter("noise_tex", ZombieModel.noise())
	_dome.render_priority = -100
	_dome_node = Props._add(self, ball, _dome, Vector3.ZERO)
	_ash = _falling(44, 9.0, Vector3(0, -0.28, 0), Vector2(0.018, 0.018), Color(0.62, 0.57, 0.52, 0.8), true)
	_drops = _falling(90, 0.9, Vector3(0.6, -9.0, 0), Vector2(0.006, 0.32), Color(0.05, 0.045, 0.045, 0.75), false)
	_drops.emitting = false
	_rain_sound = AudioStreamPlayer.new()
	if Sfx._bank.has(&"rain_loop"):
		_rain_sound.stream = Sfx._bank[&"rain_loop"][0]
		_rain_sound.stream.loop = true
	_rain_sound.volume_db = -60.0
	add_child(_rain_sound)


func _falling(n: int, life: float, speed: Vector3, size: Vector2, color: Color, drift: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.preprocess = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(7, 1.5 if not drift else 2.5, 7)
	p.gravity = Vector3.ZERO
	p.direction = speed.normalized()
	p.spread = 25.0 if drift else 1.0
	p.initial_velocity_min = speed.length() * 0.8
	p.initial_velocity_max = speed.length() * 1.3
	p.local_coords = false
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED if drift else BaseMaterial3D.BILLBOARD_FIXED_Y
	m.albedo_color = color
	q.material = m
	p.mesh = q
	add_child(p)
	return p


func is_inside(at: Vector3) -> bool:
	for a in insides:
		if a.has_point(at):
			return true
	return false


func _weather_step(dt: float) -> void:
	var head := Game.player.camera.global_position
	_dome_node.global_position = head
	_ash.global_position = head + Vector3(0, 1.0, 0)
	_drops.global_position = head + Vector3(0, 4.5, 0)
	var in_now := is_inside(head)
	if in_now != _inside:
		_inside = in_now
		_ash.visible = not in_now
		_drops.visible = not in_now
	if storms:
		_weather -= dt
		if _weather <= 0.0:
			_weather = 85.0 if rain <= 0.01 else 170.0
			if rain <= 0.01:
				_rain_sound.play()
				_drops.emitting = true
				rain = 0.02
			else:
				_drops.emitting = false
	var want := 1.0 if _drops.emitting else 0.0
	rain = move_toward(rain, want, dt * 0.12)
	_rain_sound.volume_db = linear_to_db(maxf(0.001, rain * (0.25 if in_now else 0.7)))
	if rain <= 0.0 and _rain_sound.playing:
		_rain_sound.stop()
	if rain > 0.5:
		_bolt -= dt
		if _bolt <= 0.0:
			lightning()
	if _thunder > 0.0:
		_thunder -= dt
		if _thunder <= 0.0:
			Sfx.play(&"thunder", head + Vector3(8, 6, -8), 4.0)
	_flash = move_toward(_flash, 0.0, dt * 4.5)
	_look = move_toward(_look, 1.0 if in_now else 0.0, dt * 2.0)
	var day := sunlight() * (1.0 - rain * 0.45)
	_sun.light_energy = (0.9 * day + _flash * 2.5) * (1.0 - _look * 0.92)
	_env.ambient_light_energy = lerpf(0.55, 0.3, _look) * lerpf(0.55, 1.0, day) + _flash * 0.5
	_env.fog_density = lerpf(0.016, 0.03, rain)
	_dome.set_shader_parameter("storm", rain)
	_dome.set_shader_parameter("flash", _flash)
	_dome.set_shader_parameter("day", sunlight())
	var m := WLBuild.material()
	m.set_shader_parameter("sun", day + _flash * 2.5)
	m.set_shader_parameter("wet", rain)
	if _crowd:
		_crowd.visible = _flash > 0.25 and _crowd_shown > 0


func sunlight() -> float:
	return 1.0


## One white second. The first time it shows you who is standing in the road.
func lightning() -> void:
	_bolt = rng.randf_range(9.0, 22.0)
	_flash = 1.0
	_thunder = rng.randf_range(0.4, 2.2)
	_crowd_shown = 0
	if not _inside and _place_crowd():
		_crowd_shown = 1


func _place_crowd() -> bool:
	return false


# --- The dead -----------------------------------------------------------------

func dead(at: Vector3, yaw := 0.0, job: StringName = &"", tint := Color.WHITE, near := 14.0, more := {}) -> Dictionary:
	var s := {"at": at, "yaw": yaw, "job": job, "tint": tint, "near": near, "enemy": null, "done": false}
	s.merge(more, true)
	spots.append(s)
	return s


## A named monster or animal from the creatures thread. Nothing if it is not there.
func creature(path: String, at: Vector3, yaw := 0.0, near := 18.0) -> Dictionary:
	return dead(at, yaw, &"", Color.WHITE, near, {"make": path})


var _mind := 0.0


func _mind_spots(dt: float) -> void:
	_mind -= dt
	if _mind > 0.0:
		return
	_mind = 0.2
	var me := Game.player.global_position
	var awake := 0
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if not e.is_dead():
			awake += 1
	for s in spots:
		var e: Variant = s.enemy
		if e != null:
			if not is_instance_valid(e):
				s.enemy = null
				s.done = true
				continue
			var far := (e as Enemy).global_position.distance_to(me)
			if e.is_dead():
				if far > 16.0:
					_remove(e)
					s.done = true
					s.enemy = null
			elif far > s.near + 14.0 and not s.has("keep"):
				_remove(e)
				s.enemy = null
			continue
		if s.done or awake >= MOST_AWAKE or (s.at as Vector3).distance_to(me) > s.near:
			continue
		if s.has("when") and not (s.when as Callable).call():
			continue
		awake += 1
		raise(s)


func raise(s: Dictionary) -> Enemy:
	var e: Enemy = null
	if s.has("make"):
		var n := _try_make(s.make)
		e = n as Enemy
		if n and e == null:
			n.position = s.at
			n.rotation.y = s.yaw
			add_child(n)
			s.done = true
			return null
		if n == null:
			s.done = true
			return null
	else:
		var z := WLTurned.new()
		z.job = s.job
		z.tint = s.tint
		z.dormant = s.get("dormant", false)
		e = z
	s.enemy = e
	spawn(e, s.at, s.yaw)
	if s.has("then"):
		(s.then as Callable).call(e)
	return e


static func _try_make(path: String) -> Node3D:
	if ResourceLoader.exists("res://%s.gd" % path) or ResourceLoader.exists("res://%s.tscn" % path):
		return Game.make(path)
	return null


func _remove(e: Enemy) -> void:
	for h in Game.player.hands:
		if h.gripping == e:
			e.release(h)
			h.gripping = null
	e.queue_free()


# --- Dying --------------------------------------------------------------------

func _note_fall() -> void:
	if is_inside_tree():
		_fell_at = Game.player.global_position


func safe_start() -> Transform3D:
	return start


## You wake where you were last safe. Your body gets up where you fell, and it
## is wearing your bag.
func retry(player: Player) -> void:
	WLHandle.drop_all(player)
	survival.patch_up()
	for s in spots:
		if s.enemy and is_instance_valid(s.enemy) and not s.enemy.is_dead() and not s.has("keep"):
			_remove(s.enemy)
			s.enemy = null
	start = safe_start()
	if _fell_at == Vector3.INF:
		return
	if is_instance_valid(_you):
		_remove(_you)
	_you = WLTurned.new()
	_you.job = &"salute"
	_you.tint = Color(0.75, 0.85, 0.7)
	spawn(_you, Vector3(_fell_at.x, 0, _fell_at.z), 0.0)
	var pack := player.pack
	if pack and pack.worn:
		pack.worn = false
		pack.freeze = true
		_you.set_meta("pack", pack)


func _carry_pack() -> void:
	if not is_instance_valid(_you) or not _you.has_meta("pack"):
		return
	var pack: Backpack = _you.get_meta("pack")
	if pack.held_by or pack.worn:
		_you.remove_meta("pack")
		return
	var chest: Vector3 = _you.sim.pos[&"UpperChest"]
	var back := -_you.global_basis.z
	pack.global_transform = Transform3D(Basis(Vector3.UP.cross(back), Vector3.UP, back), chest + back * 0.27 - Vector3(0, 0.12, 0))
	# Close enough to pull off its shoulders, or off the body.
	pack.collision_layer = 2
	if _you.is_dead():
		_you.remove_meta("pack")
		pack.collision_mask = 3
		pack.released(Vector3.ZERO, Vector3.ZERO)


# --- Words --------------------------------------------------------------------

## Plays a recorded line if there is one, and always shows the words.
func say(id: String, who: String, words: String, seconds := 0.0) -> void:
	var path := "res://audio/voice/%s.wav" % id
	if id != "" and ResourceLoader.exists(path):
		var p := AudioStreamPlayer.new()
		p.stream = load(path)
		add_child(p)
		p.finished.connect(p.queue_free)
		p.play()
		seconds = maxf(seconds, p.stream.get_length() + 0.4)
	elif Sfx._bank.has(&"static_loop") and who in ["MARSH", "PILOT", "RADIO"]:
		Sfx.play(&"handset", Game.player.camera.global_position, -10.0)
	_caption.text = "%s:  %s" % [who, words] if who != "" else words
	_caption_left = seconds if seconds > 0.0 else 1.6 + words.length() * 0.062
	_caption.visible = true


func _caption_step(dt: float) -> void:
	if not _caption.visible:
		return
	_caption_left -= dt
	if _caption_left <= 0.0:
		_caption.visible = false
		return
	var cam := Game.player.camera.global_transform
	var want := cam * Vector3(0, -0.34, -1.35)
	_caption.global_position = want if _caption.global_position.distance_to(want) > 2.0 else _caption.global_position.lerp(want, minf(1.0, dt * 7.0))
	_caption.global_basis = Basis.looking_at(_caption.global_position - cam.origin)


# --- Each step ----------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if Game.player == null or survival == null:
		return
	_mind_spots(dt)
	_carry_pack()
	var feet := Game.player.global_position
	var head := Game.player.camera.global_position
	var rate := 0.0 if _inside else ground_heat + rain * 0.35
	for h in hot:
		rate += float(h.rate) * clampf(1.0 - head.distance_to(h.at) / float(h.radius), 0.0, 1.0)
	survival.hot = rate
	survival.outdoors = not _inside
	step(dt, feet)


func step(_dt: float, _feet: Vector3) -> void:
	pass


func _process(dt: float) -> void:
	if Game.player == null or survival == null:
		return
	_weather_step(dt)
	_caption_step(dt)


## A lump of something on the wall you can read.
func sign_text(words: String, at: Vector3, yaw: float, points: int, color: Color, lit := true) -> Label3D:
	var l := Label3D.new()
	l.text = words
	l.font_size = mini(points * 2, 160)
	l.pixel_size = 0.0008 * points * 2.0 / l.font_size
	l.outline_size = 0
	l.modulate = color
	l.shaded = lit
	l.double_sided = false
	l.position = at
	l.rotation.y = yaw
	l.visibility_range_end = 30.0
	add_child(l)
	return l


func loose(item: Node3D, at: Vector3, yaw := 0.0, asleep := true) -> Node3D:
	if item == null:
		return null
	add_child(item)
	item.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	if item is RigidBody3D:
		(item as RigidBody3D).sleeping = asleep
	return item


func lamp_light(at: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.distance_fade_enabled = true
	l.distance_fade_begin = 14.0
	l.distance_fade_length = 4.0
	add_child(l)
	return l


## Random loot, different each game.
func find_any(kinds: Array[StringName]) -> Item:
	return WLItems.make(kinds[rng.randi() % kinds.size()])
