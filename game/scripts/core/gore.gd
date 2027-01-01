extends Node3D
## Blood sprays and the stains they leave on the world. Everything is pooled, so
## a long fight costs the same as a short one.

const SPRAYS := 10
const STAINS := 220

var _sprays: Array[CPUParticles3D] = []
var _next_spray := 0
var _stains: MultiMesh
var _next_stain := 0


func _ready() -> void:
	var drop := SphereMesh.new()
	drop.radius = 0.007
	drop.height = 0.022
	drop.radial_segments = 6
	drop.rings = 3
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(0.28, 0.006, 0.01)
	wet.roughness = 0.15
	wet.metallic_specular = 0.8
	drop.material = wet
	for i in SPRAYS:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.9
		p.lifetime = 0.7
		p.mesh = drop
		p.spread = 32.0
		p.gravity = Vector3(0, -9.8, 0)
		p.scale_amount_min = 0.4
		p.scale_amount_max = 1.7
		p.particle_flag_align_y = true
		add_child(p)
		_sprays.append(p)

	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/stain.gdshader")
	quad.material = mat
	_stains = MultiMesh.new()
	_stains.transform_format = MultiMesh.TRANSFORM_3D
	_stains.use_custom_data = true
	_stains.mesh = quad
	_stains.instance_count = STAINS
	_stains.visible_instance_count = 0
	var holder := MultiMeshInstance3D.new()
	holder.multimesh = _stains
	holder.custom_aabb = AABB(Vector3(-50, -5, -50), Vector3(100, 20, 100))
	add_child(holder)


## amount 0..1 scales drop count, speed and how many stains land.
func spray(at: Vector3, dir: Vector3, amount: float) -> void:
	var p := _sprays[_next_spray]
	_next_spray = (_next_spray + 1) % SPRAYS
	p.global_position = at
	p.direction = dir if dir.length_squared() > 0.001 else Vector3.UP
	p.amount = int(lerpf(8.0, 44.0, clampf(amount, 0.0, 1.0)))
	p.initial_velocity_min = 0.5 + amount
	p.initial_velocity_max = 1.6 + amount * 2.6
	p.restart()
	for i in 1 + int(amount * 5.0):
		var d := (dir + Vector3(randfn(0, 0.5), randf_range(-1.6, 0.1), randfn(0, 0.5))).normalized()
		_splat(at, d, randf_range(0.05, 0.12) + amount * 0.14)


## Draws every gore material once behind the fade, so the first cut never stutters
## while the headset compiles it.
func warm_up(camera: Camera3D) -> void:
	var holder := Node3D.new()
	camera.add_child(holder)
	holder.position = Vector3(0, 0, -0.6)
	var verts := ZombieModel.with_rest_positions(QuadMesh.new())
	var looks: Array[Material] = [StandinBody._raw(), StandinBody._bone()]
	for path in ["res://shaders/flesh.gdshader", "res://shaders/flesh_intact.gdshader"]:
		var m := ShaderMaterial.new()
		m.shader = load(path)
		m.set_shader_parameter("noise_tex", ZombieModel.noise())
		looks.append(m)
	for l in looks:
		var n := MeshInstance3D.new()
		n.mesh = verts
		n.material_override = l
		n.scale = Vector3.ONE * 0.01
		holder.add_child(n)
	spray(holder.global_position, Vector3.UP, 0.1)
	await get_tree().create_timer(0.4).timeout
	if is_instance_valid(holder):
		holder.queue_free()


func drip(at: Vector3) -> void:
	_splat(at, Vector3.DOWN, randf_range(0.02, 0.06))


func _splat(from: Vector3, dir: Vector3, size: float) -> void:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 3.5, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var n: Vector3 = hit.normal
	var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var b := Basis(side, n.cross(side), n).rotated(n, randf() * TAU)
	b = b.scaled_local(Vector3(size, size * randf_range(0.7, 1.5), 1.0))
	var at: Vector3 = hit.position + n * (0.002 + 0.004 * float(_next_stain) / STAINS)
	_stains.set_instance_transform(_next_stain, Transform3D(b, at))
	_stains.set_instance_custom_data(_next_stain, Color(randf(), randf(), 0, 0))
	_next_stain = (_next_stain + 1) % STAINS
	_stains.visible_instance_count = maxi(_stains.visible_instance_count, _next_stain)
