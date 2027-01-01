class_name Scrap
extends Item
## A piece cut or pulled off an animal: a leg, a tail, an ear. Counts as meat.

var part: StringName
var species: StringName


static func from_part(b: Beast, bone: StringName) -> Scrap:
	var s := Scrap.new()
	s.part = bone
	s.species = b.shape
	s.title = {&"Head": "Head", &"Tail1": "Tail", &"LeftEar": "Ear", &"RightEar": "Ear"}.get(bone, "Leg")
	s.add_to_group("food")
	s.set_meta("food_kind", "meat")
	var c: Array = b._caps[bone]
	var middle: Vector3 = (c[0] as Vector3).lerp(c[1], 0.5)
	s.mass = 0.08 if s.title == "Ear" else 0.8 * b.size
	b.get_parent().add_child(s)
	s.global_transform = b._place[bone].orthonormalized() * Transform3D(Basis.IDENTITY, middle)
	var origin := Transform3D(Basis.IDENTITY, -middle)
	for title in ["Part_" + bone, "CapEnd_" + bone]:
		var n: MeshInstance3D = b.skeleton.find_child(title, true, false)
		if n == null:
			continue
		# Shown in its rest shape: stiff, like the rest of the animal.
		var m := MeshInstance3D.new()
		m.mesh = n.mesh
		m.material_override = n.material_override.duplicate() if n.material_override else null
		m.transform = origin
		s.add_child(m)
	var bounds := b.skins[bone].mesh.get_aabb()
	s.size = bounds.size.max(Vector3.ONE * 0.02)
	s.box(s.size * 0.8, bounds.get_center() - middle)
	return s
