extends Level
## Every gore look side by side. Open gallery.tscn to walk around it, or run it with
## SHOTS=/some/folder to save a picture of each group and quit.

const GAP := 1.15

var sky: RadSky
var fx: GoreFX
var _cam: Camera3D
var _wounded: Array[ShaderMaterial] = []


func _ready() -> void:
	sky = RadSky.new()
	add_child(sky)
	fx = GoreFX.new()
	add_child(fx)
	_slab(Vector3(14, 0.2, 10), Vector3(0, -0.1, 0), {"tile": 1.0, "base": Color(0.30, 0.29, 0.27), "ash": 0.45, "burn": 0.25})
	_slab(Vector3(14, 3.2, 0.2), Vector3(0, 1.6, -3.1), {"base": Color(0.40, 0.42, 0.36), "stripe": Color(0.18, 0.24, 0.18), "stripe_top": 1.1, "burn": 0.35, "ash": 0.4})
	start = Transform3D(Basis.IDENTITY, Vector3(0, 0, 2.5))
	_heads()
	_meat()
	_floor_stuff()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_marks()
	if OS.has_environment("SHOTS"):
		await _shoot(OS.get_environment("SHOTS"))
		get_tree().quit()


func _slab(size: Vector3, at: Vector3, settings: Dictionary) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var n := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	n.mesh = mesh
	n.material_override = GoreLook.make(&"scorched", settings)
	body.add_child(n)
	body.position = at
	add_child(body)


