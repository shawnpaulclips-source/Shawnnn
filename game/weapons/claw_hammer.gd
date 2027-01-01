extends Melee
## One side crushes and drives nails. Turn it over with A or X and the claw tears
## flesh and pulls nails out.

var _claw := false


func _ready() -> void:
	build("claw_hammer", "Claw hammer", 0.8, &"hip")
	set_handle(0.05, 0.10, 0.015)
	hit_noise = 6.0
	heaviness = 1.3
	head_radius = 0.032


func flip() -> void:
	super.flip()
	_claw = not _claw


func grabbed(hand: Node3D) -> void:
	super.grabbed(hand)
	_claw = false


func hit(was: Transform3D, now: Transform3D, dt: float) -> void:
	if _claw:
		_use_claw(was, now, dt)
		return
	var head := mark(&"Strike")
	var speed := (now * head).distance_to(was * head) / dt
	if speed > 0.8 and _knock <= 0.0:
		for s: Spike in get_tree().get_nodes_in_group("spikes"):
			var on := Geometry3D.get_closest_point_to_segment(s.head_at(), was * head, now * head)
			if on.distance_to(s.head_at()) < 0.05 and s.drive(speed):
				_knock = 0.12
				buzz(0.9, 0.05)
				Sfx.play(&"nail_hit", s.head_at(), linear_to_db(clampf(speed / 4.0, 0.3, 1.2)))
				Game.noise(s.head_at(), hit_noise)
				return
	super.hit(was, now, dt)


func _use_claw(was: Transform3D, now: Transform3D, dt: float) -> void:
	var tip := mark(&"Hook")
	var speed := (now * tip).distance_to(was * tip) / dt
	for s: Spike in get_tree().get_nodes_in_group("spikes"):
		if s.driven and speed > 0.25 and s.head_at().distance_to(now * tip) < 0.05:
			pull_nail(s)
			return
	cut(was, now, dt, tip + Vector3(0, 0, -0.03), tip, 0.8)


## Nails come out with a squeal, and a board with too few left falls.
func pull_nail(s: Spike) -> void:
	for b: Board in get_tree().get_nodes_in_group("boards"):
		if b.nails.has(s):
			b.nails.erase(s)
			if b.nails.is_empty():
				b.come_down()
	s.come_out()
	Sfx.play(&"nail_pull", s.global_position)
	buzz(0.7, 0.1)
