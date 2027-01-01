extends Gun
## Takes a limb off up close. Pump it yourself, and feed shells from underneath.


func _ready() -> void:
	build("pump_shotgun", "Pump shotgun", 3.3, &"chest")
	action = Action.PUMP
	caliber = &"12g"
	sound = &"gunshot_shotgun"
	rack_sound = &"shotgun_pump"
	power = 0.22
	pellets = 9
	spread = 0.035
	reach = 40.0
	report = 150.0
	kick = 0.20
	jam_chance = 0.0
	rack_part = &"Pump"
	rack_travel = 0.085
	inside_max = 6
	inside = 6
	set_gun(0.95)
	rack_forward()
