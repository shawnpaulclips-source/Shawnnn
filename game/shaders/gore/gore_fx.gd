class_name GoreFX
extends Node3D
## Blood in the air and every mark left on the world. Same spray() and drip() as
## scripts/core/gore.gd, plus prints, pools and wall drawing. Everything is pooled:
## one draw call for all the marks, and the oldest mark is reused first.

## The kinds a mark can be. They match stain.gdshader.
enum {SPLAT, POOL, WALL, HAND, BOOT, DAB}

const SPRAYS := 10
const STAINS := 260
const BLOOD := Color(0.23, 0.004, 0.007)
const BLACK_BLOOD := Color(0.018, 0.014, 0.010)
const TOXIC := Color(0.10, 0.24, 0.02)
const CHALK := Color(0.72, 0.70, 0.64, 0.85)
const SOOT := Color(0.02, 0.018, 0.016, 0.85)
const ASH_DENT := Color(0.09, 0.085, 0.08, 0.75)

var _sprays: Array[CPUParticles3D] = []
var _next_spray := 0
var _stains: MultiMesh
var _mat: ShaderMaterial
var _next_stain := 0
var _clock := 0.0


func _ready() -> void:
	var drop := SphereMesh.new()
	drop.radius = 0.006
	drop.height = 0.026
	drop.radial_segments = 6
	drop.rings = 3
	drop.material = GoreLook.make(&"drops")
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0.25))
	for i in SPRAYS:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.88
		p.lifetime = 0.7
		p.mesh = drop
		p.spread = 30.0
		p.gravity = Vector3(0, -9.8, 0)
		p.scale_amount_min = 0.3
		p.scale_amount_max = 1.8
		p.scale_amount_curve = shrink
		p.particle_flag_align_y = true
		add_child(p)
		_sprays.append(p)

	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_mat = GoreLook.make(&"stain")
	quad.material = _mat
	_stains = MultiMesh.new()
	_stains.transform_format = MultiMesh.TRANSFORM_3D
	_stains.use_custom_data = true
	_stains.use_colors = true
	_stains.mesh = quad
	_stains.instance_count = STAINS
	_stains.visible_instance_count = 0
	var holder := MultiMeshInstance3D.new()
	holder.multimesh = _stains
	holder.custom_aabb = AABB(Vector3(-500, -50, -500), Vector3(1000, 200, 1000))
	add_child(holder)


func _process(dt: float) -> void:
	_clock += dt
	_mat.set_shader_parameter("now", _clock)


## amount 0..1 scales drop count, speed and how many stains land.
func spray(at: Vector3, dir: Vector3, amount: float, color := BLOOD) -> void:
	var p := _sprays[_next_spray]
	_next_spray = (_next_spray + 1) % SPRAYS
	p.global_position = at
	p.direction = dir if dir.length_squared() > 0.001 else Vector3.UP
	p.amount = int(lerpf(8.0, 44.0, clampf(amount, 0.0, 1.0)))
	p.initial_velocity_min = 0.5 + amount
	p.initial_velocity_max = 1.6 + amount * 2.6
	p.color = color
	p.restart()
	for i in 1 + int(amount * 5.0):
		var d := (dir + Vector3(randfn(0, 0.5), randf_range(-1.6, 0.1), randfn(0, 0.5))).normalized()
		_throw(at, d, randf_range(0.10, 0.20) + amount * 0.24, color)


## Draws every gore material once behind the fade, so the first cut never stutters
## while the headset compiles it.
func warm_up(camera: Camera3D) -> void:
	var holder := Node3D.new()
	camera.add_child(holder)
	holder.position = Vector3(0, 0, -0.6)
	var verts := ZombieModel.with_rest_positions(QuadMesh.new())
	var looks: Array[Material] = [StandinBody._raw(), StandinBody._bone()]
	for title in [&"body", &"body_intact", &"eye", &"coat", &"peel"]:
		looks.append(GoreLook.make(title))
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


func drip(at: Vector3, color := BLOOD) -> void:
	_throw(at, Vector3.DOWN, randf_range(0.03, 0.08), color)


