class_name HoldingRoom
extends Level
## A holding cell with one zombie and a bell for the next: the place to test
## fighting, and a working example of a level.

const W := 6.4
const D := 7.6
const H := 2.9

var table_top := Vector3(1.9, 0.82, -0.6)
var zombie: Zombie
var zombie_start := Vector3(0, 0, -2.5)

var _tube: OmniLight3D
var _tube_mat: StandardMaterial3D
var _alarm: OmniLight3D
var _alarm_mat: StandardMaterial3D
var _bell: Node3D
var _bell_mat: StandardMaterial3D
var _pressed := false
var _time := 0.0
var _flicker := 0.0


func _ready() -> void:
	start = Transform3D(Basis.IDENTITY, Vector3(0, 0, 2.2))
	_sky()
	var wall := grime(Color(0.34, 0.35, 0.30), Color(0.10, 0.075, 0.05), Color(0.16, 0.22, 0.17), 1.15)
	var ground := grime(Color(0.20, 0.195, 0.18), Color(0.05, 0.04, 0.035), Color.BLACK, -1.0, 0.8, 0.45)
	var roof := grime(Color(0.20, 0.20, 0.18), Color(0.05, 0.05, 0.045), Color.BLACK, -1.0)
	var steel := grime(Color(0.30, 0.31, 0.31), Color(0.19, 0.085, 0.035), Color(0.3, 0.3, 0.3), -1.0, 0.0, 0.45, 0.7, 1.6)
	var dark := grime(Color(0.11, 0.115, 0.115), Color(0.14, 0.06, 0.03), Color.BLACK, -1.0, 0.0, 0.5, 0.6, 1.4)

	block(Vector3(W, 0.2, D), Vector3(0, -0.1, 0), ground)
	block(Vector3(W, 0.2, D), Vector3(0, H + 0.1, 0), roof)
	block(Vector3(0.2, H, D), Vector3(-W / 2 - 0.1, H / 2, 0), wall)
	block(Vector3(0.2, H, D), Vector3(W / 2 + 0.1, H / 2, 0), wall)
	block(Vector3(W, H, 0.2), Vector3(0, H / 2, -D / 2 - 0.1), wall)
	block(Vector3(W, H, 0.2), Vector3(0, H / 2, D / 2 + 0.1), wall)

	# Blast door the dead came through.
	block(Vector3(1.5, 2.25, 0.08), Vector3(0, 1.12, -D / 2 + 0.05), steel)
	for s in [-1.0, 1.0]:
		block(Vector3(0.16, 2.4, 0.2), Vector3(s * 0.83, 1.2, -D / 2 + 0.08), dark)
		block(Vector3(0.1, 0.1, 0.14), Vector3(s * 0.45, 1.75, -D / 2 + 0.12), dark)
		block(Vector3(0.1, 0.1, 0.14), Vector3(s * 0.45, 0.5, -D / 2 + 0.12), dark)
	block(Vector3(1.82, 0.16, 0.2), Vector3(0, 2.42, -D / 2 + 0.08), dark)
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.14
	wheel.outer_radius = 0.18
	Props._add(self, wheel, dark, Vector3(0, 1.15, -D / 2 + 0.16), Vector3(PI / 2, 0, 0))
	Props._add(self, Props._box(0.32, 0.03, 0.03), dark, Vector3(0, 1.15, -D / 2 + 0.15), Vector3(0, 0, 0.5))
	Props._add(self, Props._box(0.03, 0.32, 0.03), dark, Vector3(0, 1.15, -D / 2 + 0.15), Vector3(0, 0, 0.5))

	# Steel table.
	block(Vector3(0.75, 0.04, 1.6), table_top - Vector3(0, 0.02, 0), steel)
	for x in [-0.32, 0.32]:
		for z in [-0.72, 0.72]:
			block(Vector3(0.05, 0.78, 0.05), Vector3(table_top.x + x, 0.39, table_top.z + z), dark)
	block(Vector3(0.66, 0.02, 1.44), Vector3(table_top.x, 0.22, table_top.z), steel)

	# Lockers, one hanging open.
	for i in 4:
		var z := -2.5 + i * 0.47
		block(Vector3(0.5, 1.95, 0.45), Vector3(-W / 2 + 0.25, 0.975, z), dark)
		if i != 2:
			Props._add(self, Props._box(0.02, 1.85, 0.41), steel, Vector3(-W / 2 + 0.51, 0.975, z))
		for k in 4:
			Props._add(self, Props._box(0.01, 0.012, 0.22), dark, Vector3(-W / 2 + 0.524, 1.66 - k * 0.035, z))
	Props._add(self, Props._box(0.02, 1.85, 0.41), steel, Vector3(-W / 2 + 0.68, 0.975, -1.37), Vector3(0, 1.1, 0))

	# Pipes and a cable tray overhead.
	for p in [[0.05, -1.2, 0.0], [0.035, -1.35, 0.06], [0.07, 2.4, -0.02]]:
		Props._add(self, Props._can(p[0], D), steel, Vector3(p[1], H - 0.14 + p[2], 0), Vector3(PI / 2, 0, 0))
	block(Vector3(0.12, H, 0.12), Vector3(W / 2 - 0.1, H / 2, -2.9), steel)
	for x in [-1.6, 1.6]:
		block(Vector3(0.18, 0.14, D), Vector3(x * 1.35, H - 0.07, 0), dark)

	_lights()
	_bell_button(steel)
	_signs()


