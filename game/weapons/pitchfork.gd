extends Melee
## Pins a zombie to a wall or the floor. Let go and it stays until you pull it out.

var _pin: Anchor


func _ready() -> void:
	build("pitchfork", "Pitchfork", 2.0, &"chest")
	set_handle(0.35, 0.30, 0.016)
	hit_noise = 5.0
	npc_cuts = true
	npc_damage = 22.0


func hit(was: Transform3D, now: Transform3D, dt: float) -> void:
	# The outer tines do the work of all four.
	var deep := 0.0
	for i: int in [0, 3]:
		var tip := mark(StringName("Tine%d" % i))
		deep = maxf(deep, cut(was, now, dt, tip + Vector3(0, 0, 0.24), tip, 0.7, i + 1))
	if deep > 0.0 and _pin == null:
		_try_pin(now)


func _try_pin(now: Transform3D) -> void:
	var tip := now * mark(&"Tip")
	var dir := -now.basis.z.normalized()
	var wall := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(tip - dir * 0.28, tip + dir * 0.03, 1))
	if wall.is_empty():
		return
	_pin = Anchor.new()
	world().add_child(_pin)
	for back: float in [0.06, 0.14, 0.22]:
		_pin.global_position = tip - dir * back
		for e: Enemy in enemies():
			if _pin.hold_on(e):
				_plant()
				return
	_pin.queue_free()
	_pin = null


func _plant() -> void:
	var s := support
	support = null
	if held_by is Hand:
		held_by.item = null
		held_by.buzz(1.0, 0.15)
	if s:
		s.buzz(1.0, 0.15)
	held_by = null
	freeze = true
	Sfx.play(&"metal_bar_hit", global_position)


func grabbed(hand: Node3D) -> void:
	if _pin:
		_pin.queue_free()
		_pin = null
		Sfx.play(&"organ_squish", at(&"Tip"))
	super.grabbed(hand)
