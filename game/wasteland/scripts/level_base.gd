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

var look := RadSky.Look.DAY
var sky: RadSky
var _sun_full := 1.0
var _ambient_full := 0.5
var _raining := false
var _rain_sound: AudioStreamPlayer
var _weather := 130.0
var _bolt := 8.0
var _thunder := -1.0
var _dim := 0.0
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
	_raise_all()


func _exit_tree() -> void:
	if Game.player:
		WLHandle.drop_all(Game.player)


# --- Sky and weather ----------------------------------------------------------

func _make_sky() -> void:
	sky = RadSky.new()
	sky.look = look
	add_child(sky)
	var s: Dictionary = RadSky.LOOKS[look]
	_sun_full = s.sun_energy
	# Night is dark, but you still have to find the breaker.
	var lift := 1.8 if look == RadSky.Look.NIGHT else 1.0
	_ambient_full = s.ambient_energy * lift
	var m := WLBuild.material()
	m.set_shader_parameter("sun_dir", sky.sun.basis.z)
	m.set_shader_parameter("sun_color", s.sun)
	m.set_shader_parameter("sky_color", (s.horizon as Color).lerp(s.ambient, 0.5) * lift)
	_rain_sound = AudioStreamPlayer.new()
	if Sfx._bank.has(&"rain_loop"):
		_rain_sound.stream = Sfx._bank[&"rain_loop"][0]
		_rain_sound.stream.loop = true
	_rain_sound.volume_db = -60.0
	add_child(_rain_sound)


func is_inside(at: Vector3) -> bool:
	for a in insides:
		if a.has_point(at):
			return true
	return false


func _weather_step(dt: float) -> void:
	var head := Game.player.camera.global_position
	var in_now := is_inside(head)
	if in_now != _inside:
		_inside = in_now
		sky._fall.visible = not in_now and RadSky.LOOKS[look].ash > 0.0
	if storms:
		_weather -= dt
		if _weather <= 0.0:
			_weather = 85.0 if not _raining else 170.0
			_raining = not _raining
			if _raining:
				_rain_sound.play()
	rain = move_toward(rain, 1.0 if _raining else 0.0, dt * 0.12)
	if sky.raining != (rain > 0.25):
		sky.raining = rain > 0.25
		sky._fall.visible = not _inside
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
	_dim = move_toward(_dim, 1.0 if in_now else 0.0, dt * 2.0)
	var day := 1.0 - rain * 0.45
	var flash := sky._flash
	# People and things indoors get no sun. Walls work that out for themselves.
	sky.sun.light_energy = (_sun_full * day + flash * 3.0) * (1.0 - _dim * 0.94)
	sky.environment.ambient_light_energy = _ambient_full * day * lerpf(1.0, 0.8, _dim)
	sky.radiation = clampf(survival.radiation / 100.0 * 0.35 + survival.hot * 0.12 + rain * 0.15, 0.0, 1.0)
	var m := WLBuild.material()
	m.set_shader_parameter("sun", _sun_full * day * 0.8 + flash * 2.5)
	m.set_shader_parameter("wet", rain)
	if _crowd:
		_crowd.visible = flash > 0.3 and _crowd_shown > 0


## One white second. The first time it shows you who is standing in the road.
func lightning() -> void:
	_bolt = rng.randf_range(9.0, 22.0)
	sky.strike()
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


## Makes everybody behind the fade, because making a body takes long enough to
## stutter. They stay parked, costing nothing, until the player gets near.
func _raise_all() -> void:
	for s in spots:
		if s.enemy == null and not s.done and not s.has("late"):
			var e := raise(s)
			if e is Zombie:
				# Let it settle into its pose before anyone can see it.
				for k in 120:
					e._physics_process(1.0 / 72.0)
			if e:
				_park(s, true)


func _park(s: Dictionary, parked: bool) -> void:
	var e: Enemy = s.enemy
	s.parked = parked
	e.visible = not parked
	e.process_mode = Node.PROCESS_MODE_DISABLED if parked else Node.PROCESS_MODE_INHERIT
	if parked:
		e.remove_from_group("enemies")
	elif not e.is_in_group("enemies"):
		e.add_to_group("enemies")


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
		if s.done or s.enemy == null:
			continue
		if not is_instance_valid(s.enemy):
			s.done = true
			continue
		var e: Enemy = s.enemy
		var far := (e.global_position if not s.get("parked", false) else s.at as Vector3).distance_to(me)
		if s.get("parked", false):
			if awake < MOST_AWAKE and far < s.near and (not s.has("when") or (s.when as Callable).call()):
				awake += 1
				_park(s, false)
		elif e.is_dead():
			if far > 18.0:
				_remove(e)
				s.done = true
		elif far > s.near + 14.0 and not s.has("keep"):
			_park(s, true)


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


## Is anybody still up inside this space, seen or not?
func occupied(where: AABB, frame := Transform3D.IDENTITY) -> bool:
	var back := frame.affine_inverse()
	for s in spots:
		if not s.done and s.enemy != null and is_instance_valid(s.enemy) and not s.enemy.is_dead() and not s.enemy.has_meta("friend") \
				and where.has_point(back * (s.enemy.global_position as Vector3)):
			return true
	return false


func safe_start() -> Transform3D:
	return start


## You wake where you were last safe. Your body gets up where you fell, and it
## is wearing your bag.
func retry(player: Player) -> void:
	WLHandle.drop_all(player)
	survival.patch_up()
	for s in spots:
		if s.enemy != null and is_instance_valid(s.enemy) and not s.enemy.is_dead() and not s.has("keep"):
			_remove(s.enemy)
			s.enemy = null
	_raise_all()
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
	near_only(item)
	item.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	if item is RigidBody3D:
		(item as RigidBody3D).sleeping = asleep
	return item


## Small things are not worth drawing from across the street.
static func near_only(item: Node, reach := 12.0) -> void:
	for m in item.find_children("*", "GeometryInstance3D", true, false):
		(m as GeometryInstance3D).visibility_range_end = reach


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
