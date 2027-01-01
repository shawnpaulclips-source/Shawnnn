class_name ChewBone
extends Item
## Throw it and the dog brings it back.


func _init() -> void:
	super._init()
	title = "Bone"
	add_to_group("fetch")
	size = Vector3(0.26, 0.05, 0.07)
	mass = 0.3
	hold = Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO)
	shape_into(self, 0.115, 0.016, Props._mat(Color(0.72, 0.66, 0.50), 0.7))
	box(size)


static func shape_into(to: Node3D, half: float, r: float, mat: Material) -> void:
	Props._add(to, Props._can(r, half * 2.0), mat, Vector3.ZERO, Vector3(0, 0, PI / 2))
	var knob := SphereMesh.new()
	knob.radius = r * 1.35
	knob.height = r * 2.7
	knob.radial_segments = 12
	knob.rings = 6
	for x in [-half, half]:
		for z in [-r, r]:
			Props._add(to, knob, mat, Vector3(x, 0, z))
