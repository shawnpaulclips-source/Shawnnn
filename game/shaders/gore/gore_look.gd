class_name GoreLook
extends RefCounted
## One place to get every gore material. Each call returns a new ShaderMaterial
## with its textures already filled in, so nothing needs to be wired by hand.

const DIR := "res://shaders/gore/"

static var _shaders: Dictionary[StringName, Shader] = {}


## Names: body, body_intact, stain, drops, coat, eye, peel, scorched, toxic, haze, sky, falling, flash_shadow, visor.
static func shader(title: StringName) -> Shader:
	if not _shaders.has(title):
		var s: Shader = load(DIR + title + ".gdshader")
		if s.code.contains(".gdshaderinc"):
			s.set_default_texture_parameter(&"gore_noise", load(DIR + "textures/gore_noise.png"))
			s.set_default_texture_parameter(&"gore_cracks", load(DIR + "textures/gore_cracks.png"))
		if title == &"flash_shadow":
			s.set_default_texture_parameter(&"people", load(DIR + "textures/people.png"))
		_shaders[title] = s
	return _shaders[title]


static func make(title: StringName, settings := {}) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader(title)
	for key in settings:
		mat.set_shader_parameter(key, settings[key])
	return mat


## Skin, or the raw meat under it. Without a texture it paints its own.
static func body(is_meat := false, tex: Texture2D = null, settings := {}) -> ShaderMaterial:
	var mat := make(&"body", {"is_meat": is_meat, "has_albedo": tex != null, "albedo_tex": tex})
	for key in settings:
		mat.set_shader_parameter(key, settings[key])
	return mat


## Ready-made bodies. Pass the result to body() or dress() as settings.
## corrosion runs 1 (fresh) to 5 (falling apart), as in the design.
static func rotten(level: int) -> Dictionary:
	return {"corrosion": remap(clampi(level, 1, 5), 1, 5, 0.05, 1.0)}


static func burnt(still_hot := false) -> Dictionary:
	return {"burn": 1.0, "ember": 1.0 if still_hot else 0.0, "corrosion": 0.3, "ash": 0.35}


## `face` is a rest position and a radius in metres. Leave it at zero to melt the whole body.
static func melted(face := Vector4.ZERO, amount := 1.0) -> Dictionary:
	return {"melt": amount, "melt_at": face, "corrosion": 0.35}


## Gives a whole model the gore look, keeping its own textures. Meshes named
## Flesh_, Cap_, CapEnd_, Organ_ or Bone_ become wet meat, eyes shine, and the rest is skin.
## Returns the skin and meat materials so wounds and settings can be changed later.
static func dress(root: Node, settings := {}) -> Array[ShaderMaterial]:
	var made: Array[ShaderMaterial] = []
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	for n: MeshInstance3D in meshes:
		if n.mesh == null or n.mesh.get_surface_count() == 0:
			continue
		var title := String(n.name)
		var old := n.get_active_material(0)
		var tex: Texture2D = (old as BaseMaterial3D).albedo_texture if old is BaseMaterial3D else null
		if title.contains("Eye"):
			n.material_override = make(&"eye", {"has_albedo": tex != null, "albedo_tex": tex})
			continue
		var is_meat := false
		for prefix in ["Flesh_", "Cap_", "CapEnd_", "Organ_", "Bone_", "Rib_"]:
			is_meat = is_meat or title.begins_with(prefix)
		var mat := body(is_meat, tex, settings)
		if n.skin != null:
			n.mesh = ZombieModel.with_rest_positions(n.mesh)
		else:
			mat.set_shader_parameter("has_rest", false)
		n.material_override = mat
		made.append(mat)
	return made


## Call after adding wounds: the ones from index `first` on curl open over `seconds`.
static func open_wounds(owner: Node, mats: Array[ShaderMaterial], first: int, seconds := 2.5) -> void:
	for mat in mats:
		mat.set_shader_parameter("fresh_from", first)
		mat.set_shader_parameter("fresh", 0.0)
	var t := owner.create_tween()
	t.tween_method(func(v: float) -> void:
		for mat in mats:
			mat.set_shader_parameter("fresh", v), 0.0, 1.0, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


## A strip of skin that rolls back. Animate its material's `peeled` from 0 to 1.
static func peel_strip(length := 0.12, width := 0.03) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS := 20
	for i in STEPS + 1:
		for side in 2:
			st.set_uv(Vector2(side, float(i) / STEPS))
			st.set_normal(Vector3.BACK)
			st.add_vertex(Vector3((side - 0.5) * width, length * i / STEPS, 0.0))
	for i in STEPS:
		for k in [0, 2, 1, 1, 2, 3]:
			st.add_index(i * 2 + k)
	var n := MeshInstance3D.new()
	n.mesh = st.commit()
	n.material_override = make(&"peel", {"strip_length": length})
	n.extra_cull_margin = length
	return n


## A person burned onto a wall by the flash. Place it a few millimetres off the wall, +Z outward.
static func flash_shadow(pose: int, height := 1.9) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(height, height)
	var n := MeshInstance3D.new()
	n.mesh = quad
	n.material_override = make(&"flash_shadow", {"pose": posmod(pose, 3)})
	return n


## Glowing air around something hot.
static func haze(radius := 1.5, strength := 0.35) -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 1.4
	ball.radial_segments = 24
	ball.rings = 12
	var n := MeshInstance3D.new()
	n.mesh = ball
	n.material_override = make(&"haze", {"strength": strength})
	return n
