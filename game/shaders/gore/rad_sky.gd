class_name RadSky
extends Node3D
## Sky, haze, sunlight and falling ash for one level. Add it as a child and pick a look.
## Everything is rebuilt by setting `look`, and `radiation` can be changed every frame.

enum Look {DAY, NIGHT, FLIGHT, INDOORS, CLEAN}

@export var look := Look.DAY: set = set_look
## 0..1. Turns the haze green and thickens it. Feed it from the radiation meter.
@export_range(0.0, 1.0) var radiation := 0.0: set = set_radiation
## Black rain instead of ash.
@export var raining := false: set = set_raining
## Seconds between lightning strikes, or 0 for none.
@export var lightning_every := 0.0

const LOOKS := {
	Look.DAY: {
		sky = true, horizon = Color(0.86, 0.50, 0.24), zenith = Color(0.43, 0.27, 0.30), cloud = Color(0.33, 0.21, 0.20),
		glow = Color(1.0, 0.66, 0.34), aurora = 0.0, ambient = Color(0.62, 0.42, 0.36), ambient_energy = 0.55,
		sun = Color(1.0, 0.66, 0.38), sun_energy = 1.25, fog = Color(0.66, 0.37, 0.20), near = 4.0, far = 70.0, ash = 0.8,
	},
	Look.NIGHT: {
		sky = true, horizon = Color(0.23, 0.36, 0.16), zenith = Color(0.05, 0.10, 0.09), cloud = Color(0.07, 0.11, 0.07),
		glow = Color(0.45, 0.72, 0.26), aurora = 1.0, ambient = Color(0.24, 0.38, 0.24), ambient_energy = 0.32,
		sun = Color(0.50, 0.80, 0.42), sun_energy = 0.28, fog = Color(0.11, 0.19, 0.08), near = 1.5, far = 38.0, ash = 0.45,
	},
	Look.FLIGHT: {
		sky = true, horizon = Color(0.90, 0.56, 0.30), zenith = Color(0.48, 0.33, 0.36), cloud = Color(0.38, 0.25, 0.23),
		glow = Color(1.0, 0.72, 0.42), aurora = 0.0, ambient = Color(0.66, 0.48, 0.42), ambient_energy = 0.6,
		sun = Color(1.0, 0.72, 0.45), sun_energy = 1.4, fog = Color(0.72, 0.43, 0.25), near = 30.0, far = 420.0, ash = 0.9,
	},
	Look.INDOORS: {
		sky = false, horizon = Color(0.03, 0.035, 0.03), ambient = Color(0.30, 0.36, 0.32), ambient_energy = 0.16,
		sun = Color.BLACK, sun_energy = 0.0, fog = Color(0.035, 0.045, 0.032), near = 1.0, far = 22.0, ash = 0.0,
	},
	Look.CLEAN: {
		sky = true, horizon = Color(0.72, 0.76, 0.78), zenith = Color(0.36, 0.48, 0.62), cloud = Color(0.74, 0.76, 0.78),
		glow = Color(1.0, 0.93, 0.80), aurora = 0.0, ambient = Color(0.62, 0.68, 0.74), ambient_energy = 0.7,
		sun = Color(1.0, 0.92, 0.80), sun_energy = 1.3, fog = Color(0.68, 0.72, 0.74), near = 40.0, far = 400.0, ash = 0.0,
	},
}
const GREEN := Color(0.24, 0.42, 0.06)

var environment := Environment.new()
var sun := DirectionalLight3D.new()
var _dome := MeshInstance3D.new()
var _fall := MeshInstance3D.new()
var _sky_mat: ShaderMaterial
var _ash_mat: ShaderMaterial
var _rain_mat: ShaderMaterial
var _flash := 0.0
var _next_strike := 0.0


