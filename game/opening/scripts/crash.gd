class_name CrashLevel
extends OpeningLevel
## Waking beside the wreck, getting up with your own two hands, and finding
## what is left of Deck behind it. Walking north past z = -24 ends the level.

const LYING := -1.18
const EXIT_Z := -24.0

enum Stage { BLACK, STRAPPED, HURT, RISING, UP }

var stage := Stage.BLACK
var deck: TurnedDeck
var hub: Node3D
var hollis: Person
var shard: Item
var strap: Node3D
var tags: Item
var bandaged := false

var _time := 0.0
var _tick_at := 0.0
var _ears: AudioEffectLowPassFilter
var _pan: AudioEffectPanner
var _fire: OmniLight3D
var _flames: Array[MeshInstance3D] = []
var _strap_pull := 0.0
var _saw_hollis := 0.0
var _left := false
var _drip := 0.0
var _deck_noise := 4.0
var _leaving := false
var _pushed := 0.0


func _ready() -> void:
	start = Transform3D(Basis(Vector3.UP, -1.05), Vector3(-5.6, 0, 4.2))
	sky(sky_look({"top": Color(0.055, 0.05, 0.045), "horizon": Color(0.30, 0.21, 0.13), "glow": Color(0.6, 0.27, 0.08),
		"cloud": 0.9, "plume": 0.9, "drift": 0.004}), Color(0.50, 0.44, 0.36), 0.50, Color(0.20, 0.155, 0.11), 0.021)
	sun(Vector3(-0.5, 2.5, 0), Color(0.95, 0.66, 0.42), 0.55)
	_ground()
	_wreck()
	_litter()


func _ground() -> void:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 56
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for j in n + 1:
		for i in n + 1:
			var x := lerpf(-85, 85, i / float(n))
			var z := lerpf(-85, 85, j / float(n))
			# The long scar it dug coming in from the south.
			var scar := exp(-pow((x + sin(z * 0.2) * 0.7 - z * 0.12) / 1.9, 2.0)) * smoothstep(2.0, 7.0, z) * smoothstep(50.0, 30.0, z)
			var rim := smoothstep(25.0, 46.0, Vector2(x, z).length()) * (2.5 + 2.0 * sin(x * 0.3) * cos(z * 0.23))
			if absf(x) < 9.0 and z < 0.0:
				rim *= 0.1
			var c := 1.0 - scar * 0.6 - 0.45 * exp(-Vector2(x, z).length_squared() / 60.0)
			s.set_color(Color(c, c * 0.97, c * 0.93) * (0.88 + 0.24 * r.randf()))
			s.add_vertex(Vector3(x, rim - 0.015, z))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			for k: int in [a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1]:
				s.add_index(k)
	s.generate_normals()
	var g := MeshInstance3D.new()
	g.mesh = s.commit()
	g.material_override = SetKit.surface("ash", Color(0.95, 0.92, 0.88), 0.28, 1.0, 0.0, 0.0, 0.0, 1.3)
	add_child(g)
	_solid(Vector3(180, 1, 180), Vector3(0, -0.5, 0))
	for b: Array in [[Vector3(1, 5, 60), Vector3(-25, 2.5, 0)], [Vector3(1, 5, 60), Vector3(25, 2.5, 0)], [Vector3(60, 5, 1), Vector3(0, 2.5, 25)],
			[Vector3(18, 5, 1), Vector3(-17, 2.5, -27)], [Vector3(18, 5, 1), Vector3(17, 2.5, -27)]]:
		_solid(b[0], b[1])
	var k := SetKit.new()
	var road := SetKit.surface("asphalt", Color(1, 1, 1), 0.3, 0.95, 0.0, 0.0, 0.5, 1.5)
	for i in 7:
		k.box(road, Vector3(6.4, 0.1, 4.6), Vector3(sin(i * 2.0) * 0.25, 0.0, -24.0 - i * 4.7), Vector3(0.0, sin(i * 3.1) * 0.05, 0), false)
	# Burnt trunks around the clearing.
	var bark := SetKit.surface("wood", Color(0.16, 0.13, 0.115), 0.7, 1.0)
	for i in 64:
		var a := i * 2.399
		var far := r.randf_range(15, 48)
		var at := Vector3(sin(a) * far, 0, cos(a) * far)
		if absf(at.x) < 6.0 or at.length() < 15.0:
			continue
		var top := at + Vector3(r.randfn(0, 0.8), r.randf_range(2.0, 8.5), r.randfn(0, 0.8) + 0.8)
		k.tube(bark, at - Vector3(0, 0.3, 0), top, r.randf_range(0.16, 0.34), 0.05, Color.WHITE, 7)
		for b in 3:
			var from := at.lerp(top, r.randf_range(0.45, 0.9))
			k.tube(bark, from, from + Vector3(r.randfn(0, 0.7), r.randf_range(0.2, 1.0), r.randfn(0, 0.7)), 0.05, 0.01, Color.WHITE, 5)
	var rock := SetKit.surface("concrete", Color(0.42, 0.39, 0.35), 0.5, 1.0, 0.0, 0.0, 0.6)
	for i in 26:
		var a := i * 1.7
		var far := r.randf_range(9, 24)
		var at := Vector3(sin(a) * far, 0.1, cos(a) * far)
		if absf(at.x) < 4.0 or Vector2(at.x + 5.6, at.z - 4.2).length() < 3.0:
			continue
		var big := r.randf_range(0.3, 1.1)
		k.box(rock, Vector3(big * 1.4, big, big), at, Vector3(r.randf() * 3, r.randf() * 3, r.randf() * 3), big > 0.5)
	k.build(self)


