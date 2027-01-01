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
