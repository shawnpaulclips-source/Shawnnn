extends "res://tests/tests.gd"
## Films a scripted fight. Run with --write-movie out.avi, or SHOTS=1 for stills.

var cam: Camera3D
var _look := Vector3(0, 1.2, 0)
var _eye := Vector3(0, 1.5, 3)


func _ready() -> void:
	RenderingServer.viewport_set_msaa_3d(get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_MSAA_4X)
	await _fresh()
	cam = Camera3D.new()
	cam.fov = 62.0
	add_child(cam)
	cam.make_current()
	main.player._vignette.set_shader_parameter("black", 0.0)
	await call("shot_" + OS.get_environment("SHOT"))
	get_tree().quit()


func _process(_dt: float) -> void:
	if cam:
		cam.look_at_from_position(_eye, _look)


## Stills only draw the frames they save. Needs --fixed-fps, and the filmed
## shots leave the render loop on.
func snap(title: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % title)
	RenderingServer.render_loop_enabled = false


func shot_stills() -> void:
	RenderingServer.render_loop_enabled = false
	for h in main.player.hands:
		h.visible = false
	_eye = Vector3(1.2, 1.6, 3.2)
	await steps(20)
	await snap("room")
	z.wake()
	_eye = z.global_position + Vector3(0.9, 1.5, 2.3)
	_look = z.global_position + Vector3(0, 1.0, 0)
	await steps(100)
	await snap("zombie")
	_eye = joint(&"Head") + Vector3(0.18, 0.12, 0.55)
	_look = mid(&"Head")
	await steps(3)
	await snap("face")
	hold_knife(Vector3.FORWARD)
	hand.visible = true
	await slash(mid(&"Chest") + Vector3(0, 0, 0.05), Vector3(1, -0.5, 0), Vector3.FORWARD, 4.0)
	await slash(mid(&"UpperChest") + Vector3(0, 0, 0.06), Vector3(1, 0.3, 0), Vector3.FORWARD, 4.0)
	await slash(mid(&"Head") + Vector3(0, -0.03, 0.12), Vector3(1, 0.5, 0), Vector3.FORWARD, 2.0)
	for i in 4:
		if not z.wounds.is_gone(&"LeftHand"):
			await slash(mid(&"LeftLowerArm"), Vector3.DOWN, Vector3.FORWARD)
	hand.global_position = joint(&"Chest") + Vector3(-0.45, 0.1, 0.3)
	aim(Vector3(0.3, 0.9, -0.2))
	await steps(30)
	_eye = joint(&"UpperChest") + Vector3(0.35, 0.25, 0.95)
	_look = joint(&"UpperChest")
	await steps(3)
	await snap("cut")
	hand.visible = true
	_eye = hand.global_position + Vector3(0.1, 0.15, 0.45)
	_look = hand.global_position
	await steps(3)
	await snap("hand")
	var pack := main.player.pack
	pack.worn = false
	pack.global_transform = Transform3D(Basis.IDENTITY, Vector3(1.0, 0.25, 1.4))
	pack.open = 2.1
	_eye = pack.global_position + Vector3(0.25, 0.75, 0.6)
	_look = pack.global_position + Vector3(0, 0.1, 0)
	await steps(8)
	await snap("pack")
