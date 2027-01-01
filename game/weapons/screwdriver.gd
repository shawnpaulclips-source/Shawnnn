extends Melee
## Small and fast. Goes in through the eye or ear.


func _ready() -> void:
	build("screwdriver", "Screwdriver", 0.2, &"")
	set_handle(0.02, 0.03, 0.015)
	hit_noise = 1.0
	lasts = 0
	sharpen_up(0.5)