func _lump(mesh: PrimitiveMesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	n.position = at
	add_child(n)
	return n


func _head_mesh(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 48
	m.rings = 24
	return m


func _heads() -> void:
	var mesh := _head_mesh(0.17, 0.62)
	var sets: Array[Dictionary] = [
		GoreLook.rotten(1), GoreLook.rotten(3), GoreLook.rotten(5),
		GoreLook.burnt(), GoreLook.burnt(true), GoreLook.melted(),
		GoreLook.rotten(2).merged({"blood": 0.6}),
	]
	for i in sets.size():
		var mat := GoreLook.body(false, null, sets[i])
		mat.set_shader_parameter("has_rest", false)
		var n := _lump(mesh, Vector3((i - 3) * 0.5, 1.35, -1.2), mat)
		for side in [-1, 1]:
			var ball := SphereMesh.new()
			ball.radius = 0.024
			ball.height = 0.048
			var eye := MeshInstance3D.new()
			eye.mesh = ball
			eye.material_override = GoreLook.make(&"eye")
			eye.position = Vector3(side * 0.06, 0.12, 0.148)
			n.add_child(eye)


func _meat() -> void:
	var mesh := _head_mesh(0.2, 0.8)
	var a := PackedVector4Array()
	var b := PackedVector4Array()
	# A long slice, a deep stab, an old wound, and a hole right through.
	a.append(Vector4(-0.16, 0.16, 0.14, 0.014)); b.append(Vector4(0.14, 0.02, 0.17, 0.5))
	a.append(Vector4(0.02, -0.09, 0.2, 0.02)); b.append(Vector4(0.02, -0.09, 0.1, 0.9))
	a.append(Vector4(-0.13, -0.06, 0.16, 0.014)); b.append(Vector4(-0.09, -0.15, 0.17, -0.6))
	a.append(Vector4(0.06, 0.25, 0.3, 0.035)); b.append(Vector4(0.06, 0.25, -0.3, 1.0))
	a.resize(24)
	b.resize(24)
	for is_meat in [false, true]:
		var mat := GoreLook.body(is_meat, null, {"has_rest": false, "wound_a": a, "wound_b": b, "wound_count": 4,
			"shrink": 0.009 if is_meat else 0.0, "corrosion": 0.3})
		_wounded.append(mat)
		_lump(mesh, Vector3(-0.9, 1.3, 0.4), mat)
	_lump(mesh, Vector3(-0.3, 1.3, 0.4), GoreLook.body(true, null, {"has_rest": false}))
	var heart := SphereMesh.new()
	heart.radius = 0.07
	heart.height = 0.17
	_lump(heart, Vector3(0.15, 1.3, 0.55), GoreLook.body(true, null, {"has_rest": false, "beat": 0.008, "grain_scale": 2.5}))
	var strip := GoreLook.peel_strip(0.3, 0.07)
	strip.position = Vector3(0.45, 1.2, 0.5)
	strip.material_override.set_shader_parameter("peeled", 0.45)
	strip.material_override.set_shader_parameter("roll_radius", 0.03)
	add_child(strip)
	for i in 3:
		var blade := BoxMesh.new()
		blade.size = Vector3(0.04, 0.3, 0.012)
		blade.subdivide_height = 12
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color(0.55, 0.57, 0.6)
		steel.metallic = 0.6
		steel.roughness = 0.3
		var n := _lump(blade, Vector3(0.75 + i * 0.14, 1.3, 0.5), steel)
		var coat := BloodCoat.on(n)
		coat.add([0.35, 0.9, 0.9][i])
		if i == 2:
			coat.dry = 1.0


func _floor_stuff() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.5, 1.1)
	_lump(plane, Vector3(2.6, 0.012, -1.2), GoreLook.make(&"toxic"))
	var haze := GoreLook.haze(1.3)
	haze.position = Vector3(2.6, 0.4, -1.2)
	add_child(haze)
	for i in 3:
		var s := GoreLook.flash_shadow(i)
		s.position = Vector3(3.2 + i * 1.1, 1.0, -2.985)
		add_child(s)


func _marks() -> void:
	for i in 4:
		fx.spray(Vector3(-2.6 + i * 0.5, 1.9, -2.0), Vector3(0, 0.6, -1), 0.9, [GoreFX.BLOOD, GoreFX.BLOOD, GoreFX.BLACK_BLOOD, GoreFX.TOXIC][i])
	fx.pool(Vector3(-1.9, 0.5, -1.3), 1.1)
	fx.pool(Vector3(0.9, 0.5, -1.0), 0.7, GoreFX.TOXIC)
	for i in 6:
		fx.boot_print(Vector3(-0.8 + (i % 2) * 0.22, 0.0, 0.9 - i * 0.36), Vector3.FORWARD, i % 2 == 0, GoreFX.ASH_DENT if i < 3 else GoreFX.BLOOD)
	fx.hand_print(Vector3(-0.2, 1.5, -3.0), Vector3.BACK, Vector3(0.2, 1, 0))
	fx.hand_print(Vector3(0.15, 1.42, -3.0), Vector3.BACK, Vector3(-0.2, 1, 0), GoreFX.SOOT, true)
	for i in 24:
		var a := Vector3(0.6 + i * 0.03, 1.9 + 0.1 * sin(i * 0.6), -3.0)
		var b := Vector3(0.63 + i * 0.03, 1.9 + 0.1 * sin(i * 0.6 + 0.6), -3.0)
		fx.draw_stroke(a, b, Vector3.BACK, 0.035, GoreFX.CHALK if i > 11 else GoreFX.BLOOD)


func _shoot(folder: String) -> void:
	_cam = Camera3D.new()
	_cam.fov = 55.0
	add_child(_cam)
	_cam.make_current()
	# Skip drawing while the blood runs. Needs --fixed-fps.
	RenderingServer.render_loop_enabled = false
	await get_tree().create_timer(6.0).timeout
	RenderingServer.render_loop_enabled = true
	await _snap(folder, "heads", Vector3(0, 1.45, 0.25), Vector3(0, 1.3, -1.2))
	await _snap(folder, "meat", Vector3(-0.1, 1.45, 1.75), Vector3(0.0, 1.28, 0.4))
	await _snap(folder, "wound", Vector3(-0.8, 1.4, 1.05), Vector3(-0.9, 1.3, 0.4))
	await _snap(folder, "walls", Vector3(-0.9, 1.6, -1.45), Vector3(-0.7, 1.15, -3.0))
	await _snap(folder, "shadows", Vector3(3.9, 1.5, 0.2), Vector3(4.0, 0.9, -3.0))
	await _snap(folder, "sky_day", Vector3(0, 1.6, 4.0), Vector3(-2.0, 3.0, -3.0))
	sky.look = RadSky.Look.NIGHT
	await _snap(folder, "sky_night", Vector3(0, 1.6, 4.0), Vector3(-2.0, 3.0, -3.0))
	sky.look = RadSky.Look.INDOORS
	var torch := SpotLight3D.new()
	torch.spot_range = 12.0
	torch.spot_angle = 27.0
	torch.light_energy = 5.0
	torch.position = Vector3(0.25, -0.25, -0.1)
	_cam.add_child(torch)
	await _snap(folder, "flashlight", Vector3(0.1, 1.5, 1.4), Vector3(0, 1.4, -1.2))
	sky.radiation = 1.0
	var visor := Visor.new()
	visor.fogged = 0.9
	_cam.add_child(visor)
	visor.splash(0.5)
	await _snap(folder, "visor_radiation", Vector3(0.1, 1.5, 1.4), Vector3(0, 1.4, -1.2))


func _snap(folder: String, title: String, eye: Vector3, at: Vector3) -> void:
	_cam.look_at_from_position(eye, at)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join(title + ".png"))