## A puddle that spreads for about ten seconds under a body.
func pool(at: Vector3, width := 0.9, color := BLOOD) -> void:
	var hit := _find(at + Vector3.UP * 0.1, Vector3.DOWN, 2.5)
	if hit:
		mark(POOL, hit.position, hit.normal, Vector2(width, width), randf() * TAU, color)


## `fingers` is the way the fingertips point. Use BLOOD, or SOOT for a burnt zombie.
func hand_print(at: Vector3, normal: Vector3, fingers := Vector3.UP, color := BLOOD, mirrored := false) -> void:
	mark(HAND, at, normal, Vector2(-0.19 if mirrored else 0.19, 0.21), _angle(normal, fingers), color, 1.0 if color == BLOOD else 0.0)


## `toes` is the way the boot points. ASH_DENT reads as a print pressed into ash.
func boot_print(at: Vector3, toes: Vector3, left := false, color := ASH_DENT, normal := Vector3.UP) -> void:
	mark(BOOT, at, normal, Vector2(-0.13 if left else 0.13, 0.31), _angle(normal, toes), color, 1.0 if color == BLOOD else 0.0)


## One step of a finger or chalk stroke. Call it every centimetre or so the hand moves.
func draw_dab(at: Vector3, normal: Vector3, width := 0.022, color := BLOOD) -> void:
	mark(DAB, at, normal, Vector2(width, width), randf() * TAU, color, 0.0 if color == CHALK else 1.0)


## Joins two points of a stroke with dabs, so fast hands leave no gaps.
func draw_stroke(from: Vector3, to: Vector3, normal: Vector3, width := 0.022, color := BLOOD) -> void:
	var steps := clampi(ceili(from.distance_to(to) / (width * 0.45)), 1, 24)
	for i in steps:
		draw_dab(from.lerp(to, float(i + 1) / steps), normal, width, color)


func clear() -> void:
	_next_stain = 0
	_stains.visible_instance_count = 0


## Places one mark. `turn` spins it about the normal. `wet` is 1 for blood that shines, then dries.
func mark(kind: int, at: Vector3, normal: Vector3, size: Vector2, turn := 0.0, color := BLOOD, wet := 1.0) -> void:
	var b := _basis(normal).rotated(normal, turn).scaled_local(Vector3(size.x, size.y, 1.0))
	# Each mark sits a hair above the last, so overlapping ones never flicker.
	var lift := 0.002 + 0.004 * float(_next_stain) / STAINS
	_stains.set_instance_transform(_next_stain, Transform3D(b, at + normal * lift))
	_stains.set_instance_custom_data(_next_stain, Color(randf(), _clock, kind, wet))
	_stains.set_instance_color(_next_stain, color)
	_next_stain += 1
	_stains.visible_instance_count = maxi(_stains.visible_instance_count, _next_stain)
	_next_stain %= STAINS


func _throw(from: Vector3, dir: Vector3, size: float, color: Color) -> void:
	var hit := _find(from, dir, 3.5)
	if hit.is_empty():
		return
	var n: Vector3 = hit.normal
	if absf(n.y) < 0.5 and size > 0.09:
		# The top quarter holds the splat and the rest is room for it to run down.
		var down := (Vector3.DOWN - n * Vector3.DOWN.dot(n)).normalized()
		mark(WALL, hit.position + down * size * 0.5, n, Vector2(size, size * 2.0), 0.0, color)
	else:
		mark(SPLAT, hit.position, n, Vector2(size, size * randf_range(0.7, 1.4)), randf() * TAU, color)


func _find(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach, 1)
	return get_world_3d().direct_space_state.intersect_ray(q)


## X to the side, Y as near to world up as the surface allows, Z along the normal.
func _basis(n: Vector3) -> Basis:
	var hint := Vector3.UP if absf(n.y) < 0.9 else Vector3.FORWARD
	var side := hint.cross(n).normalized()
	return Basis(side, n.cross(side), n)


func _angle(n: Vector3, toward: Vector3) -> float:
	return _basis(n).y.signed_angle_to(toward - n * toward.dot(n), n)
