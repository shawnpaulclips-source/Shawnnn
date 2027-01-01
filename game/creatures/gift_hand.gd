class_name GiftHand
extends Item
## Somebody's hand, still wearing the ring. A present from the dog.


func _init() -> void:
	super._init()
	title = "Hand with a ring"
	add_to_group("food")
	set_meta("food_kind", "meat")
	size = Vector3(0.10, 0.06, 0.19)
	mass = 0.4
	var skin := GoreLook.make(&"body", {"has_rest": false, "corrosion": 0.45, "grain_scale": 2.0, "noise_tex": ZombieModel.noise()})
	var meat := GoreLook.make(&"body", {"has_rest": false, "is_meat": true, "noise_tex": ZombieModel.noise()})
	for x in [-0.026, 0.0, 0.026]:
		Hand._pill(self, skin, 0.018, 0.095, Vector3(x, 0, 0), Vector3(PI / 2, 0, 0))
	for k in 4:
		var x := -0.033 + k * 0.022
		var n: float = [0.034, 0.041, 0.038, 0.029][k]
		Hand._pill(self, skin, 0.0092, n + 0.014, Vector3(x, -0.004, 0.045 + n * 0.5), Vector3(PI / 2 + 0.35, 0, 0))
		Hand._pill(self, skin, 0.0082, n * 0.8 + 0.012, Vector3(x, -0.022, 0.050 + n * 1.15), Vector3(PI / 2 + 1.0, 0, 0))
	Hand._pill(self, skin, 0.011, 0.06, Vector3(0.045, -0.008, 0.010), Vector3(PI / 2, 0.5, 0))
	Props._add(self, Props._can(0.026, 0.05, 0.030), skin, Vector3(0, 0, -0.055), Vector3(PI / 2, 0, 0))
	Props._add(self, Props._can(0.027, 0.012, 0.018), meat, Vector3(0, 0, -0.083), Vector3(-PI / 2, 0, 0))
	for s in [-1.0, 1.0]:
		Hand._pill(self, Props._mat(Color(0.68, 0.60, 0.44), 0.6), 0.006, 0.05, Vector3(0.010 * s, 0, -0.095), Vector3(PI / 2, 0.1 * s, 0))
	var gold := Props._mat(Color(0.85, 0.62, 0.20), 0.2, 1.0)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.0085
	ring.outer_radius = 0.0115
	ring.rings = 16
	ring.ring_segments = 6
	Props._add(self, ring, gold, Vector3(0.011, -0.006, 0.060), Vector3(PI / 2 + 0.35, 0, 0))
	Props._add(self, Props._box(0.005, 0.005, 0.005), Props._mat(Color(0.8, 0.9, 0.95), 0.05, 0.4), Vector3(0.011, 0.006, 0.056), Vector3(0.6, 0.7, 0))
	box(size)
