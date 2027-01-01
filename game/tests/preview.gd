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


## A short film of the main moves. Every frame is drawn.
func shot_film() -> void:
	RenderingServer.render_loop_enabled = true
	other.visible = false
	_eye = Vector3(1.3, 1.55, 1.1)
	z.wake()
	z.position = Vector3(0, 0, -0.6)
	await _reset_body()
	hold_knife(Vector3.FORWARD)
	hand.global_position = joint(&"Chest") + Vector3(-0.4, 0.4, 0.5)
	await _watch(&"Chest", 40)
	await _stroke(mid(&"Chest") + Vector3(0, 0.05, 0.06), Vector3(1, -0.7, 0), 1.6)
	await _watch(&"Chest", 25)
	await _stroke(mid(&"UpperChest") + Vector3(0, 0, 0.05), Vector3(1, 0.3, 0), 1.6)
	await _watch(&"Chest", 40)
	# Arm off by hand.
	main.player.knife.visible = false
	hand.item = null
	main.player._sheathe()
	hand.grip = 0.0
	other.visible = true
	hand.global_position = mid(&"LeftLowerArm")
	other.global_position = mid(&"UpperChest") + Vector3(0, 0, 0.13)
	await steps(2)
	hand.grip = 1.0
	other.grip = 1.0
	await _watch(&"LeftUpperArm", 20)
	var out := (hand.global_position - joint(&"UpperChest")).normalized()
	for i in 110:
		hand.global_position += out * 0.006
		_look = _look.lerp(joint(&"UpperChest"), 0.1)
		await get_tree().physics_frame
	hand.global_position += Vector3(0.1, 0.1, 0.1)
	await _watch(&"Chest", 50)
	hand.grip = 0.0
	other.grip = 0.0
	await _watch(&"Chest", 15)
	# Head off with both hands.
	hand.global_position = mid(&"Head") + Vector3(0.08, 0, 0.0)
	other.global_position = mid(&"Head") - Vector3(0.08, 0, 0.0)
	await steps(1)
	hand.grip = 1.0
	other.grip = 1.0
	await _watch(&"Head", 15)
	for i in 120:
		hand.global_position.y += 0.0055
		other.global_position.y += 0.0055
		_look = _look.lerp(joint(&"Neck") + Vector3(0, 0.1, 0), 0.1)
		await get_tree().physics_frame
	await _watch(&"Chest", 130)


func _reset_body() -> void:
	for j in z.sim.pos:
		z.sim.pos[j] = z.global_transform * z.model.rest[j]
		z.sim.prev[j] = z.sim.pos[j]
	await steps(80)


func _watch(j: StringName, n: int) -> void:
	for i in n:
		_look = _look.lerp(joint(j), 0.08)
		await get_tree().physics_frame


func _stroke(at: Vector3, along: Vector3, speed: float) -> void:
	aim(Vector3.FORWARD)
	var fist := at + Vector3(0, 0, 0.165)
	await move(hand, fist - along.normalized() * 0.38, 2.0)
	await move(hand, fist + along.normalized() * 0.38, speed)


## One still from the start of each level, with its draw calls and triangles.
func shot_levels() -> void:
	RenderingServer.render_loop_enabled = false
	cam.queue_free()
	cam = null
	var only := OS.get_environment("LEVEL")
	for id in Game.ORDER:
		if not Game.has_level(id) or (only != "" and only != id):
			continue
		main._leave()
		main._enter(id)
		main.player._black = 0.0
		main.player.camera.make_current()
		await steps(200)
		main.player._black = 0.0
		for turn in 3:
			main.player.origin.rotation.y += TAU / 3.0 if turn > 0 else 0.0
			await steps(4)
			await snap("%s_%d" % [id, turn])
			print("%s %d: %d draws, %dk triangles" % [id, turn,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])


## Close looks at each kind of damage.
func shot_gore() -> void:
	RenderingServer.render_loop_enabled = false
	for h in main.player.hands:
		h.visible = false
	var lamp := OmniLight3D.new()
	lamp.position = z.global_position + Vector3(0.5, 2.0, 1.4)
	lamp.omni_range = 5.0
	room.add_child(lamp)
	await stand()
	var arm := z.sever(&"LeftUpperArm")
	await steps(25)
	_eye = joint(&"LeftUpperArm") + Vector3(0.45, 0.1, 0.45)
	_look = joint(&"LeftUpperArm")
	await steps(2)
	await snap("stump")
	_eye = arm.global_position + Vector3(0.1, 0.5, 0.45)
	_look = arm.global_position
	await steps(2)
	await snap("arm")
	z._add_wound(&"UpperChest", z.model.rest[&"UpperChest"] + Vector3(-0.05, 0.05, 0.12), z.model.rest[&"UpperChest"] + Vector3(0.06, -0.08, 0.12), 0.075, 0.9)
	await steps(3)
	_eye = joint(&"UpperChest") + Vector3(0.1, 0.15, 0.6)
	_look = joint(&"UpperChest")
	await steps(2)
	await snap("chest")
	for title: StringName in [&"Organ_EyeL", &"Bone_Jaw"]:
		z.take_out(z.model.bits.filter(func(b: Dictionary) -> bool: return b.name == title)[0])
	await steps(3)
	_eye = mid(&"Head") + Vector3(0.12, 0.0, 0.42)
	_look = mid(&"Head")
	await steps(2)
	await snap("jaw")
	z.sever(&"Head")
	await steps(4)
	_eye = joint(&"Neck") + Vector3(0.1, 0.35, 0.4)
	_look = joint(&"Neck")
	await steps(2)
	await snap("neck")


## The same body at each level of detail, side by side.
func shot_lod() -> void:
	RenderingServer.render_loop_enabled = false
	z.wake()
	_eye = z.global_position + Vector3(0.0, 1.3, 2.4)
	_look = z.global_position + Vector3(0, 1.0, 0)
	await steps(60)
	z.set_physics_process(false)
	for far: float in [1.0, 8.0, 20.0]:
		z.model.set_distance(far)
		await snap("lod%d" % far)
