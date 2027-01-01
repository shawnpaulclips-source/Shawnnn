extends Melee
## Flat, it is a club. Edge on, it beheads a zombie on the ground.

const STAMP := 2.5


func _ready() -> void:
	build("shovel", "Shovel", 2.0, &"chest")
	set_handle(0.20, 0.30, 0.016)
	hit_noise = 7.0
	heaviness = 1.9
	head_radius = 0.08
	npc_cuts = true


func hit(was: Transform3D, now: Transform3D, dt: float) -> void:
	var pan := mark(&"Strike")
	var move := now * pan - was * pan
	# Travelling along its own face means the edge leads.
	if absf(move.normalized().dot(now.basis.y.normalized())) < 0.6:
		cut(was, now, dt, mark(&"EdgeA"), mark(&"EdgeB"), STAMP)
		cut(was, now, dt, mark(&"Strike"), mark(&"Tip"), 1.0, 1)
	else:
		club(was, now, dt, pan, head_radius)
