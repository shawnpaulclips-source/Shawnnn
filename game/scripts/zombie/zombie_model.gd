class_name ZombieModel
extends RefCounted
## Turns either the real model (res://models/zombie/zombie.glb) or a built-in
## stand-in into one skeleton plus named pieces, and prepares both for wounds.
## Names: Part_<Bone>, Cap_<Bone>, CapEnd_<Bone>, Flesh_<Bone>, Organ_*, Rib_*, Bone_*.

const GLB := "res://models/zombie/zombie.glb"

var skeleton: Skeleton3D
var rest: Dictionary[StringName, Vector3] = {}
var eye_centre := Vector3.ZERO
var brain_centre := Vector3.ZERO
## bone -> skin mesh covering it
var skins: Dictionary[StringName, MeshInstance3D] = {}
## skin mesh -> meat layer under it
var meat: Dictionary[MeshInstance3D, MeshInstance3D] = {}
var caps: Dictionary[StringName, MeshInstance3D] = {}
var cap_ends: Dictionary[StringName, MeshInstance3D] = {}
## Meshes only shown once their region is opened.
var inside: Array[MeshInstance3D] = []
var eyes: Array[MeshInstance3D] = []
## Parts that share the wounds of a bigger one: skin mesh -> meat layers of its panels.
var panels: Dictionary[MeshInstance3D, Array] = {}
## Small things that come out or off by hand: {name, mesh, kind, joint, centre}.
var bits: Array[Dictionary] = []
var is_standin := false
## The whole untouched body in a few draw calls. Swapped for the separate
## pieces by open() the first time anything cuts, breaks or pulls it.
var whole: MeshInstance3D

## {mesh, skin} for middle and far distances.
var lods: Array[Dictionary] = []
var _far: MeshInstance3D
var _lod := 0
var _around: Dictionary[String, StringName] = {}
var _pieces: Array[MeshInstance3D] = []

## Skin panels, and the part whose wounds and material they share.
const PANEL_OF: Dictionary[StringName, StringName] = {
	&"Chest": &"Torso", &"Belly": &"Torso", &"Scalp": &"Head"}
## Beyond this many metres an unhurt body is drawn with fewer triangles.
const LOD_NEAR := 5.0
const LOD_FAR := 12.0

const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Little"]

static var _noise: NoiseTexture2D
static var _shader: Shader
static var _whole_cache: Dictionary[String, ArrayMesh] = {}
static var _lod_cache: Dictionary[String, Dictionary] = {}
static var _rest_cache: Dictionary[Mesh, ArrayMesh] = {}


static func noise() -> NoiseTexture2D:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.012
		n.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		_noise.generate_mipmaps = true
		_noise.noise = n
	return _noise


## `path` picks another body with the same bone and part names. Empty or missing
## falls back to the normal zombie, and that to the stand-in.
static func create(parent: Node3D, path := "") -> ZombieModel:
	var m := ZombieModel.new()
	if path == "" or not ResourceLoader.exists(path):
		path = GLB
	if ResourceLoader.exists(path):
		m._from_scene(load(path).instantiate(), parent)
	else:
		m.is_standin = true
		path = "standin"
		StandinBody.build(m, parent)
	m._prepare()
	m._merge(path)
	return m


func _from_scene(root: Node3D, parent: Node3D) -> void:
	parent.add_child(root)
	skeleton = root.find_children("*", "Skeleton3D", true, false)[0]
	for a in root.find_children("*", "AnimationPlayer", true, false):
		a.queue_free()
	for joint in BodyPlan.STANDIN_REST:
		var b := skeleton.find_bone(joint)
		# The jaw turns with the head, it is not a point of its own.
		if b >= 0 and joint != &"Jaw":
			rest[joint] = skeleton.get_bone_global_rest(b).origin
	var scale_to := rest[&"Head"].y / BodyPlan.STANDIN_REST[&"Head"].y
	if not rest.has(&"HeadTop"):
		rest[&"HeadTop"] = rest[&"Head"] + Vector3(0, 0.22 * scale_to, 0.01)
	for side in ["Left", "Right"]:
		var hand := StringName(side + "Hand")
		var out := (rest[hand] - rest[StringName(side + "LowerArm")]).normalized()
		rest[StringName(side + "HandEnd")] = rest[hand] + out * 0.09
		var toes := StringName(side + "Toes")
		if not rest.has(toes):
			rest[toes] = rest[StringName(side + "Foot")] + Vector3(0, -0.06, 0.15)


