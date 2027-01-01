extends Gun
## One-handed, so the other hand can hold a zombie off.


func _ready() -> void:
	build("m9_pistol", "M9 pistol", 0.95, &"hip")
	caliber = &"9mm"
	magazine_kind = &"m9"
	sound = &"gunshot_pistol"
	power = 0.5
	report = 80.0
	kick = 0.11
	rack_travel = 0.040
	set_gun(0.30)
	feed("mag_m9")
	rack_forward()


func _show_parts(dt: float) -> void:
	super._show_parts(dt)
	set_part(&"Hammer", Vector3.ZERO, Basis(Vector3.RIGHT, 0.5 if chamber == LIVE else 0.0))
