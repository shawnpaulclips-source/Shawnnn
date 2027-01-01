class_name Props
## Builds the small things you carry.

static func _mat(color: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func _add(to: Node3D, mesh: Mesh, mat: Material, at: Vector3, turn := Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	n.position = at
	n.rotation = turn
	to.add_child(n)
	return n


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


static func _can(r: float, h: float, top := -1.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r if top < 0.0 else top
	c.height = h
	c.radial_segments = 20
	return c


static func bottle() -> Item:
	var i := Item.new()
	i.title = "Water bottle"
	i.add_to_group("food")
	i.set_meta("food_kind", "water")
	i.size = Vector3(0.07, 0.21, 0.07)
	i.mass = 0.6
	var body := _mat(Color(0.25, 0.32, 0.24), 0.45)
	_add(i, _can(0.035, 0.15), body, Vector3(0, -0.03, 0))
	_add(i, _can(0.035, 0.03, 0.018), body, Vector3(0, 0.06, 0))
	_add(i, _can(0.02, 0.03), _mat(Color(0.06, 0.06, 0.05)), Vector3(0, 0.088, 0))
	_add(i, _can(0.0358, 0.02), _mat(Color(0.5, 0.47, 0.36)), Vector3(0, -0.02, 0))
	i.box(i.size)
	return i


static func ration() -> Item:
	var i := Item.new()
	i.title = "Ration"
	i.add_to_group("food")
	i.set_meta("food_kind", "ration")
	i.size = Vector3(0.13, 0.035, 0.18)
	i.mass = 0.5
	_add(i, _box(0.13, 0.03, 0.18), _mat(Color(0.42, 0.33, 0.2), 0.8), Vector3.ZERO)
	_add(i, _box(0.134, 0.034, 0.018), _mat(Color(0.28, 0.21, 0.12), 0.8), Vector3(0, 0, 0.082))
	_add(i, _box(0.08, 0.032, 0.05), _mat(Color(0.1, 0.09, 0.06)), Vector3(0, 0.001, -0.02))
	i.box(i.size)
	return i


static func bandage() -> Item:
	var i := Item.new()
	i.title = "Bandage"
	i.size = Vector3(0.06, 0.07, 0.06)
	i.mass = 0.1
	_add(i, _can(0.03, 0.07), _mat(Color(0.72, 0.68, 0.56), 0.95), Vector3.ZERO)
	_add(i, _box(0.022, 0.006, 0.002), _mat(Color(0.55, 0.05, 0.04)), Vector3(0, 0, 0.03))
	_add(i, _box(0.006, 0.022, 0.002), _mat(Color(0.55, 0.05, 0.04)), Vector3(0, 0, 0.03))
	i.box(i.size)
	return i


static func magazine() -> Item:
	var i := Item.new()
	i.title = "Magazine"
	i.size = Vector3(0.025, 0.18, 0.065)
	i.mass = 0.45
	_add(i, _box(0.023, 0.17, 0.062), _mat(Color(0.09, 0.09, 0.1), 0.4, 0.6), Vector3(0, -0.005, 0))
	var brass := _can(0.0055, 0.05)
	_add(i, brass, _mat(Color(0.65, 0.45, 0.15), 0.3, 0.9), Vector3(0, 0.084, 0), Vector3(PI / 2, 0, 0))
	i.box(i.size)
	return i
