class_name StandinBody
## A rough zombie made from code, used until the real model lands. It follows
## the same part names, so nothing else knows the difference.

const BONES := [&"Hips", &"Spine", &"Chest", &"UpperChest", &"Neck", &"Head", &"Jaw",
	&"LeftUpperArm", &"LeftLowerArm", &"LeftHand", &"RightUpperArm", &"RightLowerArm", &"RightHand",
	&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"RightUpperLeg", &"RightLowerLeg", &"RightFoot"]

static var _bump: FastNoiseLite


static func build(m: ZombieModel, parent: Node3D) -> void:
	_bump = FastNoiseLite.new()
	_bump.frequency = 9.0
	var sk := Skeleton3D.new()
	sk.name = "Skeleton"
	parent.add_child(sk)
	m.skeleton = sk
	m.rest = BodyPlan.STANDIN_REST.duplicate()
	m.rest.erase(&"Jaw")
	for b in BONES:
		sk.add_bone(b)
	for b in BONES:
		var up: StringName = &"Head" if b == &"Jaw" else BodyPlan.PARENT.get(b, &"")
		var at := BodyPlan.STANDIN_REST[b]
		if up != &"":
			sk.set_bone_parent(sk.find_bone(b), sk.find_bone(up))
			at -= BodyPlan.STANDIN_REST[up]
		sk.set_bone_rest(sk.find_bone(b), Transform3D(Basis.IDENTITY, at))
	sk.reset_bone_poses()

	_torso(sk)
	_head(sk)
	for side in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		_limb(sk, side + "UpperArm", [[0.0, 0.058], [0.15, 0.063], [0.5, 0.05], [0.85, 0.042], [1.0, 0.043]])
		_limb(sk, side + "LowerArm", [[0.0, 0.043], [0.25, 0.046], [0.7, 0.032], [1.0, 0.027]])
		_hand(sk, side, s)
		_limb(sk, side + "UpperLeg", [[0.0, 0.088], [0.2, 0.092], [0.6, 0.072], [1.0, 0.056]])
		_limb(sk, side + "LowerLeg", [[0.0, 0.056], [0.25, 0.061], [0.7, 0.042], [1.0, 0.036]])
		_foot(sk, side)
	_insides(sk)


static func _mesh(sk: Skeleton3D, title: String, st: SurfaceTool, mat: Material = null) -> MeshInstance3D:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = title
	mi.mesh = st.commit()
	sk.add_child(mi)
	mi.skin = sk.create_skin_from_rest_transforms()
	mi.skeleton = NodePath("..")
	if mat:
		mi.material_override = mat
	return mi


static func _vert(st: SurfaceTool, sk: Skeleton3D, p: Vector3, bones: Array, weights: Array) -> void:
	var ids := PackedInt32Array([0, 0, 0, 0])
	var w := PackedFloat32Array([0, 0, 0, 0])
	for i in bones.size():
		ids[i] = sk.find_bone(bones[i])
		w[i] = weights[i]
	st.set_bones(ids)
	st.set_weights(w)
	st.set_uv(Vector2(p.x, p.y))
	st.add_vertex(p)


## Closed tube through rings of [centre, half-width, half-depth, bones, weights].
static func _loft(sk: Skeleton3D, rings: Array, along: Basis, sides: int, rough: float) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := rings.size()
	for r in rings:
		for i in sides:
			var a := TAU * i / sides
			var p: Vector3 = r[0] + along.x * cos(a) * r[1] + along.z * sin(a) * r[2]
			p += (p - r[0]).normalized() * _bump.get_noise_3dv(p) * rough
			_vert(st, sk, p, r[3], r[4])
	_vert(st, sk, rings[0][0], rings[0][3], rings[0][4])
	_vert(st, sk, rings[n - 1][0], rings[n - 1][3], rings[n - 1][4])
	for k in n - 1:
		for i in sides:
			var j := (i + 1) % sides
			var a := k * sides + i
			var b := k * sides + j
			for v in [a, b, a + sides, b, b + sides, a + sides]:
				st.add_index(v)
	for i in sides:
		var j := (i + 1) % sides
		for v in [n * sides, j, i, n * sides + 1, (n - 1) * sides + i, (n - 1) * sides + j]:
			st.add_index(v)
	return st


