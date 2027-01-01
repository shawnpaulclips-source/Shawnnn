extends Node
## Looks around a level. SHOT=street,fort... and VIEWS="x,y,z>x,y,z;..." write PNGs
## to /tmp/shots. Run under xvfb with the opengl3 driver.

func _ready() -> void:
	RenderingServer.render_loop_enabled = false # needs --fixed-fps; only the last frames of each view are drawn
	var main := Main.new()
	main.scripted = true
	main.first_level = StringName(OS.get_environment("SHOT"))
	add_child(main)
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.far = 90.0
	add_child(cam)
	cam.make_current()
	for h in main.player.hands:
		h.visible = false
	main.player._vignette.set_shader_parameter("black", 0.0)
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	var k := 0
	for v in OS.get_environment("VIEWS").split(";", false):
		var p := v.split(">")
		var a := p[0].split_floats(",")
		var c := p[1].split_floats(",")
		var eye := Vector3(a[0], a[1], a[2])
		main.player.place(Transform3D(Basis.IDENTITY, eye - Vector3(0, 1.6, 0)))
		main.player.process_mode = Node.PROCESS_MODE_DISABLED
		for i in int(OS.get_environment("WAIT")) if OS.get_environment("WAIT") else 14:
			cam.look_at_from_position(eye, Vector3(c[0], c[1], c[2]))
			main.player._vignette.set_shader_parameter("black", 0.0)
			await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		for i in 5:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/shots/%s_%d.png" % [OS.get_environment("SHOT"), k])
		print("%d  draws %d  tris %d" % [k, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		RenderingServer.render_loop_enabled = false
		k += 1
	get_tree().quit()
