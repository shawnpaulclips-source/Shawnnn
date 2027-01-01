extends Gun
## Nails hands to wood. Weak on its own, and it takes strips of nails.

const PINNED := 20.0

var _last_dir := Vector3.FORWARD


func _ready() -> void:
	build("nail_gun", "Nail gun", 1.9, &"hip")
	action = Action.TOOL
	caliber = &"nail"
	sound = &"nail_shot"
	power = 0.12
	reach = 14.0
	report = 30.0
	spread = 0.012
	kick = 0.03
	jam_chance = 0.0
	inside_max = 30
	inside = 30
	set_gun(0.24)


func struck(enemy: Enemy, where: Vector3, dir: Vector3) -> void:
	super.struck(enemy, where, dir)
	# Wood close behind the body: the nail carries on into it and holds.
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(where, where + dir * 0.55, 1))
	if wall.is_empty():
		return
	var pin := Anchor.new()
	pin.seconds = PINNED
	world().add_child(pin)
	pin.global_position = where + dir * 0.02
	if not pin.hold_on(enemy):
		pin.queue_free()
		return
	get_tree().create_timer(PINNED + 0.5).timeout.connect(pin.queue_free)
	Sfx.play(&"blunt_hit", wall.position, -4.0)


func _show_parts(dt: float) -> void:
	super._show_parts(dt)
	if parts.has(&"Rounds"):
		parts[&"Rounds"].visible = inside > 0
