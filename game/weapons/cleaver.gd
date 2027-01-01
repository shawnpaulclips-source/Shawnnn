extends Melee
## Best tool for cutting meat.


func _ready() -> void:
	build("cleaver", "Kitchen cleaver", 0.8, &"")
	set_handle(0.03, 0.03, 0.015)
	hit_noise = 4.0
	lasts = 180
	sharpen_up(2.0)
	chop_sound = &"axe_chop"
