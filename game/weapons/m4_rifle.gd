extends Gun
## Hold the trigger for automatic fire. Two hands keep it on target.


func _ready() -> void:
	build("m4_rifle", "M4 rifle", 3.1, &"chest")
	caliber = &"556"
	magazine_kind = &"m4"
	sound = &"gunshot_rifle"
	power = 1.0
	report = 120.0
	reach = 200.0
	kick = 0.055
	automatic = 0.082
	rack_part = &"Handle"
	rack_travel = 0.075
	set_gun(0.32)
	feed("mag_m4")
	rack_forward()


func _show_parts(dt: float) -> void:
	super._show_parts(dt)
	set_part(&"Bolt", Vector3(0, 0, _rack * 0.03))