func _solid(size: Vector3, at: Vector3, turn := Vector3.ZERO) -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	b.position = at
	b.rotation = turn
	add_child(b)


func _wreck() -> void:
	var tilt := Basis.from_euler(Vector3(0.05, 0.28, 0.20))
	var w: Node3D = load("res://opening/models/helicopter_wreck.glb").instantiate()
	w.transform = Transform3D(tilt, Vector3(0, 0.62, 0))
	add_child(w)
	dress_heli(w, 0.35)
	hub = w.get_node("Hub")
	hub.position = Vector3(0.1, 2.42, 0)
	hub.rotation.x = 0.07
	var tail: Node3D = w.get_node("Tail")
	tail.position = Vector3(2.9, 0.55, 8.6)
	tail.rotation = Vector3(-0.25, 0.75, -0.5)
	(w.get_node("Stick") as Node3D).position = Vector3(0.45, 0, -2.3)
	var loose: Node3D = w.get_node("LooseBlade")
	w.remove_child(loose)
	add_child(loose)
	loose.position = Vector3(-8.5, 0.1, -3.0)
	loose.rotation = Vector3(0.28, 2.2, 0.1)
	_solid(Vector3(2.5, 2.6, 6.6), Vector3(0, 1.3, 0.2), Vector3(0.05, 0.28, 0.2))
	_solid(Vector3(1.2, 1.6, 5.0), tail.global_position + Vector3(0, 0.2, 0), tail.rotation)

	hollis = Person.make("hollis_melted")
	hollis.pose = Person.Pose.SLUMP
	hollis.breath = 0.0
	w.add_child(hollis)
	hollis.position = Vector3(0.48, -0.05, -1.75)
	hollis.rotation = Vector3(0, PI + 0.3, 0)

	# Fire in the engine, smoke you can see from the road.
	_fire = lamp(Vector3(0.9, 2.6, 1.6), Color(1.0, 0.45, 0.13), 2.2, 11.0)
	var flame := ShaderMaterial.new()
	flame.shader = load("res://opening/flame.gdshader")
	flame.set_shader_parameter("noise_tex", ZombieModel.noise())
	for f: Array in [[Vector3(0.8, 2.35, 1.4), 1.3], [Vector3(0.1, 2.4, 2.0), 0.9], [Vector3(2.2, 0.1, 4.4), 0.7]]:
		var q := QuadMesh.new()
		q.size = Vector2(1, 1.5) * (f[1] as float)
		q.center_offset = Vector3(0, q.size.y * 0.42, 0)
		_flames.append(Props._add(self, q, flame, f[0]))
	var smoke := ShaderMaterial.new()
	smoke.shader = load("res://opening/smoke.gdshader")
	smoke.set_shader_parameter("noise_tex", ZombieModel.noise())
	var q := QuadMesh.new()
	q.size = Vector2(13, 34)
	q.center_offset = Vector3(0, 16.5, 0)
	_flames.append(Props._add(self, q, smoke, Vector3(0.7, 2.6, 1.7)))


