extends Melee
## Sharp for about five stabs, then it snaps.


func _ready() -> void:
	build("rib", "Torn-out rib", 0.1)
	set_handle(0.02, 0.03, 0.010)
	hit_noise = 2.0
	wall_sound = &"bone_break"
	lasts = 5
	breaks = true
	sharpen_up(0.8)
	npc_damage = 14.0
