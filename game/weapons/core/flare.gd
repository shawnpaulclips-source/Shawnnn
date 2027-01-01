class_name Flare
extends Node3D
## A burning flare in flight, then on the ground or stuck in someone. Everything
## that can see or hear it comes to look.

const BURNS := 26.0

var velocity := Vector3.ZERO

var _stuck := false
var _on: Enemy
var _age := 0.0
var _call := 0.0
var _light: OmniLight3D


func _ready() -> void:
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.16, 0.08)
	_light.omni_range = 14.0
	_light.light_energy = 5.0
	add_child(_light)
	var spot := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.22)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = GunFx.glow()
	m.albedo_color = Color(1.0, 0.45, 0.3)
	q.material = m
	spot.mesh = q
	add_child(spot)


func _physics_process(dt: float) -> void:
	_age += dt
	if _age > BURNS:
		queue_free()
		return
	_light.light_energy = (4.5 + randf() * 1.5) * clampf(BURNS - _age, 0.0, 1.0)
	_call -= dt
	if _call <= 0.0 and _stuck:
		_call = 1.5
		Game.noise(global_position, 60.0)
	if _on:
		if is_instance_valid(_on):
			global_position = _on.head_position() - Vector3(0, 0.35, 0)
		else:
			_on = null
	if _stuck:
		return
	velocity.y -= 4.0 * dt
	var next := global_position + velocity * dt
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, next, 1))
	var end: Vector3 = next if wall.is_empty() else wall.position
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if e.shot(global_position, end, 0.2) != Vector3.INF:
			_on = e
			_stuck = true
			Fire.ignite(e, 14.0)
			return
	global_position = end
	if not wall.is_empty():
		global_position += wall.normal * 0.03
		_stuck = true