func _litter() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 9
	var names: Array[String] = ["scrap_panel", "metal_beam", "scrap_panel", "helmet", "scrap_panel", "combat_boot", "oxygen_tank", "fire_extinguisher"]
	for i in names.size():
		var a := i * 2.1 + 0.4
		prop(names[i], Vector3(sin(a) * (3.4 + i * 0.7), 0.02, cos(a) * (3.4 + i * 0.7)), r.randf() * TAU, Vector3(0.5, 0.06, 0.35), Color(0.12, 0.12, 0.1))
	# The seat you came out with.
	var k := SetKit.new()
	var cloth := SetKit.surface("camo", Color(0.5, 0.5, 0.45), 1.6, 1.0)
	k.box(cloth, Vector3(0.5, 0.75, 0.09), Vector3(-6.5, 0.18, 4.9), Vector3(1.35, -1.05, 0.1), false)
	k.box(cloth, Vector3(0.5, 0.09, 0.48), Vector3(-6.85, 0.28, 5.15), Vector3(0.3, -1.05, 0.9), false)
	k.build(self)


# --- Waking up ----------------------------------------------------------------

func begin(p: Player) -> void:
	player = p
	player.camera.far = 190.0
	player.rooted = true
	player._black = 1.0
	player.fade(1.0)
	player.origin.position.y = LYING
	hollis.look_point = Vector3.INF
	_deafen()
	_scatter_bag()
	_strap_in()
	_add_deck()
	if Game.flags.get(&"held_deck", false):
		_glove()
	Sfx.loop(&"room_ambience_loop", self, -14.0)
	_story()


func retry(p: Player) -> void:
	# Deck got you. Wake where you first stood up, with him back behind the wreck.
	stage = Stage.UP
	p.rooted = false
	p.origin.position.y = 0.0
	deck.queue_free()
	_add_deck()


func _deafen() -> void:
	_ears = AudioEffectLowPassFilter.new()
	_ears.cutoff_hz = 260.0
	_pan = AudioEffectPanner.new()
	_pan.pan = -0.95
	AudioServer.add_bus_effect(0, _ears)
	AudioServer.add_bus_effect(0, _pan)


func _hear_again() -> void:
	for e: AudioEffect in [_ears, _pan]:
		for i in range(AudioServer.get_bus_effect_count(0) - 1, -1, -1):
			if e != null and AudioServer.get_bus_effect(0, i) == e:
				AudioServer.remove_bus_effect(0, i)
	_ears = null
	_pan = null


func _exit_tree() -> void:
	_hear_again()
	if player and is_instance_valid(player):
		player.origin.position.y = 0.0
	super._exit_tree()


## The bag burst. Everything you packed is somewhere near you.
func _scatter_bag() -> void:
	var bag := player.pack
	for h in player.hands:
		if h.item == bag:
			h.item = null
	var kit := bag.contents.duplicate()
	bag.worn = false
	bag.held_by = null
	bag.collision_layer = 2
	bag.collision_mask = 3
	bag.global_transform = Transform3D(Basis.from_euler(Vector3(-PI / 2 + 0.2, 0.7, 0)), Vector3(-3.9, 0.25, 4.9))
	bag.open = Backpack.LID_OPEN
	for i in kit.size():
		var thing: Item = kit[i]
		bag.remove(thing)
		var a := i * 2.4
		thing.global_position = Vector3(-4.2 + sin(a) * (0.7 + i * 0.12), 0.25, 4.4 + cos(a) * (0.7 + i * 0.12))
		thing.released(Vector3.ZERO, Vector3(randf(), randf(), randf()))
	bag.released(Vector3.ZERO, Vector3.ZERO)


