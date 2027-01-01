extends Ammo
## A box of loose nails. Hold it and pull the trigger to get one in your other hand.


func _init() -> void:
	super()
	setup(&"nail", true)
	count = 40
	title = "Box of nails"
	_show()


func _loose() -> Weapon:
	return Game.make("weapons/nail") as Weapon
