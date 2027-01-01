extends Gun
## Goes through two heads in a line. Work the bolt between shots.


func _ready() -> void:
	build("hunting_rifle", "Hunting rifle", 3.6, &"chest")
	action = Action.BOLT
	caliber = &"308"
	sound = &"gunshot_hunting"
	power = 1.3
	pierce = 2
	reach = 400.0
	report = 150.0
	spread = 0.001
	kick = 0.19
	jam_chance = 0.0
	rack_part = &"Bolt"
	rack_travel = 0.07
	inside_max = 5
	inside = 5
	set_gun(0.85)
	rack_forward()


func _show_parts(_dt: float) -> void:
	# The handle lifts before the bolt slides.
	var lift := clampf(_rack * 5.0, 0.0, 1.0)
	set_part(&"Bolt", Vector3(0, 0, maxf(0.0, _rack - 0.2) / 0.8 * rack_travel), Basis(Vector3.BACK, 1.0 * lift))
	set_part(&"Trigger", Vector3.ZERO)
