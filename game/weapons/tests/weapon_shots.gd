extends "res://weapons/tests/weapon_tests.gd"
## Takes stills of the range and of weapons in the hand, into OUT.

var cam: Camera3D
var _eye := Vector3.ZERO
var _look := Vector3.ZERO


func _ready() -> void:
	await _fresh()
	main._leave()
	main._enter(&"weapon_range")
	room = main.level
	z = room.zombie
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.02
	add_child(cam)
	cam.make_current()
	_eye = Vector3(1.2, 1.7, -0.6)
	_look = Vector3(-2.4, 1.1, 2.2)
	await steps(70)
	main.player._vignette.set_shader_parameter("black", 0.0)
	await snap("range_rack")
	_eye = Vector3(-1.1, 1.75, 1.75)
	_look = Vector3(-1.1, 0.8, 3.3)
	await snap("range_bench")
	_eye = Vector3(0.9, 1.75, -0.6)
	_look = table_look()
	await snap("range_ammo")
	for h in main.player.hands:
		h.visible = true
	hand.grip = 0.0
	other.grip = 0.0
	await steps(3)
	hand.global_position = Vector3(0.0, 1.35, 0.9)
	hand.global_basis = Basis(Vector3.RIGHT, PI / 2 - 0.25)
	_eye = hand.global_position + Vector3(0.75, 0.22, 0.25)
	for id: String in OS.get_environment("IDS").split(","):
		var w := arm(id)
		if w is Gun:
			for i in 12:
				aim_gun(w, hand.global_position + Vector3(0, 0.05, -6))
			_look = w.global_position
		else:
			hand.global_basis = Basis(Vector3.RIGHT, 0.5)
		await steps(8)
		if w is Weapon and w.marks.has(&"Grip2"):
			other.global_transform = Transform3D(hand.global_basis, w.at(&"Grip2"))
			if w is Gun:
				other.global_basis = w.global_basis * Basis(Vector3.BACK, PI * 0.5)
			other.grip = 1.0
			await steps(3)
		else:
			other.global_position = Vector3(0, 0.3, 3)
		_look = w.global_position
		_eye = _look + Vector3(0.55, 0.2, 0.28) * clampf(w.size.length() * 1.5, 0.6, 2.2)
		await steps(25)
		await snap("held_" + id)
		if w is Weapon and w.support:
			print(id, " second hand off by ", snappedf(other.global_position.distance_to(w.global_transform * w.support_mark), 0.001))
		other.grip = 0.0
		await steps(3)
		hand.item = null
		w.free()
	get_tree().quit()


func table_look() -> Vector3:
	return room.table_top


func _process(_dt: float) -> void:
	if cam and not _eye.is_equal_approx(_look):
		cam.look_at_from_position(_eye, _look)


func snap(name_of: String) -> void:
	await steps(2)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT") + "/%s.png" % name_of)
