extends Melee
## Opens doors, crates and ribcages. Anything in group "pry" with a method
## `pry(force: float)` gives way when the bar is worked in it.

var _prying: Node3D


func _ready() -> void:
	build("crowbar", "Crowbar", 1.8, &"hip")
	set_handle(0.10, 0.20, 0.010)
	hit_noise = 7.0
	heaviness = 1.7
	add_to_group("crowbar")


func hit(was: Transform3D, now: Transform3D, dt: float) -> void:
	var tip := mark(&"Hook")
	var speed := (now * tip).distance_to(was * tip) / dt
	for n: Node in get_tree().get_nodes_in_group("pry"):
		if n is Node3D and n.has_method("pry") and n.global_position.distance_to(now * tip) < 0.25 and speed > 0.15:
			n.call("pry", speed * dt * (2.0 if support else 1.0))
			buzz(0.5, 0.03)
			return
	# Hooked end first, it goes in and tears like a claw.
	var d := (now * tip) - (was * tip)
	if speed > 1.0 and d.normalized().dot(now.basis.z.normalized()) > 0.5:
		cut(was, now, dt, mark(&"EdgeA"), mark(&"EdgeB"), 1.2)
	else:
		club(was, now, dt, mark(&"Strike"), head_radius)
