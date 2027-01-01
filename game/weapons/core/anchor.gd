class_name Anchor
extends Node3D
## Holds a piece of an enemy the way a closed hand does. Hooks, nails and
## pitchforks use it. Lets go by itself when its time is up.

var gripping: Enemy
## Seconds it holds. 0 holds until let_go().
var seconds := 0.0


## Takes hold of whatever part of `e` is at this node. False if nothing is there.
func hold_on(e: Enemy) -> bool:
	if e.hold_part(self, global_position):
		gripping = e
		return true
	return false


func let_go() -> void:
	if is_instance_valid(gripping):
		gripping.release(self)
	gripping = null


func _physics_process(dt: float) -> void:
	if gripping == null:
		return
	if seconds > 0.0:
		seconds -= dt
		if seconds <= 0.0:
			let_go()


func _exit_tree() -> void:
	let_go()
