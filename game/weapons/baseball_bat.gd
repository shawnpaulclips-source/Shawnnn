extends Melee
## Knocks zombies back. Cracks over time, then it breaks.


func _ready() -> void:
	build("baseball_bat", "Baseball bat", 1.0, &"chest")
	set_handle(0.07, 0.12, 0.014)
	hit_noise = 8.0
	heaviness = 1.8
	head_radius = 0.045
	wall_sound = &"blunt_hit"
	lasts = 45
	breaks = true
	worn()


func worn() -> void:
	if parts.has(&"Crack"):
		parts[&"Crack"].visible = condition < 0.5