func grime(base: Color, dirt: Color, stripe: Color, top: float, tile := 0.0, rough := 0.85,
		metal := 0.0, scale_by := 0.35) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/grime.gdshader")
	var values := {"noise_tex": ZombieModel.noise(), "base": base, "dirt": dirt, "stripe": stripe,
		"stripe_top": top, "tile": tile, "rough": rough, "metal": metal, "scale": scale_by}
	for p in values:
		m.set_shader_parameter(p, values[p])
	return m


func block(size: Vector3, at: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b
	body.add_child(c)
	Props._add(body, Props._box(size.x, size.y, size.z), mat, Vector3.ZERO)
	add_child(body)


func _sky() -> void:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.012, 0.008)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.42, 0.50, 0.36)
	e.ambient_light_energy = 0.45
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.fog_enabled = true
	e.fog_light_color = Color(0.10, 0.13, 0.06)
	e.fog_density = 0.035
	var w := WorldEnvironment.new()
	w.environment = e
	add_child(w)


func _lights() -> void:
	_tube_mat = Props._mat(Color(0.9, 1.0, 0.8))
	_tube_mat.emission_enabled = true
	_tube_mat.emission = Color(0.82, 1.0, 0.66)
	Props._add(self, Props._can(0.018, 1.15), _tube_mat, Vector3(0.2, H - 0.12, -0.3), Vector3(PI / 2, 0, 0))
	Props._add(self, Props._box(0.14, 0.05, 1.25), Props._mat(Color(0.25, 0.26, 0.22)), Vector3(0.2, H - 0.06, -0.3))
	_tube = OmniLight3D.new()
	_tube.position = Vector3(0.2, H - 0.35, -0.3)
	_tube.light_color = Color(0.80, 1.0, 0.64)
	_tube.omni_range = 7.5
	_tube.omni_attenuation = 1.1
	add_child(_tube)
	_alarm_mat = Props._mat(Color(0.5, 0.02, 0.02), 0.2)
	_alarm_mat.emission_enabled = true
	_alarm_mat.emission = Color(1.0, 0.04, 0.02)
	Props._add(self, Props._can(0.06, 0.1, 0.045), _alarm_mat, Vector3(0, 2.6, -D / 2 + 0.1), Vector3(PI / 2, 0, 0))
	_alarm = OmniLight3D.new()
	_alarm.position = Vector3(0, 2.5, -D / 2 + 0.4)
	_alarm.light_color = Color(1.0, 0.07, 0.03)
	_alarm.omni_range = 6.5
	add_child(_alarm)


