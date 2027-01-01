extends Node
## Poses creatures and saves pictures to /tmp/shots.
## SHOT=beasts xvfb-run godot --xr-mode off --fixed-fps 72 res://creatures/tests/shots.tscn

var main: Main
var room: CreatureRoom
var cam: Camera3D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	main = Main.new()
	main.scripted = true
	main.first_level = &"creatures"
	add_child(main)
	room = main.level
	cam = Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	cam.make_current()
	main.player._vignette.set_shader_parameter("black", 0.0)
	main.player.pack.visible = false
	main.player.knife.visible = false
	main.player._sheath.visible = false
	for h in main.player.hands:
		h.visible = false
	RenderingServer.render_loop_enabled = false
	for s in OS.get_environment("SHOT").split(","):
		await call("shot_" + s)
	get_tree().quit()


func steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func snap(title: String, eye: Vector3, at: Vector3) -> void:
	cam.look_at_from_position(eye, at)
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % title)
	RenderingServer.render_loop_enabled = false


## One animal in every pose, side by side.
func shot_beasts() -> void:
	var poses := ["stand", "walk", "trot", "run", "sit", "lie", "crouch", "eat", "growl", "beg", "scratch", "stretch", "paw", "dead"]
	var all: Array[Beast] = []
	for i in poses.size():
		var b := PosedBeast.new()
		b.shape = StringName(OS.get_environment("KIND") if OS.has_environment("KIND") else "zombie_dog")
		b.wish = poses[i]
		b.position = Vector3((i % 5) * 1.3 - 2.6, 0, -4.0 + (i / 5) * 1.5)
		b.rotation.y = 1.1
		room.add_child(b)
		all.append(b)
	await steps(100)
	await snap("beasts", Vector3(0.3, 2.4, 3.4), Vector3(0, 0.3, -2.4))


class PosedBeast extends Beast:
	var wish := ""
	func _think(_dt: float) -> void:
		var pace: float = {"walk": 0.9, "trot": 2.2, "run": 5.0}.get(wish, 0.0)
		speed = pace * size
		if want.has(StringName(wish)):
			want[StringName(wish)] = 1.0
		if wish == "sit":
			want[&"wag"] = 1.0
		if wish == "scratch":
			want[&"sit"] = 1.0
			want[&"lean"] = 1.0
		if wish == "dead":
			die()


## The dog in the garden: chained, smelling a hand, petted, dressed up.
func shot_biscuit() -> void:
	var p := main.player
	var d := room.summon("biscuit") as Biscuit
	await steps(90)
	await snap("b1_chained", d.global_position + Vector3(1.3, 0.9, 1.4), d.global_position + Vector3(0, 0.45, 0))
	var h := p.hands[1]
	h.visible = true
	p.camera.position.y = 1.0
	p.global_position = d.global_position + Vector3(0, 0, 1.3)
	h.grip = 1.0
	h.global_position = d.head_position() + Vector3(0, 0, 0.55)
	await steps(230)
	await snap("b2_sniff", d.global_position + Vector3(1.5, 0.9, 0.9), d.global_position + Vector3(0, 0.5, 0.4))
	for i in 2:
		var t := DogTreat.new()
		room.add_child(t)
		t.global_position = d.mouth_position()
		h.item = null
		h.take(t)
		for k in 200:
			h.global_position = h.global_position.lerp(d.mouth_position(), 0.1)
			await steps(1)
	h.grip = 0.0
	await steps(3)
	h.global_position = d._collar.global_position
	h.grip = 1.0
	await steps(3)
	h.grip = 0.0
	print("# free: ", d.free, " trust ", d.trust, " mode ", d.mode)
	d.trust = 80.0
	for i in 120:
		var ear: Vector3 = d._place[&"Head"] * (d.rest[&"LeftEar"] + Vector3(0.02, -0.02, 0.02))
		h.global_position = ear + Vector3(0, 0.035 + 0.01 * sin(i * 0.3), 0)
		await steps(1)
	await snap("b3_pet", d.global_position + d.global_basis * Vector3(1.3, 0.8, 0.9), d.global_position + Vector3(0, 0.45, 0))
	h.global_position = Vector3(0, 1, 6)
	for k: StringName in [&"helmet", &"vest", &"bandana"]:
		var g := DogGear.make(k)
		room.add_child(g)
		d.put_on(g)
	d._set_mode(Biscuit.Mode.STAY)
	await steps(120)
	await snap("b4_gear", d.global_position + d.global_basis * Vector3(0.9, 0.8, 1.1), d.global_position + Vector3(0, 0.5, 0))
	d._pick_up(room.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is ChewBone)[0])
	d._set_mode(Biscuit.Mode.BRING)
	await steps(150)
	await snap("b5_bone", d.global_position + d.global_basis * Vector3(0.5, 0.75, 1.0), d.global_position + Vector3(0, 0.55, 0))


const PEOPLE := ["cook", "nurse_adeline", "radio_man", "sergeant_pike", "collector", "burnt_man", "surgeon", "old_maggie", "listener", "the_twins", "choir"]

## Every monster meeting you, as you would see it.
func shot_people() -> void:
	main.player.global_position = Vector3(0, 0, 0.6)
	for title in PEOPLE:
		if OS.has_environment("WHO") and title not in OS.get_environment("WHO").split(","):
			continue
		var m := room.summon(title)
		m.rotation.y = 0.0
		await steps(150)
		var at := m.global_position + Vector3(0, 0.95, 0)
		await snap("p_" + title, at + Vector3(0.9, 0.45, 2.5), at)


