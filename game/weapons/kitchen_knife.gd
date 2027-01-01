extends Melee
## Thin and quick. It goes dull fast.


func _ready() -> void:
	build("kitchen_knife", "Kitchen knife", 0.2, &"")
	set_handle(0.03, 0.03, 0.013)
	hit_noise = 2.0
	lasts = 60
	sharpen_up(1.0)
