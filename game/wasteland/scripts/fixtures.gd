class_name WLFixtures
## Small things that do something: taps, phones, keyholes, fires and buttons.


## Runs brown, then red, then clear.
class Tap extends Node3D:
	var on := false
	var ran := 0.0
	var _stream: MeshInstance3D
	var _mat: StandardMaterial3D
	var _sound: AudioStreamPlayer3D
	var _handle: WLHandle
	var _drop := 0.25

	static func make(into: Node3D, at: Transform3D, drop := 0.25) -> Tap:
		var t := Tap.new()
		t.transform = at
		t._drop = drop
		into.add_child(t)
		return t

	func _ready() -> void:
		var wb := WLBuild.new()
		wb.rooms = [AABB(Vector3.ONE * -2, Vector3.ONE * 4)]
		var steel := Color(1.2, 1.2, 1.15, 0.25)
		wb.tube([Vector3(0, -0.02, 0), Vector3(0, 0.16, 0), Vector3(0, 0.2, 0.05), Vector3(0, 0.17, 0.14)], [0.014, 0.012, 0.012, 0.011], &"metal", steel, 7)
		wb.tube([Vector3(0.07, 0, 0), Vector3(0.07, 0.05, 0)], [0.012, 0.018], &"metal", steel, 7)
		wb.finish(self)
		_mat = Props._mat(Color(0.3, 0.18, 0.06, 0.75), 0.05)
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_stream = Props._add(self, Props._can(0.007, _drop), _mat, Vector3(0, 0.16 - _drop * 0.5, 0.14))
		_stream.visible = false
		_sound = WLSounds.at(&"tap_loop", self, -6.0, 9.0, false)
		_handle = WLHandle.new()
		_handle.position = Vector3(0.07, 0.04, 0)
		_handle.reach = Vector3(0.05, 0.06, 0.05)
		_handle.taken = func(_h: Node3D) -> void: turn()
		add_child(_handle)

	func turn() -> void:
		on = not on
		_stream.visible = on
		if on:
			_sound.play()
		else:
			_sound.stop()
			ran = minf(ran, 9.0)

	func is_clear() -> bool:
		return ran > 9.0

	func _physics_process(dt: float) -> void:
		if not on:
			return
		ran += dt
		var c := Color(0.3, 0.17, 0.05, 0.85)
		if ran > 4.0:
			c = c.lerp(Color(0.34, 0.01, 0.01, 0.9), clampf((ran - 4.0), 0.0, 1.0))
		if ran > 8.0:
			c = c.lerp(Color(0.75, 0.85, 0.85, 0.35), clampf((ran - 8.0), 0.0, 1.0))
		_mat.albedo_color = c
		var mouth := to_global(Vector3(0, 0.05, 0.14))
		for h in Game.player.hands:
			var near := h.global_position.distance_to(mouth) < 0.14
			if near and is_clear() and h.item == null and WLSurvival.current:
				WLSurvival.current.wash(dt)
			if h.item and h.item.get_meta("food_kind", "") == "water" and h.item.global_position.distance_to(mouth) < 0.2 and h.item.global_basis.y.y > 0.7:
				var left: float = minf(1.0, float(h.item.get_meta("left", 1.0)) + dt * 0.4)
				if left < 1.0 or h.item.get_meta("left", 1.0) < 1.0:
					h.item.set_meta("left", left)
					h.item.mass = 0.1 + left * 0.5
					h.item.title = "Tap water"
					h.item.set_meta("eat", {"thirst": 45.0, "rad": 2.0 if is_clear() else 18.0, "time": 4.0, "vessel": true, "dirty": not is_clear()})


## Flame you can cook over.
class Campfire extends Node3D:
	var _light: OmniLight3D
	var _bits: CPUParticles3D

	func _ready() -> void:
		add_to_group("fire")
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.5, 0.16)
		_light.omni_range = 5.0
		_light.position.y = 0.4
		add_child(_light)
		_bits = CPUParticles3D.new()
		_bits.amount = 18
		_bits.lifetime = 0.7
		_bits.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_bits.emission_sphere_radius = 0.14
		_bits.direction = Vector3.UP
		_bits.spread = 12.0
		_bits.gravity = Vector3(0, 0.8, 0)
		_bits.initial_velocity_min = 0.3
		_bits.initial_velocity_max = 0.7
		var shrink := Curve.new()
		shrink.add_point(Vector2(0, 1))
		shrink.add_point(Vector2(1, 0.05))
		_bits.scale_amount_curve = shrink
		var q := QuadMesh.new()
		q.size = Vector2(0.16, 0.24)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.vertex_color_use_as_albedo = true
		var g := GradientTexture2D.new()
		g.fill = GradientTexture2D.FILL_RADIAL
		g.fill_from = Vector2(0.5, 0.6)
		g.fill_to = Vector2(0.5, 0.0)
		g.width = 32
		g.height = 32
		g.gradient = Gradient.new()
		g.gradient.colors = PackedColorArray([Color(1, 0.75, 0.3, 1), Color(0.8, 0.12, 0.0, 0)])
		m.albedo_texture = g
		q.material = m
		_bits.mesh = q
		add_child(_bits)

	func _process(_dt: float) -> void:
		var t := Time.get_ticks_msec() * 0.001
		_light.light_energy = 1.7 + sin(t * 11.0) * 0.25 + sin(t * 23.0) * 0.2


