class_name Spike
extends Weapon
## Something you hold against a board or a body and hammer in: a nail or a pencil.
## Also stabs by itself. Pinning a limb to wood holds it there.

const PER_BLOW := 0.02

var length := 0.09
var depth := 0.0
## What it is in: an enemy, or null for wood and walls.
var into: Enemy
var driven := false

var _joint: StringName = &""
var _on_part := Transform3D.IDENTITY
var _pin: Anchor


func set_spike(metres: float, lasts_pull: float) -> void:
	length = metres
	blade_base = mark(&"EdgeA")
	blade_tip = mark(&"EdgeB")
	grip_kind = &"pinch"
	npc_cuts = true
	heaviness = 0.1
	var middle := mark(&"Grip") + Vector3(0, 0, lasts_pull)
	add_grip(&"pinch", middle, middle, rolls(Basis.IDENTITY, 1), 0.004)
	# Pinched with the point away from the thumb side as well, for a wall in front.
	add_grip(&"pinch", middle, middle, [Basis(Vector3.RIGHT, PI / 2), Basis(Vector3.RIGHT, -PI / 2)], 0.004)
	add_to_group("spikes")


func head_at() -> Vector3:
	return at(&"Head")


func hit(was: Transform3D, now: Transform3D, dt: float) -> void:
	cut(was, now, dt, blade_base, blade_tip, 0.4)


## One hammer blow. False when there is nothing under the point.
func drive(speed: float) -> bool:
	var dir := -global_basis.z.normalized()
	var push := PER_BLOW * clampf(speed / 3.0, 0.5, 2.0)
	if driven:
		push = minf(push, length * 0.92 - depth)
		if push < 0.001:
			return true
		return _deeper(dir, push)
	var tip := global_transform * blade_tip
	for e: Enemy in enemies():
		var p := part_near(e, tip + dir * 0.02, 0.03)
		if p == &"":
			continue
		into = e
		_joint = p
		_settle()
		return _deeper(dir, push)
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(tip - dir * 0.05, tip + dir * 0.05, 1 | 2, [get_rid()]))
	if wall.is_empty():
		return false
	global_position += wall.position - tip
	_settle()
	# A board stays up once a nail goes through it into something solid.
	if wall.collider is Board:
		wall.collider.nailed_by(self)
	return _deeper(dir, push)


## Leaves the hand and stays where it is.
func _settle() -> void:
	driven = true
	if held_by is Hand:
		held_by.item = null
	held_by = null
	support = null
	freeze = true
	collision_layer = 0
	collision_mask = 0
	if into:
		_on_part = part_transform(into, _joint).affine_inverse() * global_transform


func _deeper(dir: Vector3, push: float) -> bool:
	var before := global_transform
	depth += push
	global_position += dir * push
	if into and is_instance_valid(into):
		into.blade(get_instance_id(), before * blade_base, before * blade_tip, global_transform * blade_base,
			global_transform * blade_tip, 1.0 / 72.0)
		if into.has_method("nailed"):
			into.call("nailed", global_transform * blade_tip, dir, depth, self)
		Gore.spray(head_at(), -dir, 0.15)
		BloodCoat.on(self).add(0.15)
		_on_part = part_transform(into, _joint).affine_inverse() * global_transform
		_try_pin(dir)
	return true


## When the point comes out of the body into wood, the limb is stuck to it.
func _try_pin(dir: Vector3) -> void:
	if _pin:
		return
	var tip := global_transform * blade_tip
	var wall := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(tip - dir * length, tip + dir * 0.14, 1))
	if wall.is_empty():
		return
	_pin = Anchor.new()
	world().add_child(_pin)
	_pin.global_position = global_position
	_pin.hold_on(into)


## Pulled back out, by hand or with a claw.
func come_out() -> void:
	if driven:
		if into:
			Sfx.play(&"organ_squish", global_position, -6.0)
		driven = false
		into = null
		depth = 0.0
		collision_layer = 2
		collision_mask = 3
		freeze = false
	if _pin:
		_pin.queue_free()
		_pin = null


func grabbed(hand: Node3D) -> void:
	for b: Board in get_tree().get_nodes_in_group("boards"):
		b.nails.erase(self)
	come_out()
	super.grabbed(hand)


func _physics_process(dt: float) -> void:
	if not driven:
		super._physics_process(dt)
		return
	if into and not is_instance_valid(into):
		queue_free()
	elif into:
		if part_gone(into, _joint):
			into = null
			driven = false
			freeze = false
			collision_layer = 2
			collision_mask = 3
			return
		global_transform = part_transform(into, _joint) * _on_part


func _exit_tree() -> void:
	super._exit_tree()
	if is_queued_for_deletion() and is_instance_valid(_pin):
		_pin.queue_free()


# --- Reading a body -----------------------------------------------------------

## The body part within `reach` of a point, or &"" when there is none. Enemies that
## are not built like a person count as one part called Body.
static func part_near(e: Enemy, where: Vector3, reach: float) -> StringName:
	if not e is Zombie:
		return &"Body" if e.head_position().distance_to(where) < 0.2 + reach else &""
	var z: Zombie = e
	var best: StringName = &""
	var least := reach
	for j in BodyPlan.PARTS:
		var end: StringName = BodyPlan.PARTS[j][0]
		if not (z.sim.has(j) and z.sim.has(end)) or z.wounds.is_gone(j):
			continue
		var on := Geometry3D.get_closest_point_to_segment(where, z.sim.pos[j], z.sim.pos[end])
		var d: float = on.distance_to(where) - BodyPlan.PARTS[j][1]
		if d < least:
			least = d
			best = j
	return best


static func part_transform(e: Enemy, part: StringName) -> Transform3D:
	if e is Zombie and part != &"Body":
		return e._part_transform(part)
	return e.global_transform


static func part_gone(e: Enemy, part: StringName) -> bool:
	return e is Zombie and part != &"Body" and e.wounds.is_gone(part)
