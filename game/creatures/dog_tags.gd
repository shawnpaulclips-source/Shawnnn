class_name DogTags
extends Item
## Hold these up to Sergeant Pike.


func _init() -> void:
	super._init()
	title = "Dog tags"
	add_to_group("dog_tags")
	size = Vector3(0.05, 0.10, 0.02)
	mass = 0.05
	var steel := Props._mat(Color(0.62, 0.63, 0.62), 0.3, 0.9)
	for s in [-1.0, 1.0]:
		Props._add(self, Props._box(0.026, 0.046, 0.0016), steel, Vector3(0.007 * s, -0.022, 0.004 * s), Vector3(0, 0, 0.16 * s))
	for i in 14:
		var a := TAU * i / 14.0
		Props._add(self, Props._box(0.007, 0.004, 0.004), steel, Vector3(sin(a) * 0.022, 0.028 + cos(a) * 0.026, 0), Vector3(0, 0, -a))
	box(size)