static func _torso(sk: Skeleton3D) -> void:
	# height, half-width, half-depth, forward offset
	var shape := [[0.83, 0.09, 0.08, 0.0], [0.87, 0.155, 0.11, -0.005], [0.93, 0.17, 0.12, -0.01],
		[1.0, 0.15, 0.105, 0.0], [1.08, 0.135, 0.09, 0.005], [1.16, 0.15, 0.1, 0.005],
		[1.25, 0.17, 0.115, 0.005], [1.34, 0.185, 0.118, 0.0], [1.41, 0.19, 0.1, -0.005],
		[1.47, 0.15, 0.075, -0.01], [1.5, 0.075, 0.06, -0.01], [1.54, 0.055, 0.056, -0.005],
		[1.585, 0.052, 0.055, 0.0]]
	var chain := [&"Hips", &"Spine", &"Chest", &"UpperChest", &"Neck"]
	var rings := []
	for s in shape:
		var y: float = s[0]
		var bones := [&"Hips"]
		var weights := [1.0]
		for i in range(chain.size() - 1, 0, -1):
			var here := BodyPlan.STANDIN_REST[chain[i]].y
			if y > here - 0.05:
				var w := clampf((y - here + 0.05) / 0.1, 0.0, 1.0)
				bones = [chain[i], chain[i - 1]]
				weights = [w, 1.0 - w]
				break
		rings.append([Vector3(0, y, s[3]), s[1], s[2], bones, weights])
	_mesh(sk, "Part_Torso", _loft(sk, rings, Basis.IDENTITY, 28, 0.012))


static func _limb(sk: Skeleton3D, bone: String, profile: Array) -> void:
	var a := BodyPlan.STANDIN_REST[StringName(bone)]
	var b := BodyPlan.STANDIN_REST[BodyPlan.PARTS[StringName(bone)][0]]
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.BACK).normalized()
	var along := Basis(side, dir, side.cross(dir))
	var rings := [[a - dir * 0.018, profile[0][1] * 0.6, profile[0][1] * 0.6, [bone], [1.0]]]
	for k in 11:
		var t := k / 10.0
		var r: float = profile[0][1]
		for i in profile.size() - 1:
			if t >= profile[i][0]:
				r = lerpf(profile[i][1], profile[i + 1][1],
					smoothstep(0.0, 1.0, (t - profile[i][0]) / (profile[i + 1][0] - profile[i][0])))
		rings.append([a.lerp(b, t), r, r, [bone], [1.0]])
	rings.append([b + dir * 0.014, rings[-1][1] * 0.6, rings[-1][1] * 0.6, [bone], [1.0]])
	_mesh(sk, "Part_" + bone, _loft(sk, rings, along, 16, 0.008))
	_stump(sk, bone, a, -dir, profile[0][1])


## Raw ends for both sides of a joint.
static func _stump(sk: Skeleton3D, bone: String, at: Vector3, toward_body: Vector3, r: float) -> void:
	var side := toward_body.cross(Vector3.BACK if absf(toward_body.z) < 0.9 else Vector3.UP).normalized()
	var along := Basis(side, toward_body, side.cross(toward_body))
	var holder: StringName = BodyPlan.PARENT[StringName(bone)]
	for end in [["Cap_", holder, -1.0], ["CapEnd_", StringName(bone), 1.0]]:
		var dir: Vector3 = toward_body * end[2]
		var rings := []
		for k in 5:
			var t := k / 4.0
			var w := r * 1.06 * sqrt(maxf(0.02, 1.0 - t * t))
			rings.append([at + dir * (0.004 + t * 0.022), w, w, [end[1]], [1.0]])
		var b2 := Basis(along.x * end[2], dir, along.z)
		var mi := _mesh(sk, end[0] + bone, _loft(sk, rings, b2, 14, 0.016), _raw())
		var bone_rings := []
		for k in 4:
			var w := r * (0.3 if k < 3 else 0.17)
			bone_rings.append([at + dir * (0.01 + k * 0.014), w, w, [end[1]], [1.0]])
		var stub := _loft(sk, bone_rings, b2, 9, 0.006)
		stub.generate_normals()
		stub.commit(mi.mesh)
		mi.material_override = null
		mi.mesh.surface_set_material(0, _raw())
		mi.mesh.surface_set_material(1, _bone())


static func _raw() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.34, 0.02, 0.022)
	m.roughness = 0.2
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _bone() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.72, 0.62, 0.46)
	m.roughness = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _ball(sk: Skeleton3D, title: String, bone: StringName, at: Vector3, size: Vector3,
		mat: Material, shape: Callable, rings := 18, sides := 24) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rings + 1:
		var v := PI * r / rings
		for i in sides:
			var u := TAU * i / sides
			var d := Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u))
			var p := at + d * size
			if shape.is_valid():
				p = shape.call(p, d)
			_vert(st, sk, p, [bone], [1.0])
	for r in rings:
		for i in sides:
			var j := (i + 1) % sides
			var a := r * sides + i
			var b := r * sides + j
			for x in [a, a + sides, b, b, a + sides, b + sides]:
				st.add_index(x)
	return _mesh(sk, title, st, mat)


