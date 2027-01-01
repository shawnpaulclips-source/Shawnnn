class_name LimbItem
extends Item
## A piece of zombie. It keeps its own copy of the skeleton, frozen in the pose
## it had when it came off.

var part: StringName
var _jaw_time := 0.0
var _skeleton: Skeleton3D


static func from_body(z: Zombie, bone: StringName, world: Transform3D) -> LimbItem:
	var limb := LimbItem.new()
	limb.part = bone
	limb.add_to_group("food")
	limb.set_meta("food_kind", "meat")
	limb.title = String(bone)
	limb.mass = 1.5 if bone != &"Head" else 4.0
	var rest := z.model.rest
	var joints: Array[StringName] = []
	for j in z.sim.pos:
		if BodyPlan.is_under(j, bone):
			joints.append(j)
	var centre := Vector3.ZERO
	for j in joints:
		centre += z.sim.pos[j]
	centre /= joints.size()
	z.get_parent().add_child(limb)
	limb.global_transform = Transform3D(world.basis.orthonormalized(), centre)
	var inv := limb.global_transform.affine_inverse()

	var bounds := AABB(inv * z.sim.pos[bone], Vector3.ZERO)
	for j in joints:
		if BodyPlan.PARTS.has(j) and z.sim.has(BodyPlan.PARTS[j][0]):
			var a := inv * z.sim.pos[j]
			var b: Vector3 = inv * z.sim.pos[BodyPlan.PARTS[j][0]]
			var r: float = BodyPlan.PARTS[j][1]
			var shape := CapsuleShape3D.new()
			shape.radius = r * 0.85
			shape.height = maxf(a.distance_to(b) + r, r * 2.0)
			var c := CollisionShape3D.new()
			c.shape = shape
			limb.add_child(c)
			var y := (b - a).normalized()
			c.transform = Transform3D(Basis(Quaternion(Vector3.UP, y)) if y.y > -0.999 else Basis.IDENTITY, (a + b) * 0.5)
			for e in [a, b]:
				bounds = bounds.merge(AABB(e - Vector3.ONE * r, Vector3.ONE * r * 2.0))
	limb.size = bounds.size

	var src := z.model.skeleton
	var sk := Skeleton3D.new()
	sk.name = "Skeleton"
	for i in src.get_bone_count():
		sk.add_bone(src.get_bone_name(i))
	for i in src.get_bone_count():
		sk.set_bone_parent(i, src.get_bone_parent(i))
		sk.set_bone_rest(i, src.get_bone_rest(i))
	for i in src.get_bone_count():
		sk.set_bone_pose(i, src.get_bone_pose(i))
	limb.add_child(sk)
	sk.global_transform = src.global_transform
	limb._skeleton = sk
	for n: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		if _belongs(z.model, n, bone):
			var was := n.visible
			if n.skin == null and n.get_parent() is BoneAttachment3D:
				# Brain, skull, eyes and teeth each ride one bone.
				var follow: String = n.get_parent().bone_name
				var seat: BoneAttachment3D = sk.get_node_or_null("On" + follow)
				if seat == null:
					seat = BoneAttachment3D.new()
					seat.name = "On" + follow
					sk.add_child(seat)
					seat.bone_name = follow
				var at := n.transform
				n.reparent(seat, false)
				n.transform = at
			else:
				n.reparent(sk)
				n.skeleton = n.get_path_to(sk)
			n.visible = was
	if bone == &"Head":
		limb._jaw_time = Zombie.JAW_SNAP_SECONDS
	return limb


## Which pieces travel with the severed part.
static func _belongs(m: ZombieModel, n: MeshInstance3D, bone: StringName) -> bool:
	var title := String(n.name)
	if title.begins_with("Cap_"):
		var joint := StringName(title.trim_prefix("Cap_"))
		return joint != bone and _under(m, joint, bone)
	if title.begins_with("CapEnd_"):
		return _under(m, StringName(title.trim_prefix("CapEnd_")), bone)
	if title == "Bone_NeckTop":
		return bone == &"Head"
	for prefix in ["Part_", "Flesh_", "Bone_", "Artery_"]:
		if title.begins_with(prefix):
			title = title.trim_prefix(prefix)
			break
	if m.skeleton.find_bone(title) >= 0 or m.skeleton.find_bone(title + "Proximal") >= 0 or title == "Torso":
		return _under(m, StringName(title), bone)
	# Anything else goes by the bone its first vertex follows.
	if n.mesh == null:
		return false
	if n.skin == null:
		return n.get_parent() is BoneAttachment3D and _under(m, StringName(n.get_parent().bone_name), bone)
	var arrays := n.mesh.surface_get_arrays(0)
	if arrays[Mesh.ARRAY_BONES] == null:
		return false
	var bind: int = arrays[Mesh.ARRAY_BONES][0]
	var index := n.skin.get_bind_bone(bind)
	if index < 0:
		index = m.skeleton.find_bone(n.skin.get_bind_name(bind))
	return index >= 0 and _under(m, StringName(m.skeleton.get_bone_name(index)), bone)


static func _under(m: ZombieModel, name_of: StringName, bone: StringName) -> bool:
	var i := m.skeleton.find_bone(name_of)
	if i < 0:
		i = m.skeleton.find_bone(String(name_of) + "Proximal")
	while i >= 0:
		if m.skeleton.get_bone_name(i) == bone:
			return true
		i = m.skeleton.get_bone_parent(i)
	return false


static func tooth(parent: Node, at: Vector3, velocity: Vector3) -> void:
	var t := LimbItem.new()
	t.title = "Tooth"
	t.size = Vector3(0.01, 0.014, 0.01)
	t.mass = 0.05
	t.box(Vector3(0.012, 0.016, 0.012))
	var m := MeshInstance3D.new()
	var shape := PrismMesh.new()
	shape.size = Vector3(0.01, 0.016, 0.008)
	shape.material = StandinBody._bone()
	m.mesh = shape
	t.add_child(m)
	parent.add_child(t)
	t.global_position = at
	t.linear_velocity = velocity
	t.angular_velocity = Vector3(9, 4, 7)


func _ready() -> void:
	body_entered.connect(_landed)
	contact_monitor = true
	max_contacts_reported = 1


func _landed(_body: Node) -> void:
	if linear_velocity.length() > 1.0 and mass > 0.1:
		Sfx.play(&"limb_drop", global_position)


func _process(dt: float) -> void:
	if _jaw_time <= 0.0:
		return
	_jaw_time -= dt
	var b := _skeleton.find_bone("Jaw")
	if b >= 0:
		var open := 0.35 * absf(sin(_jaw_time * 9.0)) if _jaw_time > 0.0 else 0.2
		_skeleton.set_bone_pose_rotation(b, _skeleton.get_bone_rest(b).basis.get_rotation_quaternion()
			* Quaternion(Vector3.RIGHT, open))
