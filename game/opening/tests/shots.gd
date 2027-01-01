extends Node
## Stills of the opening. LEVEL=base VIEWS="x,y,z>x,y,z;..." AT=seconds
## godot --fixed-fps 72 res://opening/tests/shots.tscn

func _ready() -> void:
	var main := Main.new()
	main.scripted = true
	main.first_level = StringName(OS.get_environment("LEVEL"))
	add_child(main)
	var p := main.player
	p.hands[0].global_position = p.global_position + Vector3(-0.25, 1.0, -0.3)
	p.hands[1].global_position = p.global_position + Vector3(0.25, 1.0, -0.3)
	var at := float(OS.get_environment("AT"))
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.far = p.camera.far
	cam.near = 0.05
	add_child(cam)
	cam.make_current()
	RenderingServer.viewport_set_msaa_3d(get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_MSAA_4X)
	var n := 0
	# Only the last moments need drawing.
	RenderingServer.render_loop_enabled = false  # needs --fixed-fps
	var i := 0
	# AFTER=F12 counts the seconds from that line instead of from the start.
	var after := OS.get_environment("AFTER")
	while after != "" and i < 72 * 400 and not main.level.talk.said.has(after):
		await get_tree().physics_frame
		i += 1
	i = 0
	while i < at * 72.0:
		await get_tree().physics_frame
		i += 1
	RenderingServer.render_loop_enabled = true
	p._vignette.set_shader_parameter("black", 0.0)
	for v in OS.get_environment("VIEWS").split(";"):
		var e := v.split(">")
		var a := e[0].split_floats(",")
		var b := e[1].split_floats(",")
		cam.look_at_from_position(Vector3(a[0], a[1], a[2]), Vector3(b[0], b[1], b[2]))
		for k in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/shots/%s_%d.png" % [main.first_level, n])
		print("shot ", n, " calls ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		n += 1
	get_tree().quit()