func _strap_in() -> void:
	strap = Node3D.new()
	add_child(strap)
	var web := Props._mat(Color(0.17, 0.16, 0.11), 0.95)
	for i in 9:
		var t := i / 8.0 - 0.5
		Props._add(strap, Props._box(0.10, 0.006, 0.055), web, Vector3(t * 0.8, 0.045 - t * t * 0.55, 0), Vector3(0, 0, -t * 1.2))
	Props._add(strap, Props._box(0.06, 0.02, 0.07), Props._mat(Color(0.4, 0.4, 0.38), 0.4, 0.8), Vector3(0.05, 0.05, 0))

	shard = Item.new()
	shard.title = "Shard from your leg"
	shard.size = Vector3(0.03, 0.17, 0.012)
	shard.mass = 0.3
	var m := PrismMesh.new()
	m.size = Vector3(0.05, 0.17, 0.006)
	m.left_to_right = 0.3
	Props._add(shard, m, SetKit.surface("steel", Color(0.8, 0.8, 0.8), 3.0, 0.4, 0.6), Vector3.ZERO, Vector3(PI, 0, 0))
	Props._add(shard, Props._box(0.02, 0.06, 0.008), Props._mat(Color(0.25, 0.01, 0.01), 0.15), Vector3(0, -0.055, 0))
	shard.box(shard.size)
	shard.blade_base = Vector3(0, 0.02, 0)
	shard.blade_tip = Vector3(0, -0.085, 0)
	add_child(shard)
	shard.freeze = true
	shard.remove_from_group("items")
	shard.visible = false
	# A bandage within reach.
	var b := Props.bandage()
	add_child(b)
	b.global_position = Vector3(-4.95, 0.1, 4.35)


## Where your chest and leg are, guessed from your head.
func _chest() -> Transform3D:
	var f := player._ahead()
	return Transform3D(Basis(f.cross(Vector3.UP), Vector3.UP, -f), player.camera.global_position + Vector3(0, -0.24, 0) + f * 0.20)


func _thigh() -> Vector3:
	var c := _chest()
	return c.origin + c.basis * Vector3(0.13, -0.10, -0.24)


func _glove() -> void:
	var g := Item.new()
	g.title = "Deck’s glove"
	g.size = Vector3(0.09, 0.03, 0.18)
	g.mass = 0.1
	var cloth := Props._mat(Color(0.13, 0.125, 0.085), 0.95)
	Props._add(g, Props._box(0.085, 0.022, 0.09), cloth, Vector3(0, 0, 0.02))
	for i in 4:
		Hand._pill(g, cloth, 0.010, 0.075, Vector3(-0.032 + i * 0.021, 0, -0.055 - 0.008 * sin(i * 1.2)), Vector3(PI / 2, 0, 0))
	Hand._pill(g, cloth, 0.011, 0.06, Vector3(0.05, 0, 0.0), Vector3(PI / 2, -0.7, 0))
	Props._add(g, Props._can(0.036, 0.04), cloth, Vector3(0, 0, 0.08), Vector3(PI / 2, 0, 0))
	Props._add(g, Props._can(0.03, 0.006), Props._mat(Color(0.3, 0.01, 0.012), 0.15), Vector3(0, 0, 0.102), Vector3(PI / 2, 0, 0))
	g.box(g.size)
	g.hold = Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0, 0, -0.02))
	add_child(g)
	var h := player.hands[0]
	if h.item == null:
		h.take(g)
		h._closed = true
	else:
		g.global_position = h.global_position


func _add_deck() -> void:
	deck = TurnedDeck.new()
	deck.target = player
	deck.position = Vector3(4.6, 0, -2.3)
	deck.rotation.y = 2.4
	add_child(deck)
	deck.died.connect(func() -> void: _remember(&"killed"))
	tags = item(["props/dog_tags"], func() -> Item:
		var i := plain_item("Dog tags", Vector3(0.03, 0.05, 0.01), 0.05, Color(0, 0, 0))
		i.get_child(0).queue_free()
		for s: float in [-0.003, 0.003]:
			Props._add(i, Props._box(0.028, 0.048, 0.002), Props._mat(Color(0.7, 0.7, 0.68), 0.3, 0.9), Vector3(s, 0, s), Vector3(0, 0, s * 30.0))
		return i)
	add_child(tags)
	tags.freeze = true


func _remember(what: StringName) -> void:
	# Taking his tags is remembered even if you kill him too.
	if Game.flags.get(&"deck", &"") != &"tags":
		Game.flags[&"deck"] = what
	if what == &"killed":
		Game.flags[&"deck_dead"] = true


