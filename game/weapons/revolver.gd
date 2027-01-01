extends Gun
## Six rounds, loaded one at a time. A or X swings the cylinder out.


func _ready() -> void:
	build("revolver", "Revolver", 1.1, &"hip")
	action = Action.REVOLVER
	caliber = &"357"
	sound = &"gunshot_revolver"
	power = 0.8
	report = 90.0
	kick = 0.17
	rack_part = &""
	wheel = [LIVE, LIVE, LIVE, LIVE, LIVE, LIVE]
	set_gun(0.28)


func _show_parts(dt: float) -> void:
	super._show_parts(dt)
	# It swings out to the left and turns a sixth for every pull.
	var out := Vector3(-0.030, -0.012, 0) * _swing
	set_part(&"Cylinder", out, Basis(Vector3.BACK, TAU / 6.0 * (wheel_at + _trigger_shown)))
	set_part(&"Hammer", Vector3.ZERO, Basis(Vector3.RIGHT, 0.6 * _trigger_shown if _since > 0.1 else 0.0))
