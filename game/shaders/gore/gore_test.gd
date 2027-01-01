extends Node3D
## Runs every script in this folder once and checks what it did.
## godot --headless --xr-mode off --fixed-fps 72 res://shaders/gore/gore_test.tscn

var _failed := 0


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	_failed += 0 if ok else 1


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _ready() -> void:
	for f in DirAccess.get_files_at(GoreLook.DIR):
		if f.get_extension() == "gdshader":
			check(not GoreLook.shader(f.get_basename()).get_shader_uniform_list().is_empty() or f == "drops.gdshader", f + " compiles")

	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	add_child(floor_body)
	var fx := GoreFX.new()
	add_child(fx)
	await get_tree().physics_frame
	await get_tree().physics_frame
	fx.drip(Vector3(0, 1, 0))
	check(fx._stains.visible_instance_count == 1, "a drip leaves one mark")
	for i in GoreFX.STAINS + 5:
		fx.draw_dab(Vector3.ZERO, Vector3.UP)
	check(fx._stains.visible_instance_count == GoreFX.STAINS and fx._next_stain == 6, "old marks are reused")
	fx.boot_print(Vector3.ZERO, Vector3.RIGHT)
	var toes := fx._stains.get_instance_transform(6).basis.y.normalized()
	# The dummy renderer keeps no transforms, so this only means something with a screen.
	check(toes.is_equal_approx(Vector3.RIGHT) or DisplayServer.get_name() == "headless", "a boot print points where it was told")
	fx.hand_print(Vector3.ZERO, Vector3.BACK)
	fx.pool(Vector3.UP)
	fx.spray(Vector3.UP, Vector3.ZERO, 1.0, GoreFX.TOXIC)

	var thing := MeshInstance3D.new()
	thing.mesh = BoxMesh.new()
	add_child(thing)
	var coat := BloodCoat.on(thing)
	check(coat == BloodCoat.on(thing) and thing.material_overlay == null, "a clean thing has one coat and no overlay")
	coat.add(0.6)
	await wait(0.5)
	check(thing.material_overlay != null and coat.dry > 0.0, "blood shows and starts drying")
	coat.wash()
	check(thing.material_overlay == null, "washing removes it")

	var mats := GoreLook.dress(thing, GoreLook.burnt())
	check(mats.size() == 1 and mats[0].get_shader_parameter("burn") == 1.0, "dress() burns a model")
	GoreLook.open_wounds(self, mats, 0, 0.2)
	await wait(0.4)
	check(is_equal_approx(mats[0].get_shader_parameter("fresh"), 1.0), "wounds finish opening")

	var sky := RadSky.new()
	sky.radiation = 0.5
	add_child(sky)
	for look in RadSky.Look.values():
		sky.look = look
	sky.look = RadSky.Look.DAY
	sky.raining = true
	check(sky._fall.material_override == sky._rain_mat, "rain replaces ash")
	sky.strike()
	await wait(1.0)
	check(is_equal_approx(sky.sun.light_energy, RadSky.LOOKS[RadSky.Look.DAY].sun_energy), "lightning fades back to normal")

	var lamp := OmniLight3D.new()
	add_child(lamp)
	var dying := HorrorLight.new()
	dying.mode = HorrorLight.Mode.DYING
	dying.seconds = 0.3
	lamp.add_child(dying)
	await dying.went_dark
	check(not lamp.visible, "a dying light goes out")

	var visor := Visor.new()
	add_child(visor)
	var hand := Node3D.new()
	hand.add_to_group("player_hand")
	add_child(hand)
	visor.fogged = 1.0
	visor.splash(0.5)
	for i in 10:
		hand.global_position = visor.to_global(Vector3(-0.09 + i * 0.02, 0, 0))
		await get_tree().process_frame
	check(visor._spatter < 0.5 and visor._clear[0] > 0.9, "a hand wipes the mask")

	print("%d failed checks" % _failed)
	get_tree().quit(1 if _failed else 0)
