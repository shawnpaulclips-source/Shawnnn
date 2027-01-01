class_name GunFx
extends Node3D
## Flashes, cases, bullet holes and ringing ears, all pooled. Made on first use
## and kept under the Game node, so it outlives levels.

const HOLES := 60
const CASES := 24

static var _me: GunFx

var _light: OmniLight3D
var _flare: MeshInstance3D
var _flare_mat: StandardMaterial3D
var _smoke: CPUParticles3D
var _dust: CPUParticles3D
var _lit := 0.0
var _holes: MultiMesh
var _next_hole := 0
var _cases: Array[RigidBody3D] = []
var _next_case := 0
var _deaf := 0.0
var _filter: AudioEffectLowPassFilter
var _whine: AudioStreamPlayer


static func me() -> GunFx:
	if not is_instance_valid(_me):
		_me = GunFx.new()
		_me.name = "GunFx"
		Game.add_child(_me)
	return _me


func _ready() -> void:
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.72, 0.38)
	_light.omni_range = 7.0
	_light.visible = false
	add_child(_light)
	_flare_mat = StandardMaterial3D.new()
	_flare_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flare_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flare_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flare_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flare_mat.albedo_texture = glow()
	_flare_mat.albedo_color = Color(1.0, 0.7, 0.35)
	_flare = MeshInstance3D.new()
	_flare.mesh = _star()
	_flare.material_override = _flare_mat
	_flare.visible = false
	add_child(_flare)
	_smoke = puff(Color(0.55, 0.53, 0.5, 0.22), 6, 0.7, 0.09)
	_dust = puff(Color(0.42, 0.39, 0.34, 0.5), 10, 0.5, 0.05)

	var quad := QuadMesh.new()
	quad.size = Vector2(0.035, 0.035)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = glow()
	mat.albedo_color = Color(0.015, 0.013, 0.012)
	mat.roughness = 1.0
	quad.material = mat
	_holes = MultiMesh.new()
	_holes.transform_format = MultiMesh.TRANSFORM_3D
	_holes.mesh = quad
	_holes.instance_count = HOLES
	_holes.visible_instance_count = 0
	var holder := MultiMeshInstance3D.new()
	holder.multimesh = _holes
	holder.custom_aabb = AABB(Vector3(-200, -20, -200), Vector3(400, 60, 400))
	add_child(holder)
	if is_instance_valid(Game.main):
		Game.level_changed.connect(func(_id: StringName) -> void: _holes.visible_instance_count = 0)
	_build_ears()


## A soft round blob used for flashes, smoke, fire and bullet holes.
static func glow() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


## Two crossed cards along the barrel and one across it.
static func _star() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for card: Array in [[Vector3.RIGHT, Vector3.FORWARD, 0.06, 0.20], [Vector3.UP, Vector3.FORWARD, 0.06, 0.20],
			[Vector3.RIGHT, Vector3.UP, 0.11, 0.11]]:
		var u: Vector3 = card[0] * card[2]
		var v: Vector3 = card[1] * card[3]
		var c: Vector3 = v * 0.6 if card[1] == Vector3.FORWARD else Vector3.ZERO
		for i: int in [0, 1, 2, 0, 2, 3]:
			var q: Vector2 = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)][i]
			st.set_uv(q * 0.5 + Vector2(0.5, 0.5))
			st.add_vertex(c + u * q.x + v * q.y)
	return st.commit()


