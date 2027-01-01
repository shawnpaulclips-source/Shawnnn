class_name Fire
extends Node3D
## Flames on the floor, or stuck to something that burns. Hurts what stands in
## it and sets it alight. Burning things keep walking.

var radius := 1.1
var seconds := 16.0
## Set to make the fire ride on an enemy.
var on: Enemy

var _flames: CPUParticles3D
var _light: OmniLight3D
var _tick := 0.0
var _age := 0.0
var _sound: AudioStreamPlayer3D

static var _lights := 0


static func pool(where: Vector3, wide: float, lasts: float) -> Fire:
	var f := Fire.new()
	f.radius = wide
	f.seconds = lasts
	Weapon.world().add_child(f)
	f.global_position = where
	return f


## Sets one enemy alight. Lighting it again only makes it last longer.
static func ignite(e: Enemy, lasts := 9.0) -> void:
	for c in e.get_children():
		if c is Fire:
			c.seconds = maxf(c.seconds, c._age + lasts)
			return
	var f := Fire.new()
	f.on = e
	f.radius = 0.3
	f.seconds = lasts
	e.add_child(f)


func _ready() -> void:
	_flames = CPUParticles3D.new()
	_flames.amount = 34 if on == null else 16
	_flames.lifetime = 0.75
	_flames.local_coords = false
	_flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_flames.emission_box_extents = Vector3(radius * 0.75, 0.03, radius * 0.75) if on == null else Vector3(0.18, 0.55, 0.14)
	_flames.direction = Vector3.UP
	_flames.spread = 12.0
	_flames.gravity = Vector3(0, 1.6, 0)
	_flames.initial_velocity_min = 0.4
	_flames.initial_velocity_max = 1.1
	_flames.scale_amount_min = 0.6
	_flames.scale_amount_max = 1.7
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.34)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = GunFx.glow()
	m.vertex_color_use_as_albedo = true
	q.material = m
	_flames.mesh = q
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
	g.colors = PackedColorArray([Color(1.0, 0.75, 0.3, 0.0), Color(1.0, 0.55, 0.14, 0.7), Color(0.75, 0.13, 0.03, 0.45), Color(0.2, 0.03, 0.01, 0.0)])
	_flames.color_ramp = g
	add_child(_flames)
	# The whole view may only use a few lights, so at most two fires cast one.
	if _lights < 2:
		_lights += 1
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.5, 0.18)
		_light.omni_range = 5.0
		_light.position.y = 0.5
		add_child(_light)
	_sound = AudioStreamPlayer3D.new()
	var path := "res://audio/sfx/fire_loop.ogg"
	if ResourceLoader.exists(path):
		_sound.stream = load(path)
		_sound.volume_db = -6.0
		add_child(_sound)
		_sound.play()
	if on:
		position.y = 0.9


func _exit_tree() -> void:
	if _light:
		_lights -= 1
		_light = null


func _physics_process(dt: float) -> void:
	_age += dt
	if on:
		global_position = on.head_position() - Vector3(0, 0.55, 0)
		on.burn(dt)
	if _light:
		_light.light_energy = (2.2 + sin(_age * 23.0) * 0.4 + sin(_age * 9.1) * 0.5) * clampf(seconds - _age, 0.0, 1.0)
	if _age > seconds - 0.8:
		_flames.emitting = false
	if _age > seconds:
		queue_free()
		return
	_tick -= dt
	if _tick > 0.0 or on:
		return
	_tick = 0.25
	for e: Enemy in Weapon.enemies():
		var off := e.global_position - global_position
		if Vector2(off.x, off.z).length() < radius and absf(off.y) < 1.0:
			ignite(e)
	if is_instance_valid(Game.player):
		var off := Game.player.global_position - global_position
		if Vector2(off.x, off.z).length() < radius * 0.85 and absf(off.y) < 1.0:
			Game.player.hurt(4.0, global_position)
