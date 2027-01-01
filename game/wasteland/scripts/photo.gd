class_name WLPhoto
extends Item
## You and Deck. It gets bloodier every time you die.

var _blood: Array[MeshInstance3D] = []


func _ready() -> void:
	title = "Photo"
	size = Vector3(0.1, 0.004, 0.13)
	mass = 0.01
	box(size)
	Props._add(self, Props._box(0.1, 0.002, 0.13), Props._mat(Color(0.74, 0.7, 0.6), 0.5), Vector3.ZERO)
	Props._add(self, Props._box(0.088, 0.0005, 0.095), Props._mat(Color(0.33, 0.36, 0.36), 0.35), Vector3(0, 0.0012, -0.01))
	for s: Array in [[-0.018, Color(0.4, 0.27, 0.19)], [0.02, Color(0.5, 0.36, 0.28)]]:
		Props._add(self, Props._can(0.008, 0.001), Props._mat(s[1]), Vector3(s[0], 0.0017, -0.022))
		Props._add(self, Props._box(0.026, 0.001, 0.036), Props._mat(Color(0.2, 0.22, 0.14)), Vector3(s[0], 0.0016, 0.007))
	var l := Label3D.new()
	l.text = "DECK + ME\nI owe him $40"
	l.font_size = 28
	l.pixel_size = 0.00028
	l.outline_size = 0
	l.modulate = Color(0.1, 0.1, 0.25)
	l.position = Vector3(0, 0.0016, 0.052)
	l.rotation.x = -PI / 2
	l.visibility_range_end = 3.0
	add_child(l)
	stain()


func stain() -> void:
	var deaths: int = Game.flags.get(&"deaths", 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	while _blood.size() < mini(deaths * 3, 14):
		_blood.append(Props._add(self, Props._can(rng.randf_range(0.006, 0.02), 0.0006), Props._mat(Color(0.22, 0.01, 0.01), 0.25),
			Vector3(rng.randf_range(-0.035, 0.035), 0.0022 + _blood.size() * 0.00003, rng.randf_range(-0.05, 0.05))))
