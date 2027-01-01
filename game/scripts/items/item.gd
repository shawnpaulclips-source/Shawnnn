class_name Item
extends RigidBody3D
## Anything a hand can pick up, swing, drop or pack.

## Box used for packing, centred on the item.
var size := Vector3(0.1, 0.1, 0.1)
var title := "Item"
## Where the item sits in the hand. Null keeps whatever angle it was grabbed at.
var hold: Variant = null
## Blade from base to tip in item space. Equal points mean no blade.
var blade_base := Vector3.ZERO
var blade_tip := Vector3.ZERO
var held_by: Node3D
var pack: Backpack

var _grip := Transform3D.IDENTITY


func _init() -> void:
	collision_layer = 2
	collision_mask = 3
	add_to_group("items")
	continuous_cd = true


func box(shape_size: Vector3, at := Vector3.ZERO) -> void:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = shape_size
	c.shape = b
	c.position = at
	add_child(c)


func has_blade() -> bool:
	return not blade_base.is_equal_approx(blade_tip)


func grabbed(hand: Node3D) -> void:
	if pack:
		pack.remove(self)
	held_by = hand
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	_grip = hold if hold != null else hand.global_transform.affine_inverse() * global_transform
	follow()


func follow() -> void:
	if held_by:
		global_transform = held_by.global_transform * _grip


func released(velocity: Vector3, spin: Vector3) -> void:
	held_by = null
	freeze = false
	linear_velocity = velocity
	angular_velocity = spin


## For things that hit with their own end, such as an axe head. Return true to
## replace the ordinary blade and club handling for this step.
func strike(_hand: Hand, _dt: float) -> bool:
	return false


## Trigger pulled while held.
func use() -> void:
	pass


## Called every step while held against the player's mouth: eat, drink, swallow.
func at_mouth(_player: Player, _dt: float) -> void:
	pass


## Swaps how the item points in the hand.
func flip() -> void:
	pass


## How far a point is from the item's box, for picking the nearest.
func gap(at: Vector3) -> float:
	var local := (global_transform.affine_inverse() * at).abs() - size * 0.5
	return local.max(Vector3.ZERO).length()
