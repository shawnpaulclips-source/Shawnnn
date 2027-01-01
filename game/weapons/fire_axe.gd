extends Melee
## Takes an arm off in one swing. Two hands on the haft.


func _ready() -> void:
	build("fire_axe", "Fire axe", 2.8, &"chest")
	set_handle(0.10, 0.30, 0.018)
	hit_noise = 8.0
	lasts = 220
	sharpen_up(4.0)
	heaviness = 2.4
	chop_sound = &"axe_chop"
