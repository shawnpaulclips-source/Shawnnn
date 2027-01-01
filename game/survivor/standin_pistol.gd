class_name StandinPistol
extends Item
## What the survivor carries until weapons/m9_pistol exists. It points and clicks.

var muzzle := Vector3(0, 0.045, -0.12)
var muzzle_dir := Vector3.FORWARD


func _init() -> void:
	super._init()
	title = "Pistol"
	mass = 0.95
	size = Vector3(0.035, 0.14, 0.21)
	hold = Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3.ZERO)
	add_to_group("guns")
	var steel := Props._mat(Color(0.07, 0.07, 0.075), 0.35, 0.7)
	Props._add(self, Props._box(0.028, 0.032, 0.2), steel, Vector3(0, 0.045, -0.02))
	Props._add(self, Props._box(0.026, 0.11, 0.045), Props._mat(Color(0.05, 0.045, 0.04), 0.8), Vector3(0, -0.02, 0.05), Vector3(0.2, 0, 0))
	Props._add(self, Props._box(0.008, 0.008, 0.05), steel, Vector3(0, 0.005, 0.0))
	box(size)


func use() -> void:
	Sfx.play(&"gun_empty", global_position)
