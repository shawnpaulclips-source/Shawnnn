extends Melee
## Slow. Crushes any skull in one hit.


func _ready() -> void:
	build("sledgehammer", "Sledgehammer", 5.0, &"chest")
	set_handle(0.12, 0.30, 0.018)
	hit_noise = 12.0
	lasts = 0

	heaviness = 4.5
	head_radius = 0.07
