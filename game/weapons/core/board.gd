class_name Board
extends Weapon
## A plank. Hold it across a door or window and nail it: one nail lets it swing,
## two hold it. Also a clumsy club.

signal nailed_up(board: Board)

var nails: Array[Spike] = []
## How much of a beating it takes once it is up.
var strength := 100.0

## Seconds left that it stays put against a wall, waiting for its first nail.
var _propped := 0.0


func _ready() -> void:
	build("board", "Board", 2.2)
	hit_noise = 7.0
	var g := Vector3.ZERO
	add_grip(&"handle", g + Vector3(0, 0, 0.42), g - Vector3(0, 0, 0.42), rolls(Basis.IDENTITY, 2), 0.03)
	add_grip(&"handle", g + Vector3(0, 0, 0.42), g - Vector3(0, 0, 0.42), rolls(Basis(Vector3.UP, PI), 2), 0.03)
	add_to_group("boards")


func support_point(to: Vector3) -> Vector3:
	var p := Vector3(0, 0, clampf(to.z, -0.5, 0.5))
	return p if p.distance_to(held_point) > 0.12 else Vector3.INF


## Let go of flat against something solid, it stays there long enough to nail it.
func released(velocity: Vector3, spin: Vector3) -> void:
	super.released(velocity, spin)
	if held_by or velocity.length() > 0.8:
		return
	for side: float in [-1.0, 1.0]:
		var dir := global_basis.y * side
		var wall := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(global_position, global_position + dir * 0.14, 1, [get_rid()]))
		if not wall.is_empty() and absf(wall.normal.y) < 0.5:
			freeze = true
			_propped = 20.0
			Sfx.play(&"blunt_hit", global_position, -10.0)
			return


func grabbed(hand: Node3D) -> void:
	_propped = 0.0
	super.grabbed(hand)


func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if _propped > 0.0 and nails.is_empty():
		_propped -= dt
		if _propped <= 0.0:
			freeze = false


func is_up() -> bool:
	return nails.size() >= 2


## A nail went in here. It only holds if there is something solid behind.
func nailed_by(s: Spike) -> void:
	var dir := -s.global_basis.z.normalized()
	var tip := s.global_transform * s.blade_tip
	var wall := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(tip - dir * 0.03, tip + dir * 0.12, 1, [get_rid()]))
	if wall.is_empty():
		return
	if held_by is Hand:
		held_by.item = null
	held_by = null
	support = null
	nails.append(s)
	freeze = true
	remove_from_group("items")
	collision_layer = 1
	collision_mask = 0
	if nails.size() == 2:
		nailed_up.emit(self)


## Something outside is hitting it. Returns true when it gives way.
func batter(amount: float) -> bool:
	strength -= amount
	Sfx.play(&"blunt_hit", global_position)
	if strength > 0.0:
		return false
	come_down()
	return true


func come_down() -> void:
	for n in nails:
		if is_instance_valid(n):
			n.queue_free()
	nails.clear()
	strength = 40.0
	add_to_group("items")
	collision_layer = 2
	collision_mask = 3
	freeze = false
	Sfx.play(&"bone_break", global_position)


func hit(was: Transform3D, now: Transform3D, dt: float) -> void:
	club(was, now, dt, Vector3(0, 0, -size.z * 0.42), 0.07, 1.2)