static func _dent(p: Vector3, at: Vector3, r: float, depth: Vector3) -> Vector3:
	return p + depth * (1.0 - smoothstep(0.0, r, p.distance_to(at)))


static func _head(sk: Skeleton3D) -> void:
	var c := Vector3(0, 1.69, 0.0)
	var skull := func(p: Vector3, d: Vector3) -> Vector3:
		if p.y < 1.66:
			var t := clampf((1.66 - p.y) / 0.09, 0.0, 1.0)
			p.x *= 1.0 - 0.32 * t
			p.z = lerpf(p.z, p.z * 0.75 + 0.012, t)
		for s in [-1.0, 1.0]:
			p = _dent(p, Vector3(0.034 * s, 1.692, 0.092), 0.030, Vector3(0, 0, -0.030))
			p = _dent(p, Vector3(0.06 * s, 1.645, 0.07), 0.035, Vector3(-0.012 * s, 0, -0.012))
			p = _dent(p, Vector3(0.034 * s, 1.725, 0.09), 0.028, Vector3(0, 0, 0.009))
			p = _dent(p, Vector3(0.082 * s, 1.68, -0.005), 0.022, Vector3(0.016 * s, 0, 0))
		p = _dent(p, Vector3(0, 1.672, 0.1), 0.02, Vector3(0, 0, 0.018))
		p = _dent(p, Vector3(0, 1.632, 0.085), 0.030, Vector3(0, 0, -0.034))
		return p + d * _bump.get_noise_3dv(p * 1.6) * 0.007
	_ball(sk, "Part_Head", &"Head", c, Vector3(0.08, 0.108, 0.098), null, skull, 34, 40)
	_ball(sk, "Jaw_Mesh", &"Jaw", Vector3(0, 1.607, 0.038), Vector3(0.048, 0.022, 0.05), _raw(),
		func(p: Vector3, d: Vector3) -> Vector3:
			return p + d * _bump.get_noise_3dv(p * 2.0) * 0.008, 10, 16)
	for s in [-1.0, 1.0]:
		for row in [[1.628, &"Jaw"], [1.643, &"Head"]]:
			for i in 4:
				_ball(sk, "Tooth", row[1], Vector3(s * (0.005 + i * 0.0085), row[0], 0.083 - i * i * 0.0022),
					Vector3(0.0038, 0.0075, 0.003), _bone(), Callable(), 4, 6)
		var eye := StandardMaterial3D.new()
		eye.albedo_color = Color(0.75, 0.72, 0.5)
		eye.roughness = 0.1
		eye.emission_enabled = true
		eye.emission = Color(0.75, 0.95, 0.35)
		eye.emission_energy_multiplier = 0.25
		_ball(sk, "Organ_Eye" + ("L" if s > 0 else "R"), &"Head", Vector3(0.034 * s, 1.692, 0.066),
			Vector3.ONE * 0.0135, eye, Callable(), 8, 12)
	_stump(sk, "Head", Vector3(0, 1.585, 0), Vector3.DOWN, 0.053)