func puff(color: Color, amount: int, life: float, grain: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = life
	p.spread = 25.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.3
	p.damping_min = 2.0
	p.damping_max = 3.0
	p.gravity = Vector3(0, 0.15, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	var q := QuadMesh.new()
	q.size = Vector2(grain, grain)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = glow()
	m.vertex_color_use_as_albedo = true
	q.material = m
	p.mesh = q
	p.color = color
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	p.color_ramp = fade
	add_child(p)
	return p


static func flash(where: Vector3, dir: Vector3, strength: float) -> void:
	var f := me()
	f._lit = 0.045
	f._light.global_position = where + dir * 0.1
	f._light.light_energy = 2.0 + strength * 14.0
	f._light.visible = true
	f._flare.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
		.rotated(dir, randf() * TAU).scaled(Vector3.ONE * (0.6 + strength * 3.0)), where)
	f._flare.visible = true
	f._smoke.global_position = where
	f._smoke.direction = dir
	f._smoke.restart()


static func hole(where: Vector3, normal: Vector3) -> void:
	var f := me()
	var side := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
	f._holes.set_instance_transform(f._next_hole,
		Transform3D(Basis(side, normal.cross(side), normal).rotated(normal, randf() * TAU), where + normal * 0.003))
	f._next_hole = (f._next_hole + 1) % HOLES
	f._holes.visible_instance_count = maxi(f._holes.visible_instance_count, f._next_hole)
	f._dust.global_position = where
	f._dust.direction = normal
	f._dust.restart()
	Sfx.play(&"bullet_hit", where, -6.0)


## Throws out an empty case. The same few bodies are used over and over.
static func casing(gun: Weapon, where: Vector3, caliber: StringName) -> void:
	var f := me()
	var b: RigidBody3D
	if f._cases.size() < CASES:
		b = RigidBody3D.new()
		b.collision_layer = 0
		b.collision_mask = 1
		var c := CollisionShape3D.new()
		var s := SphereShape3D.new()
		s.radius = 0.006
		c.shape = s
		b.add_child(c)
		b.add_child(MeshInstance3D.new())
		f.add_child(b)
		f._cases.append(b)
	else:
		b = f._cases[f._next_case]
	f._next_case = (f._next_case + 1) % CASES
	(b.get_child(1) as MeshInstance3D).mesh = _case_mesh(caliber)
	var out := gun.global_basis.orthonormalized()
	b.global_transform = Transform3D(out, where)
	b.linear_velocity = out * Vector3(randf_range(1.2, 2.0), randf_range(0.8, 1.6), randf_range(0.0, 0.6))
	b.angular_velocity = Vector3(randfn(0, 15), randfn(0, 15), randfn(0, 15))


static var _case_meshes: Dictionary[StringName, Mesh] = {}


static func _case_mesh(caliber: StringName) -> Mesh:
	if not _case_meshes.has(caliber):
		var s: Vector2 = {&"9mm": Vector2(0.0049, 0.019), &"556": Vector2(0.0048, 0.045), &"357": Vector2(0.005, 0.033),
			&"308": Vector2(0.006, 0.051), &"12g": Vector2(0.0105, 0.062)}.get(caliber, Vector2(0.013, 0.06))
		var c := CylinderMesh.new()
		c.top_radius = s.x
		c.bottom_radius = s.x
		c.height = s.y
		c.radial_segments = 10
		c.rings = 1
		c.material = Props._mat(Color(0.45, 0.03, 0.02), 0.5) if caliber == &"12g" else Props._mat(Color(0.7, 0.5, 0.2), 0.3, 0.9)
		_case_meshes[caliber] = c
	return _case_meshes[caliber]


# --- Ears ---------------------------------------------------------------------

func _build_ears() -> void:
	# Everything played through Sfx goes dull. The whine itself does not.
	var bus := AudioServer.bus_count
	AudioServer.add_bus(bus)
	AudioServer.set_bus_name(bus, "World")
	_filter = AudioEffectLowPassFilter.new()
	_filter.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(bus, _filter)
	for p in Sfx.get_children():
		if p is AudioStreamPlayer3D:
			p.bus = &"World"
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = 22050
	wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
	# A whole number of cycles of both tones, so the loop has no click.
	var n := 2205
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / 22050.0
		data.encode_s16(i * 2, int(5200.0 * (sin(TAU * 4100.0 * t) + 0.5 * sin(TAU * 5230.0 * t))))
	wave.data = data
	wave.loop_end = n
	_whine = AudioStreamPlayer.new()
	_whine.stream = wave
	_whine.volume_db = -80.0
	add_child(_whine)


## A shot close to your head leaves your ears ringing and everything dull.
static func ring_ears(from: Vector3, loudness: float) -> void:
	if loudness < 50.0 or not is_instance_valid(Game.player):
		return
	var far := Game.player.camera.global_position.distance_to(from)
	var f := me()
	f._deaf = clampf(f._deaf + loudness / 400.0 * clampf(1.6 - far * 0.4, 0.0, 1.0), 0.0, 1.0)
	if not f._whine.playing:
		f._whine.play()


func _process(dt: float) -> void:
	_lit -= dt
	if _lit <= 0.0:
		_light.visible = false
		_flare.visible = false
	if _deaf > 0.0:
		_deaf = maxf(0.0, _deaf - dt * 0.16)
		_filter.cutoff_hz = lerpf(20000.0, 700.0, sqrt(_deaf))
		_whine.volume_db = linear_to_db(maxf(0.0001, _deaf * 0.16))
		if _deaf == 0.0:
			_whine.stop()
