class_name WLChalk
extends Item
## Marks walls. Hold the tip to a surface and draw. WLMarks also draws for
## bloody things held the same way.

func _init() -> void:
	super._init()
	title = "Chalk"
	size = Vector3(0.016, 0.016, 0.08)
	mass = 0.02
	box(size)
	hold = Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.06))
	Props._add(self, Props._can(0.007, 0.08), Props._mat(Color(0.82, 0.8, 0.72), 1.0), Vector3.ZERO, Vector3(PI / 2, 0, 0))