static func _hand(sk: Skeleton3D, side: String, s: float) -> void:
	var bone := side + "Hand"
	var a := BodyPlan.STANDIN_REST[StringName(bone)]
	var along := Basis(Vector3.BACK, Vector3(s, 0, 0), Vector3.BACK.cross(Vector3(s, 0, 0)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pieces := [_loft(sk, [[a - Vector3(s * 0.012, 0, 0), 0.016, 0.014, [bone], [1.0]],
		[a, 0.028, 0.019, [bone], [1.0]], [a + Vector3(s * 0.045, 0, 0), 0.042, 0.016, [bone], [1.0]],
		[a + Vector3(s * 0.088, 0, 0), 0.038, 0.011, [bone], [1.0]]], along, 12, 0.006)]
	for f in 5:
		var root := a + Vector3(s * 0.082, 0, 0.03 - f * 0.02)
		var out := Vector3(s, -0.25, 0).normalized()
		var size := 0.085 - absf(f - 1.5) * 0.009
		if f == 4:
			root = a + Vector3(s * 0.03, 0, 0.036)
			out = Vector3(s * 0.7, -0.15, 0.7).normalized()
			size = 0.06
		var x := out.cross(Vector3.UP).normalized()
		var fb := Basis(x, out, x.cross(out))
		var bend := Vector3(0, -0.022, 0)
		_mesh(sk, "Part_" + side + ["Index", "Middle", "Ring", "Little", "Thumb"][f], _loft(sk, [[root, 0.0095, 0.0095, [bone], [1.0]],
			[root + out * size * 0.5, 0.0085, 0.0085, [bone], [1.0]],
			[root + out * size * 0.85 + bend, 0.007, 0.007, [bone], [1.0]],
			[root + out * size + bend * 1.9, 0.003, 0.003, [bone], [1.0]]], fb, 7, 0.003))
	for p: SurfaceTool in pieces:
		st.append_from(p.commit(), 0, Transform3D.IDENTITY)
	_mesh(sk, "Part_" + bone, st)
	_stump(sk, bone, a, Vector3(-s, 0, 0), 0.029)


static func _foot(sk: Skeleton3D, side: String) -> void:
	var bone := side + "Foot"
	var a := BodyPlan.STANDIN_REST[StringName(bone)]
	_ball(sk, "Part_" + bone, StringName(bone), a + Vector3(0, -0.045, 0.06), Vector3(0.043, 0.045, 0.125),
		null, func(p: Vector3, _d: Vector3) -> Vector3:
			p.y = maxf(p.y, 0.002)
			if p.z > a.z + 0.06:
				p.y *= 0.72
			elif p.z < a.z + 0.03:
				p.y = p.y * 1.25
			return p, 14, 18)
	_stump(sk, bone, a, Vector3.UP, 0.037)


static func _insides(sk: Skeleton3D) -> void:
	var organ := _raw()
	organ.albedo_color = Color(0.42, 0.05, 0.07)
	var lump := func(p: Vector3, d: Vector3) -> Vector3:
		return p + d * _bump.get_noise_3dv(p * 2.0) * 0.02
	_ball(sk, "Organ_Brain", &"Head", Vector3(0, 1.72, -0.005), Vector3(0.06, 0.055, 0.072), _raw(), lump)
	_ball(sk, "Organ_Heart", &"UpperChest", Vector3(0.02, 1.32, 0.03), Vector3(0.035, 0.048, 0.035), organ, lump)
	for s in [-1.0, 1.0]:
		_ball(sk, "Organ_Lung" + ("L" if s > 0 else "R"), &"UpperChest", Vector3(0.082 * s, 1.33, -0.01),
			Vector3(0.05, 0.095, 0.058), organ, lump)
		for i in 7:
			var y := 1.20 + i * 0.03
			var w := 0.15 - absf(i - 3.0) * 0.008
			var pts := []
			for k in 9:
				var t := PI * (0.04 + 0.9 * k / 8.0)
				pts.append(Vector3(s * sin(t) * w, y + 0.025 * cos(t) * -1.0, -cos(t) * 0.088))
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for k in 8:
				var d: Vector3 = (pts[k + 1] - pts[k]).normalized()
				var x := d.cross(Vector3.UP).normalized()
				st.append_from(_loft(sk, [[pts[k], 0.006, 0.008, [&"Chest"], [1.0]],
					[pts[k + 1], 0.006, 0.008, [&"Chest"], [1.0]]], Basis(x, d, x.cross(d)), 6, 0.0).commit(),
					0, Transform3D.IDENTITY)
			_mesh(sk, "Rib_%s_%02d" % ["L" if s > 0 else "R", i + 3], st, _bone())
	for side in ["Left", "Right"]:
		for part in ["UpperArm", "LowerArm", "UpperLeg", "LowerLeg"]:
			var bone := StringName(side + part)
			var a := BodyPlan.STANDIN_REST[bone]
			var b := BodyPlan.STANDIN_REST[BodyPlan.PARTS[bone][0]]
			var d := (b - a).normalized()
			var x := d.cross(Vector3.BACK).normalized()
			var r := BodyPlan.PARTS[bone][1] * 0.3 as float
			var rings := []
			for e in [[0.02, 1.3], [0.15, 0.9], [0.85, 0.85], [0.98, 1.3]]:
				rings.append([a.lerp(b, e[0]), r * e[1], r * e[1], [bone], [1.0]])
			_mesh(sk, "Bone_" + bone, _loft(sk, rings, Basis(x, d, x.cross(d)), 8, 0.0), _bone())
