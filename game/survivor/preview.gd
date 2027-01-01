extends "res://survivor/tests.gd"
## Stills of the survivor held up, tied and kneeling, and of a tied zombie.
## Run: godot --xr-mode off --fixed-fps 72 res://survivor/preview.tscn

var cam: Camera3D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	Game.flags.clear()
	await _fresh()
	RenderingServer.render_loop_enabled = false
	cam = Camera3D.new()
	cam.fov = 55.0
	add_child(cam)
	cam.make_current()
	main.player._vignette.set_shader_parameter("black", 0.0)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.8, 2.0, 2.0)
	lamp.omni_range = 6.0
	lamp.light_energy = 1.2
	add_child(lamp)
	main.player.hands[0].visible = false
	await meet(1)
	await steps(80)
	await snap("1_guard", Vector3(-0.9, 1.55, 1.1), Vector3(0, 1.2, -0.3))
	who._drop_gun(Vector3.UP)
	await draw_gun()
	aim_at(joint(&"UpperChest"))
	who.mood = Survivor.Mood.ROAM
	await steps(70)
	await snap("2_hands_up", Vector3(0.75, 1.6, 2.4), Vector3(0, 1.25, 0))
	gun.visible = false
	hand.item = null
	hand.grip = 0.0
	var bar := MetalBar.new()
	room.add_child(bar)
	bar.global_transform = hand.global_transform
	hand.grip = 1.0
	hand.take(bar)
	for i in 50:
		_at_spot(&"wrists")
		await get_tree().physics_frame
	hand.trigger = 1.0
	for i in 52:
		_at_spot(&"wrists")
		await get_tree().physics_frame
	await snap("3_bending", joint(&"LeftHand") + Vector3(0.45, 0.35, 0.75), joint(&"LeftHand"))
	await press(bar, &"wrists")
	hand.visible = false
	await steps(40)
	await snap("4_wrists", Vector3(0.9, 1.5, 1.4) + who.global_position, Vector3(0, 1.1, 0) + who.global_position)
	await snap("5_wrists_close", joint(&"LeftHand") + Vector3(0.18, 0.22, 0.35), joint(&"LeftHand"))
	var second := MetalBar.new()
	room.add_child(second)
	second.wrap_on(who, &"ankles")
	await steps(120)
	await snap("6_kneeling", Vector3(1.5, 1.3, 1.5) + who.global_position, Vector3(0, 0.6, 0) + who.global_position)
	who.visible = false
	var mad := Survivor.new()
	mad.armed = 0
	mad.temper = Survivor.Temper.VIOLENT
	room.spawn(mad, Vector3(0, 0, -1.5))
	main.player.place(Transform3D(Basis.IDENTITY, Vector3(0, 0, 2.2)))
	for i in 400:
		await get_tree().physics_frame
		if mad._swing > 0.38:
			break
	await snap("8_violent", mad.global_position + Vector3(1.3, 1.4, 0.9), mad.global_position + Vector3(0, 1.1, 0.2))
	mad.go_out(60.0)
	await steps(200)
	await snap("9_out_cold", mad.sim.pos[&"Chest"] + Vector3(1.0, 1.5, 1.3), mad.sim.pos[&"Chest"])
	mad.visible = false
	var dead: Zombie = room.spawn(Zombie.new(), Vector3(-1.3, 0, -1.5))
	dead.target = null
	dead.wake()
	await steps(100)
	var third := MetalBar.new()
	room.add_child(third)
	third.wrap_on(dead, &"torso")
	await steps(80)
	await snap("7_zombie_chest", dead.global_position + Vector3(0.8, 1.6, 1.6), dead.global_position + Vector3(0, 1.1, 0))
	get_tree().quit()


func snap(title: String, eye: Vector3, at: Vector3) -> void:
	cam.look_at_from_position(eye, at)
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % title)
	RenderingServer.render_loop_enabled = false