func _prepare() -> void:
	if _shader == null:
		_shader = GoreLook.shader(&"body")
	brain_centre = rest[&"Head"].lerp(rest[&"HeadTop"], 0.62)
	eye_centre = rest[&"Head"].lerp(rest[&"HeadTop"], 0.5) + Vector3(0, 0, 0.085)
	for n: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		var title := String(n.name)
		if title.begins_with("Part_"):
			_prepare_skin(n, title.trim_prefix("Part_"))
		elif title.begins_with("CapEnd_"):
			cap_ends[StringName(title.trim_prefix("CapEnd_"))] = n
			if not is_standin:
				n.material_override = _raw_end()
			n.visible = false
		elif title.begins_with("Cap_"):
			caps[StringName(title.trim_prefix("Cap_"))] = n
			if not is_standin:
				n.material_override = _raw_end()
			n.visible = false
		elif title.begins_with("Break"):
			n.visible = false # Shown by whatever breaks the bone.
		elif title.begins_with("Organ_Eye") or title.begins_with("Eye"):
			eyes.append(n)
			if not is_standin:
				var old := n.get_active_material(0)
				var tex: Texture2D = old.albedo_texture if old is BaseMaterial3D else null
				n.material_override = GoreLook.make(&"eye", {"has_albedo": tex != null, "albedo_tex": tex})
		elif title.begins_with("Bone_Teeth") or title == "Organ_Tongue":
			pass # Seen through the open mouth, so always drawn.
		elif title.begins_with("Organ_") or title.begins_with("Rib_") \
				or title.begins_with("Bone_") or title.begins_with("Artery_") or title.begins_with("Cavity_"):
			# These sit too close under the skin and would poke through it.
			if not title.ends_with("Shoulder") and title not in ["Rib_L_01", "Rib_R_01", "Bone_Sternum"]:
				inside.append(n)
			n.visible = false
	for panel in PANEL_OF:
		if skins.has(panel) and skins.has(PANEL_OF[panel]):
			var big := skins[PANEL_OF[panel]]
			var small := skins[panel]
			small.material_override = big.material_override
			meat[small].material_override = meat[big].material_override
			if not panels.has(big):
				panels[big] = []
			panels[big].append(meat[small])
			skins.erase(panel)
	# Every joint maps to a skin, falling back to its nearest covered ancestor.
	for joint in rest:
		var at: StringName = joint
		while not skins.has(at) and BodyPlan.PARENT.has(at):
			at = BodyPlan.PARENT[at]
		if skins.has(at):
			skins[joint] = skins[at]
		elif skins.has(&"Torso"):
			skins[joint] = skins[&"Torso"]
	skins.erase(&"Torso")
	for n: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		var kind := _bit_kind(String(n.name))
		if kind != &"":
			var joint := joint_of(n)
			if joint != &"":
				bits.append({"name": n.name, "mesh": n, "kind": kind, "joint": joint, "centre": rest_centre(n)})


static func _bit_kind(title: String) -> StringName:
	if title.begins_with("Organ_Eye"):
		return &"eye"
	if title.begins_with("Organ_") and title not in ["Organ_Brain", "Organ_Tongue"]:
		return &"organ"
	if title.begins_with("Rib_"):
		return &"rib"
	if title in ["Part_Jaw", "Jaw_Mesh", "Bone_Jaw"]:
		return &"jaw"
	for f: String in FINGERS:
		if title == "Part_Left" + f or title == "Part_Right" + f:
			return &"finger"
	return &""