func _bell_button(steel: Material) -> void:
	_bell = Node3D.new()
	_bell.position = Vector3(W / 2 - 0.03, 1.2, 1.9)
	add_child(_bell)
	Props._add(_bell, Props._box(0.06, 0.2, 0.2), steel, Vector3.ZERO)
	_bell_mat = Props._mat(Color(0.55, 0.03, 0.02), 0.35)
	_bell_mat.emission_enabled = true
	_bell_mat.emission = Color(0.8, 0.05, 0.02)
	Props._add(_bell, Props._can(0.06, 0.05), _bell_mat, Vector3(-0.05, 0, 0), Vector3(0, 0, PI / 2))
	label("LET ANOTHER ONE IN", Vector3(W / 2 - 0.012, 1.42, 1.9), -PI / 2, 34, Color(0.85, 0.78, 0.55))


func _signs() -> void:
	label("THE HEAD.\nONLY THE HEAD.", Vector3(-W / 2 + 0.012, 1.75, 0.55), PI / 2, 150, Color(0.30, 0.012, 0.012))
	label("GRIP  close your fist, grab, hold\nHIP  grab here for the knife\nA or X  flip the knife\nOVER YOUR SHOULDER  take the pack off\nYELLOW RING  pull to open the pack\nTRIGGER  flashlight\n\nBrace the body with one hand.\nPull the limb with the other.",
		Vector3(W / 2 - 0.012, 1.55, 0.9), -PI / 2, 30, Color(0.80, 0.77, 0.62))


func label(text: String, at: Vector3, yaw: float, size: int, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size * 2
	l.pixel_size = 0.0008
	l.outline_size = 0
	l.modulate = color
	l.shaded = true
	l.double_sided = false
	l.position = at
	l.rotation.y = yaw
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	add_child(l)


func begin(_player: Player) -> void:
	var loose := [Flashlight.new(), Props.magazine(), Props.magazine(), Props.bandage()]
	for i in loose.size():
		add_child(loose[i])
		loose[i].global_position = table_top + Vector3(-0.15 + 0.1 * (i % 2), 0.12, 0.55 - i * 0.3)
	next_zombie()
	Sfx.loop(&"room_ambience_loop", self, -10.0)


func retry(_player: Player) -> void:
	if zombie:
		zombie.queue_free()
		zombie = null
	next_zombie()


func next_zombie() -> void:
	# One at a time here: a new one only comes when the last is finished.
	if zombie:
		if not zombie.is_dead():
			return
		for g in zombie.grips.keys():
			g.gripping = null
		zombie.queue_free()
	zombie = spawn(Zombie.new(), zombie_start)


func _physics_process(_dt: float) -> void:
	press_check(Game.player.hands)


func _process(dt: float) -> void:
	_time += dt
	_flicker -= dt
	if _flicker < -0.08:
		_flicker = randf_range(0.03, 2.8)
	var on := 0.25 if _flicker < 0.0 else 1.0
	_tube.light_energy = 2.3 * on
	_tube_mat.emission_energy_multiplier = 1.6 * on
	# Red for one second in every three.
	var red := smoothstep(0.0, 0.25, fposmod(_time, 3.0)) * (1.0 - smoothstep(0.75, 1.0, fposmod(_time, 3.0)))
	_alarm.light_energy = 3.2 * red
	_alarm_mat.emission_energy_multiplier = 0.2 + 3.0 * red


func press_check(hands: Array[Hand]) -> void:
	var near := false
	for h in hands:
		near = near or h.global_position.distance_to(_bell.global_position + Vector3(-0.06, 0, 0)) < 0.1
	if near and not _pressed:
		next_zombie()
		for h in hands:
			h.buzz(0.6, 0.1)
	_pressed = near
	_bell.get_child(1).position.x = -0.03 if near else -0.05
