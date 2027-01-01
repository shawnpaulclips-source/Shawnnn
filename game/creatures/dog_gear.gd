class_name DogGear
extends Item
## A helmet, vest or bandana. Hold it against the dog and let go to put it on.

const TITLES := {&"helmet": "Dog helmet", &"vest": "Dog vest", &"bandana": "Bandana"}

var kind: StringName


static func make(what: StringName) -> DogGear:
	var g := DogGear.new()
	g.kind = what
	g.title = TITLES[what]
	g.add_to_group("dog_gear")
	g.add_child(look(what))
	g.size = {&"helmet": Vector3(0.15, 0.10, 0.18), &"vest": Vector3(0.22, 0.20, 0.28), &"bandana": Vector3(0.18, 0.06, 0.16)}[what]
	g.mass = {&"helmet": 0.7, &"vest": 1.2, &"bandana": 0.05}[what]
	g.box(g.size)
	return g


## The mesh alone, centred where it is worn and facing +Z like the dog.
static func look(what: StringName) -> Node3D:
	var n := Node3D.new()
	match what:
		&"helmet":
			var olive := Props._mat(Color(0.19, 0.21, 0.13), 0.8)
			var dome := SphereMesh.new()
			dome.radius = 0.068
			dome.height = 0.085
			dome.is_hemisphere = true
			dome.radial_segments = 20
			dome.rings = 8
			Props._add(n, dome, olive, Vector3(0, -0.01, 0))
			Props._add(n, Props._can(0.073, 0.010, 0.069), olive, Vector3(0, -0.012, 0))
			Props._add(n, Props._box(0.020, 0.018, 0.006), Props._mat(Color(0.05, 0.05, 0.05), 0.5), Vector3(0, 0.030, 0.056), Vector3(-0.6, 0, 0))
			for s in [-1.0, 1.0]:
				Props._add(n, Props._box(0.004, 0.09, 0.012), Props._mat(Color(0.12, 0.10, 0.06), 0.9), Vector3(0.062 * s, -0.055, 0), Vector3(0, 0, -0.18 * s))
		&"vest":
			var web := Props._mat(Color(0.23, 0.22, 0.14), 0.95)
			var dark := Props._mat(Color(0.10, 0.10, 0.08), 0.9)
			var tube := Props._can(0.118, 0.24, 0.128)
			tube.cap_top = false
			tube.cap_bottom = false
			Props._add(n, tube, web, Vector3.ZERO, Vector3(PI / 2, 0, 0)).scale = Vector3(0.84, 1, 1.04)
			for z in [-0.07, 0.07]:
				var strap := Props._can(0.131, 0.024)
				strap.cap_top = false
				strap.cap_bottom = false
				Props._add(n, strap, dark, Vector3(0, 0, z), Vector3(PI / 2, 0, 0)).scale = Vector3(0.85, 1, 1.04)
			for s in [-1.0, 1.0]:
				Props._add(n, Props._box(0.035, 0.07, 0.10), web, Vector3(0.115 * s, 0.01, 0), Vector3(0, 0, 0.1 * s))
			Props._add(n, Props._box(0.03, 0.022, 0.12), dark, Vector3(0, 0.138, 0))
		&"bandana":
			var red := Props._mat(Color(0.42, 0.03, 0.03), 0.95)
			var ring := TorusMesh.new()
			ring.inner_radius = 0.068
			ring.outer_radius = 0.088
			ring.rings = 20
			ring.ring_segments = 8
			Props._add(n, ring, red, Vector3.ZERO)
			var flap := PrismMesh.new()
			flap.size = Vector3(0.13, 0.11, 0.006)
			Props._add(n, flap, red, Vector3(0, -0.028, 0.112), Vector3(2.24, 0, 0))
	return n