## The skin that hides a bone, organ or artery.
func skin_around(n: MeshInstance3D) -> MeshInstance3D:
	var title := String(n.name)
	var joint := StringName(title.get_slice("_", 1))
	for f: String in FINGERS:
		if joint == StringName("Left" + f) or joint == StringName("Right" + f):
			return skins.get(joint)
	if not BodyPlan.PARTS.has(joint):
		if not _around.has(title):
			_around[title] = &"Head" if title == "Bone_NeckTop" else joint_of(n)
		joint = _around[title]
	return skins.get(joint)


## Takes the lid off, so the brain shows.
func open_skull() -> void:
	var lid: MeshInstance3D = skeleton.find_child("Bone_SkullCap", true, false)
	if lid:
		inside.erase(lid)
		lid.visible = false


## The simulated part a mesh moves with.
func joint_of(n: MeshInstance3D) -> StringName:
	var index := -1
	if n.skin:
		var arrays := n.mesh.surface_get_arrays(0)
		var best := 0.0
		for i in 4:
			if arrays[Mesh.ARRAY_WEIGHTS][i] > best:
				best = arrays[Mesh.ARRAY_WEIGHTS][i]
				var bind: int = arrays[Mesh.ARRAY_BONES][i]
				index = n.skin.get_bind_bone(bind)
				if index < 0:
					index = skeleton.find_bone(n.skin.get_bind_name(bind))
	elif n.get_parent() is BoneAttachment3D:
		index = skeleton.find_bone(n.get_parent().bone_name)
	while index >= 0:
		var b := StringName(skeleton.get_bone_name(index))
		if BodyPlan.PARTS.has(b):
			return b
		index = skeleton.get_bone_parent(index)
	return &""


## Middle of a mesh in rest space.
func rest_centre(n: MeshInstance3D) -> Vector3:
	var c := n.mesh.get_aabb().get_center()
	if n.skin == null and n.get_parent() is BoneAttachment3D:
		return skeleton.get_bone_global_rest(skeleton.find_bone(n.get_parent().bone_name)) * (n.transform * c)
	return c


static func _raw_end() -> ShaderMaterial:
	var m := GoreLook.body(true)
	m.set_shader_parameter("has_rest", false)
	return m


func _prepare_skin(n: MeshInstance3D, bone: String) -> void:
	var tex: Texture2D = null
	var old := n.get_active_material(0)
	if old is BaseMaterial3D:
		tex = old.albedo_texture
	n.mesh = with_rest_positions(n.mesh)
	n.material_override = _material(false, tex)
	skins[StringName(bone)] = n
	var under: MeshInstance3D = skeleton.find_child("Flesh_" + bone, true, false)
	if under == null:
		under = MeshInstance3D.new()
		under.name = "Flesh_" + bone
		under.mesh = n.mesh
		under.skin = n.skin
		n.get_parent().add_child(under)
		under.skeleton = n.skeleton
		under.transform = n.transform
		under.material_override = _material(true, null)
		under.material_override.set_shader_parameter("shrink", 0.009)
	else:
		var raw := under.get_active_material(0)
		under.mesh = with_rest_positions(under.mesh)
		under.material_override = _material(true, raw.albedo_texture if raw is BaseMaterial3D else null)
	under.visible = false
	meat[n] = under


