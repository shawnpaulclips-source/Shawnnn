class_name DogTreat
extends Item
## A bone-shaped biscuit. Dogs that hate you still like these.


func _init() -> void:
	super._init()
	title = "Dog treat"
	add_to_group("food")
	set_meta("food_kind", "treat")
	size = Vector3(0.09, 0.03, 0.04)
	mass = 0.05
	ChewBone.shape_into(self, 0.045, 0.011, Props._mat(Color(0.50, 0.29, 0.12), 0.9))
	box(size)