const GESTURES := ["idle", "talk", "offer", "take", "reach", "five", "salute", "cower", "point", "clutch", "beckon", "pray", "fold", "stir", "saw"]

func shot_gestures() -> void:
	for h in main.player.hands:
		h.global_position = Vector3(0, 0.5, 6)
	var who := OS.get_environment("WHO") if OS.has_environment("WHO") else "nurse_adeline"
	var all: Array[Monster] = []
	for i in GESTURES.size():
		var m := Game.make("creatures/" + who) as Monster
		room.spawn(m, Vector3((i % 5) * 1.25 - 2.5, 0, -5.0 + (i / 5) * 1.9))
		m._met = true
		m.point_at = m.global_position + Vector3(0.3, 1.4, 2)
		m.set_process(false)
		all.append(m)
	for k in 120:
		for i in all.size():
			all[i].do(StringName(GESTURES[i]), 5.0)
		await steps(1)
	await snap("gestures", Vector3(0.2, 2.9, 3.2), Vector3(0, 0.9, -2.9))


func shot_fights() -> void:
	var p := main.player
	p.global_position = Vector3(0, 0, 0.5)
	p.hands[1].global_position = Vector3(0.1, 1.25, 0.0)
	var pack := room.summon("dog_pack") as DogPack
	for i in 700:
		await steps(1)
		if pack.dogs.any(func(d: ZombieDog) -> bool: return d.airborne and d.mode == ZombieDog.Mode.LUNGE):
			break
	await steps(12)
	await snap("f_dogs", Vector3(2.0, 1.3, -0.2), Vector3(0, 0.7, -0.5))
	p.global_position = Vector3(0, 0, 1.0)
	for title in ["sergeant_pike", "cook", "listener"]:
		var m := room.summon(title) as Monster
		MicEar.fake = 0.5
		m.turn_on_you()

		for i in 500:
			await steps(1)
			if m._attack > 0.95:
				break
		await snap("f_" + title, m.global_position + Vector3(1.9, 1.5, 1.2), m.global_position + Vector3(0, 1.1, 0.2))
	MicEar.fake = 0.0
	# A zombie with the dog on its arm.
	var d := room.summon("biscuit") as Biscuit
	d.start_free(95.0)
	var z := Zombie.new()
	room.spawn(z, p.global_position + Vector3(0.4, 0, -1.8))
	z.wake()
	for i in 600:
		await steps(1)
		if z.grips.has(d._jaws):
			break
	await steps(60)
	await snap("f_biscuit", d.global_position + Vector3(1.9, 1.3, 1.4), d.global_position.lerp(z.global_position, 0.5) + Vector3(0, 0.6, 0))
	d.queue_free()
	var s := room.summon("surgeon") as Surgeon
	s.regrow()
	await steps(100)
	await snap("f_surgeon", s.global_position + Vector3(0.9, 1.6, 1.6), s.global_position + Vector3(0, 1.2, 0))


## A short film. Saves numbered frames at 24 a second to /tmp/shots/film.
func shot_film() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots/film")
	var p := main.player
	p.global_position = Vector3(0, 0, 0.4)
	var d := room.summon("biscuit") as Biscuit
	d.start_free(80.0)
	d.global_position = Vector3(-4, 0, -4.5)
	var h := p.hands[1]
	h.visible = true
	h.global_position = Vector3(0.3, 1.0, 0.3)
	await film(70, func() -> void: cam.look_at_from_position(Vector3(1.6, 1.1, -3.6), d.global_position + Vector3(0, 0.4, 0)))
	p.camera.position.y = 1.0
	await film(40, func() -> void: cam.look_at_from_position(Vector3(1.6, 1.0, -1.6), d.global_position + Vector3(0, 0.45, 0)))
	await film(80, func() -> void:
		h.global_position = h.global_position.lerp(d._place[&"Head"] * (d.rest[&"LeftEar"] + Vector3(0.03, 0.01 + 0.012 * sin(d._time * 9.0), 0)), 0.2)
		cam.look_at_from_position(d.global_position + d.global_basis * Vector3(1.3, 0.75, 0.7), d.global_position + Vector3(0, 0.45, 0)))
	h.visible = false
	d.queue_free()
	p.camera.position.y = 1.68
	p.global_position = Vector3(0, 0, 1.0)
	for title in ["cook", "radio_man", "old_maggie", "surgeon", "choir"]:
		var m := room.summon(title)
		await steps(30)
		await film(52, func() -> void: cam.look_at_from_position(m.global_position + Vector3(0.9, 1.5, 2.7), m.global_position + Vector3(0, 1.05, 0)))
	var s := room.summon("listener") as Monster
	p.global_position = Vector3(0, 0, 3.5)
	s.hear(p.global_position)
	await film(40, func() -> void: cam.look_at_from_position(Vector3(0.5, 1.5, 3.4), s.head_position()))


var _shot := 0

func film(frames: int, each: Callable) -> void:
	for i in frames:
		for k in 3:
			await get_tree().physics_frame
			each.call()
		RenderingServer.render_loop_enabled = true
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("/tmp/shots/film/%04d.jpg" % _shot, 0.9)
		RenderingServer.render_loop_enabled = false
		_shot += 1
