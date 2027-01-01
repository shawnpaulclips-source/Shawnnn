class_name Flashlight
extends Item

var lamp: SpotLight3D
var _dust: CPUParticles3D
var _lens: StandardMaterial3D


func _ready() -> void:
	title = "Flashlight"
	mass = 0.3
	size = Vector3(0.045, 0.045, 0.17)
	hold = Transform3D.IDENTITY
	var black := Props._mat(Color(0.08, 0.08, 0.085), 0.4, 0.5)
	Props._add(self, Props._can(0.016, 0.12), black, Vector3(0, 0, 0.02), Vector3(PI / 2, 0, 0))
	Props._add(self, Props._can(0.016, 0.04, 0.023), black, Vector3(0, 0, -0.06), Vector3(-PI / 2, 0, 0))
	_lens = Props._mat(Color(0.9, 0.9, 0.8), 0.1)
	Props._add(self, Props._can(0.02, 0.004), _lens, Vector3(0, 0, -0.081), Vector3(PI / 2, 0, 0))
	box(size)
	lamp = SpotLight3D.new()
	lamp.position.z = -0.09
	lamp.spot_range = 12.0
	lamp.spot_angle = 27.0
	lamp.light_energy = 5.0
	lamp.light_color = Color(1.0, 0.95, 0.82)
	lamp.visible = false
	add_child(lamp)
	_dust = CPUParticles3D.new()
	_dust.amount = 36
	_dust.lifetime = 4.0
	_dust.preprocess = 4.0
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(0.28, 0.28, 0.8)
	_dust.position.z = -1.1
	_dust.gravity = Vector3(0, -0.01, 0)
	_dust.initial_velocity_max = 0.04
	_dust.spread = 180.0
	var mote := QuadMesh.new()
	mote.size = Vector2(0.004, 0.004)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.93, 0.75, 0.35)
	mote.material = mat
	_dust.mesh = mote
	_dust.emitting = false
	_dust.visible = false
	add_child(_dust)


func use() -> void:
	lamp.visible = not lamp.visible
	_dust.visible = lamp.visible
	_dust.emitting = lamp.visible
	_lens.emission_enabled = lamp.visible
	_lens.emission = Color(1, 0.95, 0.8)


## 0..1, how directly the beam falls on a point.
func lights(at: Vector3) -> float:
	if not lamp.visible:
		return 0.0
	var to := at - lamp.global_position
	return smoothstep(0.85, 0.97, (-lamp.global_basis.z).dot(to.normalized())) * clampf(1.5 - to.length() / 8.0, 0.0, 1.0)