func _material(is_meat: bool, tex: Texture2D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("noise_tex", noise())
	mat.set_shader_parameter("is_meat", is_meat)
	mat.set_shader_parameter("has_albedo", tex != null)
	if tex:
		mat.set_shader_parameter("albedo_tex", tex)
	return mat


## Copies vertex rest positions into CUSTOM0, where skinning cannot move them.
static func with_rest_positions(mesh: Mesh) -> ArrayMesh:
	if _rest_cache.has(mesh):
		return _rest_cache[mesh]
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var custom := PackedFloat32Array()
		custom.resize(verts.size() * 3)
		for i in verts.size():
			custom[i * 3] = verts[i].x
			custom[i * 3 + 1] = verts[i].y
			custom[i * 3 + 2] = verts[i].z
		arrays[Mesh.ARRAY_CUSTOM0] = custom
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		out.surface_set_material(s, mesh.surface_get_material(s))
	if mesh.resource_path != "":
		_rest_cache[mesh] = out
	return out


## Builds `whole` from everything visible, one surface per look.
func _merge(key: String) -> void:
	for n: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		if n.visible and not eyes.has(n):
			_pieces.append(n)
	if not _whole_cache.has(key):
		_whole_cache[key] = _merged()
	whole = MeshInstance3D.new()
	whole.name = "Whole"
	whole.mesh = _whole_cache[key]
	skeleton.add_child(whole)
	whole.skin = skeleton.create_skin_from_rest_transforms()
	whole.skeleton = NodePath("..")
	for s in whole.mesh.get_surface_count():
		if whole.mesh.surface_get_name(s).begins_with("skin"):
			# Each body paints its own old wounds.
			whole.set_surface_override_material(s, whole.mesh.surface_get_material(s).duplicate())
	for n in _pieces:
		n.visible = false
	_load_lods(key)
	_far = MeshInstance3D.new()
	_far.name = "Far"
	_far.visible = false
	skeleton.add_child(_far)
	_far.skeleton = NodePath("..")


## Two lighter versions of the same body, each one mesh, shared by every zombie.
func _load_lods(path: String) -> void:
	for n in 2:
		var at := path.replace(".glb", "_lod%d.glb" % (n + 1))
		if not ResourceLoader.exists(at):
			return
		if not _lod_cache.has(at):
			var scene: Node = load(at).instantiate()
			var src: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
			if absf(src.mesh.get_aabb().size.y - whole.mesh.get_aabb().size.y) > 0.1:
				push_warning("%s is not the whole body, so it is not used" % at)
				scene.free()
				_lod_cache[at] = {}
				return
			var mesh := with_rest_positions(src.mesh)
			var mat := GoreLook.body()
			mat.shader = GoreLook.shader(&"body_intact")
			var old := src.mesh.surface_get_material(0)
			mat.set_shader_parameter("noise_tex", noise())
			if old is BaseMaterial3D:
				mat.set_shader_parameter("has_albedo", true)
				mat.set_shader_parameter("albedo_tex", old.albedo_texture)
			mesh.surface_set_material(0, mat)
			_lod_cache[at] = {"mesh": mesh, "skin": src.skin}
			scene.free()
		if _lod_cache[at].is_empty():
			return
		lods.append(_lod_cache[at])


## Picks the body for how far away it is. Once it is hurt it stays in pieces.
func set_distance(metres: float) -> void:
	if lods.is_empty() or not whole.visible and not _far.visible:
		return
	# A little slack either way, so a body on the line does not flicker.
	var slack := 0.5 if _lod > 0 else 0.0
	var want := 0 if metres < LOD_NEAR - slack else (1 if metres < LOD_FAR else 2)
	if want == _lod:
		return
	_lod = want
	whole.visible = want == 0
	_far.visible = want > 0
	for e in eyes:
		if is_instance_valid(e):
			e.visible = want == 0
	if want > 0:
		_far.mesh = lods[want - 1].mesh
		_far.skin = lods[want - 1].skin


func _merged() -> ArrayMesh:
	var groups: Dictionary[String, Dictionary] = {}
	for n in _pieces:
		for s in n.mesh.get_surface_count():
			var mat := n.material_override if n.material_override else n.get_active_material(s)
			var key := "plain"
			if mat is ShaderMaterial:
				key = "skin%s" % [mat.get_shader_parameter("albedo_tex")]
			elif mat is BaseMaterial3D:
				key = "%s%s" % [mat.albedo_color, mat.albedo_texture]
			if not groups.has(key):
				groups[key] = {"mat": mat, "v": PackedVector3Array(), "n": PackedVector3Array(), "u": PackedVector2Array(),
					"b": PackedInt32Array(), "w": PackedFloat32Array(), "c": PackedFloat32Array(), "i": PackedInt32Array()}
			_append(groups[key], n, n.mesh.surface_get_arrays(s))
	var out := ArrayMesh.new()
	for key in groups:
		var g := groups[key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g.v
		arrays[Mesh.ARRAY_NORMAL] = g.n
		arrays[Mesh.ARRAY_TEX_UV] = g.u
		arrays[Mesh.ARRAY_BONES] = g.b
		arrays[Mesh.ARRAY_WEIGHTS] = g.w
		arrays[Mesh.ARRAY_CUSTOM0] = g.c
		arrays[Mesh.ARRAY_INDEX] = g.i
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		var at := out.get_surface_count() - 1
		if key.begins_with("skin"):
			var mat: ShaderMaterial = g.mat.duplicate()
			mat.shader = GoreLook.shader(&"body_intact")
			out.surface_set_material(at, mat)
			out.surface_set_name(at, "skin%d" % at)
		else:
			out.surface_set_material(at, g.mat)
	return out


func _append(g: Dictionary, n: MeshInstance3D, a: Array) -> void:
	var base: int = g.v.size()
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var fix := Transform3D.IDENTITY
	var single := -1
	if n.skin == null and n.get_parent() is BoneAttachment3D:
		single = skeleton.find_bone(n.get_parent().bone_name)
		fix = skeleton.get_bone_global_rest(single) * n.transform
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	if single >= 0 or a[Mesh.ARRAY_BONES] == null:
		for i in verts.size():
			bones.append_array([maxi(single, 0), 0, 0, 0])
			weights.append_array([1.0, 0.0, 0.0, 0.0])
	else:
		var per: int = a[Mesh.ARRAY_BONES].size() / verts.size()
		var to_bone := PackedInt32Array()
		for i in n.skin.get_bind_count():
			var b := n.skin.get_bind_bone(i)
			to_bone.append(b if b >= 0 else skeleton.find_bone(n.skin.get_bind_name(i)))
		for i in verts.size():
			for k in 4:
				bones.append(to_bone[a[Mesh.ARRAY_BONES][i * per + k]])
				weights.append(a[Mesh.ARRAY_WEIGHTS][i * per + k])
	for i in verts.size():
		var v := fix * verts[i]
		g.v.append(v)
		g.n.append(fix.basis * norms[i])
		g.c.append_array([v.x, v.y, v.z])
	if a[Mesh.ARRAY_TEX_UV] != null:
		g.u.append_array(a[Mesh.ARRAY_TEX_UV])
	else:
		var blank := PackedVector2Array()
		blank.resize(verts.size())
		g.u.append_array(blank)
	g.b.append_array(bones)
	g.w.append_array(weights)
	if a[Mesh.ARRAY_INDEX] != null:
		for i: int in a[Mesh.ARRAY_INDEX]:
			g.i.append(base + i)
	else:
		for i in verts.size():
			g.i.append(base + i)


## Swaps the merged body for its separate pieces.
func open() -> void:
	set_distance(0.0)
	if not whole.visible:
		return
	whole.visible = false
	for n in _pieces:
		if is_instance_valid(n):
			n.visible = true
	_pieces.clear()


func paint_old_wounds(a: PackedVector4Array, b: PackedVector4Array) -> void:
	var n := a.size()
	a.resize(4)
	b.resize(4)
	for s in whole.mesh.get_surface_count():
		var mat := whole.get_surface_override_material(s)
		if mat is ShaderMaterial:
			mat.set_shader_parameter("wound_a", a)
			mat.set_shader_parameter("wound_b", b)
			mat.set_shader_parameter("wound_count", n)


func pose(joints: Dictionary[StringName, Vector3], turns: Dictionary[StringName, Basis], jaw: float) -> void:
	var to_local := skeleton.global_transform.affine_inverse()
	var local_turn := to_local.basis.orthonormalized()
	for b in skeleton.get_bone_count():
		var joint := StringName(skeleton.get_bone_name(b))
		var global_rest := skeleton.get_bone_global_rest(b)
		if joints.has(joint) and turns.has(joint):
			skeleton.set_bone_global_pose(b, Transform3D(
				local_turn * turns[joint] * global_rest.basis, to_local * joints[joint]))
		elif joint == &"Jaw":
			skeleton.set_bone_pose_rotation(b, skeleton.get_bone_rest(b).basis.get_rotation_quaternion()
				* Quaternion(Vector3.RIGHT, jaw))