func _story() -> void:
	await wait(3.0)
	Sfx.play(&"heartbeat", player.camera.global_position, 4.0, 0.0)
	# Eyes open a crack, twice, and then stay open.
	for blink: Array in [[0.55, 0.9], [0.25, 1.4], [0.0, 0.0]]:
		player.fade(blink[0])
		await wait(1.3)
		if blink[1] > 0.0:
			player.fade(1.0)
			await wait(blink[1])
			Sfx.play(&"heartbeat", player.camera.global_position, 4.0, 0.0)
	stage = Stage.STRAPPED
	_ring_out()
	var cut := func() -> bool: return stage == Stage.HURT
	await until(cut, 2.0)
	talk.start("C01")
	await until(cut, 4.0)
	if stage != Stage.HURT:
		talk.hint("You are strapped in.\nCut the strap across your chest with your knife, or grab it and pull.", 14.0)
	await until(func() -> bool: return stage == Stage.HURT, 45.0)
	if stage != Stage.HURT:
		_free_strap()
	await wait(0.6)
	if shard.held_by == null:
		talk.hint("There is metal in your leg. Grab it and pull it out.", 12.0)
	await until(func() -> bool: return shard.held_by != null, 40.0)
	await _pull_shard()
	stage = Stage.RISING
	talk.hint("Get up. Push the ground down with your hands.", 12.0)
	await until(func() -> bool: return player.origin.position.y >= -0.02, 30.0)
	stage = Stage.UP
	player.origin.position.y = 0.0
	player.rooted = false
	if ResourceLoader.exists("res://wasteland/scripts/survival.gd"):
		load("res://wasteland/scripts/survival.gd").ensure(player)
	Game.flags[&"crashed"] = true
	await wait(1.5)
	talk.hint("Get to Fort Halden. Call the base.", 7.0)
	await wait(7.0)
	talk.start("C02", -6.0)


func _ring_out() -> void:
	var t := create_tween()
	t.tween_property(_pan, "pan", 0.0, 14.0)
	t.parallel().tween_property(_ears, "cutoff_hz", 20000.0, 16.0).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	t.tween_callback(_hear_again)


func _free_strap() -> void:
	if strap.visible:
		strap.visible = false
		Sfx.play(&"backpack_unzip", _chest().origin, 0.0)
		for h in player.hands:
			h.buzz(0.6, 0.1)
	stage = Stage.HURT
	shard.visible = true
	shard.add_to_group("items")


func _pull_shard() -> void:
	var at := _thigh()
	if shard.held_by == null:
		shard.released(Vector3.ZERO, Vector3.ZERO)
	Gore.spray(at, Vector3(0.1, 1, 0.1), 0.9)
	Sfx.play(&"flesh_tear", at, 4.0)
	player.hurt(12.0, at)
	talk.hint("Press a bandage to your leg.", 8.0)
	await until(func() -> bool: return bandaged, 14.0)


# --- Every step ---------------------------------------------------------------

func _step(dt: float) -> void:
	_time += dt
	# The rotor still turns, and ticks against a rock each time round.
	hub.rotation.y += dt * 0.55
	if int(hub.rotation.y / (TAU * 0.5)) != int((hub.rotation.y - dt * 0.55) / (TAU * 0.5)):
		Sfx.play(&"gun_empty", hub.global_position + Vector3(-3, -1, 0), -2.0, 0.02)
	_fire.light_energy = 1.9 + 0.7 * sin(_time * 11.0) * sin(_time * 7.3)
	if player == null:
		return
	match stage:
		Stage.BLACK, Stage.STRAPPED:
			_step_strap()
		Stage.HURT:
			_step_leg(dt)
		Stage.RISING:
			_step_rise(dt)
			_step_leg(dt)
		Stage.UP:
			_step_out(dt)


func _step_strap() -> void:
	var c := _chest()
	strap.global_transform = c
	if stage != Stage.STRAPPED:
		return
	for h in player.hands:
		var at := c.affine_inverse() * h.global_position
		if h.item and h.item.has_blade():
			for t: float in [0.0, 0.33, 0.66, 1.0]:
				var p := c.affine_inverse() * (h.item.global_transform * h.item.blade_base.lerp(h.item.blade_tip, t))
				if absf(p.x) < 0.38 and absf(p.y) < 0.07 and absf(p.z) < 0.07 and h.velocity.length() > 0.15:
					Sfx.play(&"knife_slice", c.origin, -2.0)
					_free_strap()
					return
		elif h.item == null and h.is_fist() and absf(at.x) < 0.42 and at.length() < 0.5 and h.velocity.length() > 0.6:
			_strap_pull += 1.0 / 72.0
			h.buzz(0.6, 0.03)
			if _strap_pull > 0.5:
				_free_strap()
				return