func _ready() -> void:
	environment.background_mode = Environment.BG_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_density = 1.0
	environment.fog_depth_curve = 0.7
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	sun.rotation_degrees = Vector3(-24, 32, 0)
	add_child(sun)

	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 32
	ball.rings = 16
	_sky_mat = GoreLook.make(&"sky")
	_dome.mesh = ball
	_dome.material_override = _sky_mat
	_dome.custom_aabb = AABB(Vector3.ONE * -5000, Vector3.ONE * 10000)
	add_child(_dome)

	_ash_mat = GoreLook.make(&"falling")
	_rain_mat = GoreLook.make(&"falling", {
		"tint": Color(0.05, 0.055, 0.05), "opacity": 0.6, "velocity": Vector3(0.6, -7.5, 0.2),
		"sway": 0.0, "size": 0.004, "stretch": 0.22, "box": 7.0})
	_fall.mesh = _flakes(520)
	_fall.custom_aabb = _dome.custom_aabb
	add_child(_fall)
	set_look(look)


func set_look(to: Look) -> void:
	look = to
	if not is_node_ready() and _sky_mat == null:
		return
	var s: Dictionary = LOOKS[look]
	_dome.visible = s.sky
	environment.background_color = s.horizon
	environment.ambient_light_color = s.ambient
	environment.ambient_light_energy = s.ambient_energy
	sun.visible = s.sun_energy > 0.0
	sun.light_color = s.sun
	sun.light_energy = s.sun_energy
	if s.sky:
		for key in ["horizon", "zenith", "cloud", "glow", "aurora"]:
			_sky_mat.set_shader_parameter(key, s[key])
		_sky_mat.set_shader_parameter("sun_dir", sun.basis.z)
	_ash_mat.set_shader_parameter("opacity", s.ash)
	# Rotor wash and heat drive the ash upward past the helicopter door.
	_ash_mat.set_shader_parameter("velocity", Vector3(0.9, 1.6, 0.5) if look == Look.FLIGHT else Vector3(0.25, -0.45, 0.1))
	set_raining(raining)
	set_radiation(radiation)


func set_radiation(to: float) -> void:
	radiation = clampf(to, 0.0, 1.0)
	if _sky_mat == null:
		return
	var s: Dictionary = LOOKS[look]
	var green := GREEN * (1.0 if s.sky else 0.45)
	environment.fog_light_color = (s.fog as Color).lerp(green, radiation * 0.75)
	environment.fog_depth_begin = lerpf(s.near, 0.3, radiation)
	environment.fog_depth_end = lerpf(s.far, minf(s.far, 16.0), radiation)
	environment.ambient_light_color = (s.ambient as Color).lerp(Color(0.42, 0.62, 0.22), radiation * 0.5)


func set_raining(to: bool) -> void:
	raining = to
	if _sky_mat == null:
		return
	_fall.material_override = _rain_mat if raining else _ash_mat
	_fall.visible = raining or LOOKS[look].ash > 0.0


## One strike, lighting the sky and everything under it for about a third of a second.
func strike() -> void:
	_flash = 1.0


func _process(dt: float) -> void:
	if lightning_every > 0.0:
		_next_strike -= dt
		if _next_strike < 0.0:
			_next_strike = lightning_every * randf_range(0.6, 1.5)
			strike()
	if _flash <= 0.0:
		return
	_flash = maxf(_flash - dt * 2.8, 0.0)
	# Two quick beats, then a fade.
	var v := _flash * (1.0 if _flash > 0.85 or _flash < 0.7 else 0.25)
	_sky_mat.set_shader_parameter("flash", v)
	var s: Dictionary = LOOKS[look]
	if s.sky:
		sun.light_energy = s.sun_energy + v * 3.0
		sun.light_color = (s.sun as Color).lerp(Color(0.8, 0.88, 1.0), v)


static func _flakes(count: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var homes := PackedFloat32Array()
	var index := PackedInt32Array()
	for i in count:
		var home := [rng.randf(), rng.randf(), rng.randf(), rng.randf()]
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			verts.append(Vector3(c.x, c.y, 0) * 0.5)
			uvs.append(c * 0.5 + Vector2(0.5, 0.5))
			homes.append_array(home)
		for k in [0, 1, 2, 0, 2, 3]:
			index.append(i * 4 + k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_CUSTOM0] = homes
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
		Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh
