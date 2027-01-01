class_name WLHandle
extends Item
## A part of the world you can take hold of: door handles, drawers, taps, levers.
## The hand keeps it, but it stays where it is and reports where the hand goes.

var moved: Callable
var taken: Callable
var let_go: Callable
var reach := Vector3(0.1, 0.1, 0.1)


func _init() -> void:
	super._init()
	title = "Handle"
	collision_layer = 0
	collision_mask = 0
	freeze = true
	# Never fits in a backpack.
	size = Vector3.ONE * 9.0
	mass = 0.3


func grabbed(hand: Node3D) -> void:
	held_by = hand
	if taken:
		taken.call(hand)


func follow() -> void:
	if held_by and moved:
		moved.call(held_by.global_position)


func released(_velocity: Vector3, _spin: Vector3) -> void:
	held_by = null
	if let_go:
		let_go.call()


func gap(at: Vector3) -> float:
	var local := (global_transform.affine_inverse() * at).abs() - reach * 0.5
	return local.max(Vector3.ZERO).length()


## Takes every handle out of the player's hands, so none leaves with them.
static func drop_all(player: Player) -> void:
	for h in player.hands:
		if h.item is WLHandle:
			h.item.released(Vector3.ZERO, Vector3.ZERO)
			h.item = null