func _step_leg(dt: float) -> void:
	var at := _thigh()
	if shard.held_by == null and shard.is_in_group("items") and shard.freeze:
		shard.global_transform = Transform3D(_chest().basis * Basis.from_euler(Vector3(0.35, 0.3, 0.2)), at + Vector3(0, 0.05, 0))
		return
	if bandaged:
		return
	_drip -= dt
	if _drip <= 0.0:
		_drip = 0.6
		Gore.drip(at)
	for h in player.hands:
		if h.item and h.item.title == "Bandage" and h.item.global_position.distance_to(at) < 0.2:
			bandaged = true
			h.item.queue_free()
			h.item = null
			h.buzz(0.5, 0.3)
			Sfx.play(&"item_stow", at)


## Your hands are on the ground. Push down and your head goes up by as much.
func _step_rise(dt: float) -> void:
	var y := player.origin.position.y
	for h in player.hands:
		if h.global_position.y < 0.14 and h.velocity.y < -0.05:
			_pushed += -h.velocity.y * dt * 1.25
			h.buzz(0.25, 0.03)
	var give := minf(_pushed, dt * 1.1)
	_pushed -= give
	# Nobody gets stuck on the floor: the legs help a little, more once you are kneeling.
	y += give + dt * (0.035 if y < -0.6 else 0.22)
	player.origin.position.y = minf(0.0, y)


func _step_out(dt: float) -> void:
	_step_leg(dt)
	_watch_hollis(dt)
	_step_tags()
	if is_instance_valid(deck) and not deck.is_dead():
		_deck_noise -= dt
		if _deck_noise <= 0.0:
			_deck_noise = randf_range(5.0, 8.0)
			if deck.is_calm():
				Sfx.play(&"zombie_idle", deck.head_position(), 2.0)
		if player_near(deck.global_position, 5.5) and not deck.spoke:
			deck.spoke = true
			_deck_speaks()
	if player.global_position.z < EXIT_Z and not _leaving:
		_leaving = true
		if not Game.flags.get(&"deck", &"") in [&"killed", &"tags"]:
			Game.flags[&"deck"] = &"left"
		finished.emit(&"")


## He knows you. For a moment, he is trying to tell you about the forty dollars.
func _deck_speaks() -> void:
	talk.speakers.erase("Deck")
	talk._voice.global_position = deck.head_position()
	await say("C03", 1.2)
	if is_instance_valid(deck) and not deck.is_dead() and deck.is_calm():
		talk._voice.global_position = deck.head_position()
		talk.start("C04", 2.0)
		deck.patient = false
		deck.wake()


func _step_tags() -> void:
	if not is_instance_valid(tags) or tags.held_by or not tags.freeze:
		if is_instance_valid(tags) and tags.held_by and not Game.flags.get(&"deck", &"") == &"tags":
			Game.flags[&"deck"] = &"tags"
			Sfx.play(&"item_grab", tags.global_position, 2.0)
		return
	if is_instance_valid(deck) and deck.sim.has(&"UpperChest"):
		var chest: Basis = deck._turns.get(&"UpperChest", Basis.IDENTITY)
		tags.global_transform = Transform3D(chest, deck.sim.pos[&"UpperChest"] + chest * Vector3(0.0, 0.0, 0.16))


## Look at the pilot, look away, look again. The seat is empty.
func _watch_hollis(dt: float) -> void:
	if _left or not is_instance_valid(hollis):
		return
	var to := hollis.head_position() - player.camera.global_position
	var seen := -player.camera.global_basis.z.dot(to.normalized())
	if seen > 0.86 and to.length() < 7.0:
		_saw_hollis += dt
	elif seen < 0.25 and _saw_hollis > 0.7:
		_left = true
		hollis.queue_free()
		Sfx.play(&"zombie_footstep", to.normalized() * 3.0 + player.camera.global_position, -4.0)
