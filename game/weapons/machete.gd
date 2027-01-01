extends Melee
## Longest smooth cut of the one-handed blades.


func _ready() -> void:
	build("machete", "Machete", 0.7, &"hip")
	set_handle(0.03, 0.03, 0.016)
	hit_noise = 4.0
	lasts = 160
	sharpen_up(1.7)