## Rings until somebody answers it.
class Phone extends Item:
	var ringing := true
	var level: WLLevel
	var _wait := 0.0
	var _screen: StandardMaterial3D

	func _ready() -> void:
		title = "Phone"
		size = Vector3(0.07, 0.012, 0.145)
		mass = 0.18
		box(size)
		Props._add(self, Props._box(0.07, 0.01, 0.145), Props._mat(Color(0.03, 0.03, 0.035), 0.2), Vector3.ZERO)
		_screen = Props._mat(Color(0.1, 0.12, 0.14), 0.1)
		_screen.emission_enabled = true
		_screen.emission = Color(0.55, 0.75, 0.8)
		Props._add(self, Props._box(0.062, 0.002, 0.13), _screen, Vector3(0, 0.005, 0))
		var l := Label3D.new()
		l.text = "MOM\ncalling"
		l.font_size = 48
		l.pixel_size = 0.0004
		l.outline_size = 0
		l.modulate = Color(0.02, 0.03, 0.04)
		l.position.y = 0.0068
		l.rotation.x = -PI / 2
		add_child(l)

	func use() -> void:
		if ringing:
			ringing = false
			Sfx.play(&"handset", global_position)
			level.say("M06", "MOM", "It's Mom. They closed the highway. Call me when you get this. Please.")
			_screen.emission_energy_multiplier = 0.15

	func _physics_process(dt: float) -> void:
		_wait -= dt
		if ringing and _wait <= 0.0:
			_wait = 3.2
			Sfx.play(&"phone_ring", global_position, -2.0, 0.0)
			if held_by:
				Game.noise(global_position, 9.0)
				held_by.buzz(0.6, 0.5)


## Something you press with a finger or a fist.
class Press extends Node3D:
	signal pressed
	var reach := 0.07
	var _down := true

	func _physics_process(_dt: float) -> void:
		var near := false
		for h in Game.player.hands:
			near = near or h.global_position.distance_to(global_position) < reach
		if near and not _down:
			for h in Game.player.hands:
				h.buzz(0.5, 0.05)
			pressed.emit()
		_down = near


## Put your eye to it. Now and then something is already looking back.
class Keyhole extends Node3D:
	var _eye: Node3D
	var _looking := false
	var _seen := 0

	func _ready() -> void:
		Props._add(self, Props._can(0.014, 0.004), Props._mat(Color(0.5, 0.38, 0.16), 0.3, 0.9), Vector3(0, 0, 0.001), Vector3(PI / 2, 0, 0))
		Props._add(self, Props._can(0.008, 0.005), Props._mat(Color(0.005, 0.004, 0.004), 1.0), Vector3(0, 0, 0.0015), Vector3(PI / 2, 0, 0))
		_eye = Node3D.new()
		add_child(_eye)
		var white := Props._mat(Color(0.75, 0.68, 0.5), 0.1)
		white.emission_enabled = true
		white.emission = Color(0.3, 0.26, 0.16)
		Props._add(_eye, Props._can(0.0072, 0.005), white, Vector3(0, 0, 0.002), Vector3(PI / 2, 0, 0))
		Props._add(_eye, Props._can(0.0036, 0.005), Props._mat(Color(0.35, 0.05, 0.02), 0.1), Vector3(0, 0, 0.0022), Vector3(PI / 2, 0, 0))
		Props._add(_eye, Props._can(0.0016, 0.005), Props._mat(Color.BLACK, 0.1), Vector3(0, 0, 0.0024), Vector3(PI / 2, 0, 0))
		_eye.visible = false

	func _physics_process(_dt: float) -> void:
		var near := Game.player.camera.global_position.distance_to(global_position) < 0.38
		if near and not _looking:
			_seen += 1
			if _seen == 1 or randf() < 0.4:
				_eye.visible = true
				Sfx.play(&"heartbeat", global_position, 2.0)
				get_tree().create_timer(0.9).timeout.connect(func() -> void:
					_eye.visible = false
					Sfx.play(&"zombie_idle", global_position, -6.0))
		_looking = near


## Plays upstairs until you are close enough to see it.
class MusicBox extends Node3D:
	var _tune: AudioStreamPlayer3D
	var _dancer: Node3D
	var _done := false
	var _speed := 1.0

	func _ready() -> void:
		Props._add(self, Props._box(0.16, 0.07, 0.11), Props._mat(Color(0.3, 0.07, 0.08), 0.35), Vector3(0, 0.035, 0))
		Props._add(self, Props._box(0.16, 0.006, 0.11), Props._mat(Color(0.3, 0.07, 0.08), 0.35), Vector3(0, 0.11, -0.065), Vector3(1.25, 0, 0))
		_dancer = Node3D.new()
		_dancer.position = Vector3(0, 0.07, 0)
		add_child(_dancer)
		var pale := Props._mat(Color(0.8, 0.72, 0.66), 0.4)
		Props._add(_dancer, Props._can(0.004, 0.03), pale, Vector3(0, 0.015, 0))
		Props._add(_dancer, Props._can(0.022, 0.012, 0.005), pale, Vector3(0, 0.034, 0))
		Props._add(_dancer, Props._can(0.005, 0.03), pale, Vector3(0.0, 0.053, 0))
		_tune = WLSounds.at(&"music_box_loop", self, 2.0, 16.0)

	func _process(dt: float) -> void:
		_dancer.rotation.y += dt * 2.2 * _speed
		var me := Game.player.camera.global_position
		if not _done and global_position.distance_to(me) < 2.8 and absf(me.y - global_position.y - 0.9) < 1.1:
			_done = true
			Sfx.play(&"music_box_winddown", global_position, 2.0, 0.0)
		if _done:
			_speed = move_toward(_speed, 0.0, dt * 0.4)
			_tune.pitch_scale = maxf(0.05, _speed)
			if _speed <= 0.05:
				_tune.stop()
