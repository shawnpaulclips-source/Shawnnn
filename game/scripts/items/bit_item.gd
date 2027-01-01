class_name BitItem
extends Item
## Something pulled out of a body: an eye, a finger, a heart, a rib.

const RIB_STABS := 5

var kind: StringName
var _stabs_left := RIB_STABS


static func from_bit(z: Zombie, bit: Dictionary, with: Array[MeshInstance3D] = []) -> BitItem:
	var b := BitItem.new()
	b.kind = bit.kind
	b.title = {&"eye": "Eye", &"finger": "Finger", &"jaw": "Jaw", &"rib": "Rib"}.get(bit.kind, String(bit.name).trim_prefix("Organ_"))
	b.mass = 0.1 if bit.kind in [&"eye", &"finger"] else 0.35
	b.add_to_group("food")
	b.set_meta("food_kind", "meat")
	var n: MeshInstance3D = bit.mesh
	var world := z._part_transform(bit.joint)
	z.get_parent().add_child(b)
	b.global_transform = Transform3D(world.basis.orthonormalized(), world * (bit.centre as Vector3))
	for piece: MeshInstance3D in [n] + with:
		var was := piece.global_transform
		piece.reparent(b)
		piece.visible = true
		if piece.skin:
			piece.skin = null
			piece.skeleton = NodePath()
			piece.transform = Transform3D(Basis.IDENTITY, -(bit.centre as Vector3))
		else:
			piece.global_transform = was
	var bounds := n.transform * n.mesh.get_aabb()
	b.size = bounds.size.max(Vector3.ONE * 0.02)
	b.box(b.size)
	if bit.kind == &"rib":
		# Held like a stake, the broken end pointing out of the fist.
		b.blade_base = Vector3(0, 0, -0.03)
		b.blade_tip = Vector3(0, 0, -0.16)
		b.hold = Transform3D(Basis(Vector3.UP, 0.5), Vector3(0, 0, -0.05))
	return b


## A rib lasts about five stabs, then it is only a splinter.
func wear_out() -> void:
	_stabs_left -= 1
	if _stabs_left == 0:
		blade_tip = blade_base
		Sfx.play(&"bone_break", global_position)
