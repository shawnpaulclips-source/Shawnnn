class_name WLRadioRoom
extends WLLevel
## The only phone that still reaches anyone. Throw the breaker, hold the door
## while the line connects, and decide what to tell them.

enum Stage { DARK, CONNECTING, RINGING, TALKING, CHOICE, LIFTED, LEFT, STAY, OVER }

const CONNECT_SECONDS := 75.0
const WARHEAD_SECONDS := 60.0
const PALE := Color(1.25, 1.2, 1.1)
const BURNT := Color(0.16, 0.14, 0.13)
const PHONE := Vector3(-2.6, 0.95, -5.35)

var stage := Stage.DARK
var clock := 0.0
var front: WLOpenable
var back: WLOpenable
var breaker: WLHandle
var handset: Item
var _lever := 0.0
var _lights: Array[OmniLight3D] = []
var _dial: StandardMaterial3D
var _wave := 0.0
var _next_wave := 4.0
var _sent := 0
var _line: AudioStreamPlayer3D
var _answers: Array[Node3D] = []
var _heli: Node3D
var _heli_sound: AudioStreamPlayer3D
var _siren := 0.0
var _white: float = 0.0
var _told := ""
var _card: Node3D


func _init() -> void:
	look = RadSky.Look.NIGHT


func build() -> void:
	here = "RADIO ROOM"
	ground_heat = 0.04
	area = Rect2(-17, -26, 34, 44)
	start = Transform3D(Basis.IDENTITY, Vector3(0, 0, 3.2))
	var h := WLHouse.new(self, &"signals", Vector3.ZERO, 0)
	b.slab(Rect2(-20, -30, 40, 50), 0.0, 0.3, &"ash", [Rect2(-6, -7, 12, 12)], Color(0.9, 0.9, 0.88, 1.0), 2.6, &"", 8.0)
	h.block(Rect2(-6, -7, 12, 12), 3.0, &"concrete", WLFort.GREY, &"paint", WLFort.ARMY,
		{"s": [WLHouse.gap(6.0), h.window(2.2, 1.2, 1.4)], "n": [WLHouse.gap(9.5)], "e": [h.window(4.0, 1.4, 1.0, 2.0)], "w": [h.window(4.0, 1.0, 1.3, 2.0)]})
	front = h.door(Vector3(-0.48, 0, 5), 0.0, 0.96, 1.0, &"metal", Color(0.8, 0.85, 0.75, 0.4))
	back = h.door(Vector3(3.02, 0, -7), 0.0, 0.96, -1.0, &"metal", Color(0.8, 0.85, 0.75, 0.4))
	front.strength = 9
	back.strength = 9
	h.use(&"in")
	# A wall of radio. Most of it still wants to talk.
	for k in 5:
		var x := -5.3 + k * 1.05
		b.box(Vector3(x, 1.1, -6.55), Vector3(1.0, 2.2, 0.7), &"paint", Color(0.8, 0.85, 0.75, 0.5), Basis.IDENTITY, k != 2)
		for r in 4:
			b.box(Vector3(x, 1.1 + r * 0.27, -6.19), Vector3(0.9, 0.24, 0.02), &"plain", Color(0.16, 0.17, 0.15, 0.4), Basis.IDENTITY, false)
			for c in 4:
				b.tube([Vector3(x - 0.3 + c * 0.2, 1.08 + r * 0.27, -6.18), Vector3(x - 0.3 + c * 0.2, 1.08 + r * 0.27, -6.14)], [0.032, 0.026], &"plain", Color(0.06, 0.06, 0.06, 0.3), 8)
				if (k * 7 + r * 3 + c) % 4 == 0:
					b.box(Vector3(x - 0.2 + c * 0.2, 1.15 + r * 0.27, -6.175), Vector3(0.014, 0.014, 0.01), &"plain", Color(0.9, 0.35, 0.1, 0.3), Basis.IDENTITY, false, 1.6, 3.0)
	b.box(Vector3(-2.9, 0.8, -5.6), Vector3(4.2, 0.06, 0.95), &"floor", WLFurniture.DARK)
	b.collide(Vector3(-2.9, 0.4, -5.7), Vector3(4.0, 0.8, 0.7))
	WLFurniture.chair(b, Vector3(-4.3, 0, -4.6), PI, true)
	_dial = Props._mat(Color(0.2, 0.16, 0.05), 0.2)
	_dial.emission_enabled = true
	_dial.emission = Color(1.0, 0.6, 0.15)
	_dial.emission_energy_multiplier = 0.0
	Props._add(self, Props._box(0.5, 0.16, 0.02), _dial, Vector3(-3.2, 1.9, -6.17))
	_make_phone()
	_make_breaker(h)
	# Furniture that is heavy enough to matter.
	for p: Vector3 in [Vector3(-4.6, 0.46, 1.0), Vector3(-3.8, 0.46, 2.2), Vector3(4.3, 0.46, 0.6), Vector3(4.6, 0.46, -2.0)]:
		h.loot(WLItems.make(&"chair"), p, p.x)
	WLFurniture.table(b, Vector3(4.6, 0, 3.0), PI / 2, 1.6, 0.8)
	WLFurniture.locker(b, Vector3(-5.6, 0, 3.4), PI / 2, 3)
	for p: Array in [[&"magazine", 2.6], [&"magazine", 2.75], [&"magazine", 2.9], [&"bandage", 3.2], [&"water", 3.45], [&"ration", 3.7]]:
		h.loot(WLItems.make(p[0]), Vector3(4.55, 0.86, p[1]))
	h.weapon("m9_pistol", Vector3(4.7, 0.84, 2.45), 0.4)
	h.body(Vector3(-5.2, 0, -2.0), PI / 2, &"wall", &"rotten", 121)
	h.body(Vector3(5.4, 0, -4.8), -PI / 2, &"wall", &"burnt", 122)
	h.words("THEY ANSWER\nTHEN THEY HANG UP", Vector3(-5.88, 1.9, -0.6), PI / 2, 90, Color(0.4, 0.015, 0.015))
	h.loot(WLItems.note("1. Throw the breaker. You can hear it in the next valley.\n2. The line takes over a minute to find a relay.\n3. Chairs against the doors. Learned that one.\n4. When he picks up, think before you tell him what you saw."), Vector3(-3.6, 0.84, -5.45), 0.15)
	# Out the back is the landing ground.
	h.use(&"yard")
	b.rooms = []
	for s: float in [-1.0, 1.0]:
		WLFurniture.fence(b, Vector3(s * 15, 0, -25), Vector3(s * 15, 0, 15), 2.0, 0.3, Color(0.6, 0.6, 0.6, 0.9))
	WLFurniture.fence(b, Vector3(-15, 0, -25), Vector3(15, 0, -25), 2.0, 0.3, Color(0.6, 0.6, 0.6, 0.9))
	WLFurniture.fence(b, Vector3(15, 0, 15), Vector3(-15, 0, 15), 2.0, 0.3, Color(0.6, 0.6, 0.6, 0.9))
	for k in 24:
		var a := TAU * k / 24.0
		b.box(Vector3(4 + cos(a) * 4.0, 0.006, -17 + sin(a) * 4.0), Vector3(0.9, 0.01, 0.2), &"plaster", Color(1.3, 1.25, 1.1, 0.8), Basis(Vector3.UP, -a + PI / 2), false)
	for s: Array in [[Vector3(-4, 0, 9), 0.5, &"curled"], [Vector3(8, 0, 8), 2.0, &"down"], [Vector3(-9, 0, -14), 1.0, &"kneel"]]:
		WLBodies.add(b, s[0], s[1], s[2], &"burnt", 130 + int(s[0].x))
	WLFurniture.sandbags(b, Vector3(-1.5, 0, 9.5), 0.2, 3.0, 4)
	_lights.append(lamp_light(Vector3(-2.5, 2.6, -3.5), Color(1.0, 0.1, 0.05), 1.6, 8.0))
	var red := HorrorLight.new()
	red.mode = HorrorLight.Mode.EMERGENCY
	_lights[0].add_child(red)
	_lights.append(lamp_light(Vector3(0, 2.6, 0.5), Color(0.9, 1.0, 0.8), 0.0, 9.0))
	creature("creatures/radio_man", Vector3(-4.9, 0, -3.4), 0.6, 20.0)["keep"] = true
	# Twelve of them, a few at a time.
	var from := [Vector3(-8, 0, 13), Vector3(3, 0, 14), Vector3(9, 0, 12), Vector3(-10, 0, -20), Vector3(0, 0, -23), Vector3(11, 0, -20)]
	for k in 12:
		var p: Vector3 = from[(k * 5) % 6] + Vector3(k % 3, 0, 0)
		dead(p, 0.0, &"", [Color.WHITE, PALE, BURNT][k % 3], 90.0, {"when": func() -> bool: return _sent > k and stage in [Stage.CONNECTING, Stage.RINGING, Stage.TALKING, Stage.CHOICE], "keep": true})


func begin(player: Player) -> void:
	super.begin(player)
	survival.objective = "THROW THE BREAKER"


func retry(player: Player) -> void:
	if stage in [Stage.LIFTED, Stage.LEFT, Stage.STAY, Stage.OVER]:
		return
	super.retry(player)
	# The line drops and has to be found again.
	stage = Stage.DARK
	_sent = 0
	_lever = 0.0
	_lights[1].light_energy = 0.0
	_dial.emission_energy_multiplier = 0.0
	_line.stop()
	_clear_answers()
	for s in spots:
		if s.has("when"):
			if s.enemy != null and is_instance_valid(s.enemy):
				_remove(s.enemy)
			s.enemy = null
			s.done = false
	_raise_all()
	front.strength = 9
	back.strength = 9
	front.set_value(0.0)
	back.set_value(0.0)
	survival.objective = "THROW THE BREAKER"


func _make_phone() -> void:
	var red := Props._mat(Color(0.5, 0.02, 0.02), 0.25)
	red.emission_enabled = true
	red.emission = Color(0.14, 0.0, 0.0)
	Props._add(self, Props._box(0.24, 0.1, 0.2), red, PHONE + Vector3(0, -0.06, 0))
	Props._add(self, Props._can(0.06, 0.02), Props._mat(Color(0.75, 0.72, 0.62)), PHONE + Vector3(0, 0.0, 0.06), Vector3(0.35, 0, 0))
	handset = Item.new()
	handset.title = "Red handset"
	handset.size = Vector3(0.22, 0.05, 0.05)
	handset.mass = 0.3
	handset.box(handset.size)
	Props._add(handset, Props._can(0.016, 0.19), red, Vector3.ZERO, Vector3(0, 0, PI / 2))
	for x: float in [-0.09, 0.09]:
		Props._add(handset, Props._can(0.03, 0.045), red, Vector3(x, -0.02, 0))
	add_child(handset)
	_cradle()
	_line = WLSounds.at(&"static_loop", self, -8.0, 9.0, false)
	_line.position = PHONE


func _cradle() -> void:
	handset.freeze = true
	handset.global_transform = Transform3D(Basis.IDENTITY, PHONE + Vector3(0, 0.05, -0.04))


func _make_breaker(h: WLHouse) -> void:
	var at := Vector3(5.86, 1.35, -1.6)
	h.use(&"in")
	b.box(at, Vector3(0.14, 0.7, 0.45), &"metal", Color(0.8, 0.85, 0.8, 0.4), Basis.IDENTITY, false)
	h.words("MAIN", at + Vector3(-0.08, 0.42, 0), -PI / 2, 50, Color(0.85, 0.75, 0.3))
	breaker = WLHandle.new()
	breaker.reach = Vector3(0.1, 0.08, 0.18)
	breaker.moved = _pull_breaker
	breaker.set_meta("pivot", at + Vector3(-0.07, 0, 0))
	add_child(breaker)
	Props._add(breaker, Props._can(0.017, 0.2), Props._mat(Color(0.55, 0.05, 0.03), 0.4), Vector3.ZERO, Vector3(PI / 2, 0, 0))
	for z: float in [-0.08, 0.08]:
		Props._add(breaker, Props._box(0.02, 0.24, 0.02), Props._mat(Color(0.2, 0.2, 0.2), 0.4, 0.7), Vector3(0.09, 0.0, z), Vector3(0, 0, 0.9))
	_place_breaker()
	lamp_light(at + Vector3(-0.5, 0.75, 0), Color(1.0, 0.62, 0.2), 0.9, 3.5)
	h.use(&"in")
	b.box(at + Vector3(-0.02, 0.62, 0), Vector3(0.08, 0.05, 0.12), &"plain", Color(1.0, 0.7, 0.3, 0.3), Basis.IDENTITY, false, 1.6, 3.0)


func _place_breaker() -> void:
	var pivot: Vector3 = breaker.get_meta("pivot")
	var a := lerpf(0.9, -0.9, _lever)
	breaker.position = pivot + Vector3(-cos(a) * 0.2, sin(a) * 0.24, 0)


func _pull_breaker(at: Vector3) -> void:
	if stage != Stage.DARK:
		return
	var pivot: Vector3 = breaker.get_meta("pivot")
	_lever = maxf(_lever, clampf(remap(at.y - pivot.y, 0.19, -0.17, 0.0, 1.0), 0.0, 1.0))
	_place_breaker()
	if _lever > 0.95:
		throw_breaker()


func throw_breaker() -> void:
	if stage != Stage.DARK:
		return
	_lever = 1.0
	_place_breaker()
	stage = Stage.CONNECTING
	clock = 0.0
	_next_wave = 3.0
	Sfx.play(&"metal_clank", breaker.global_position, 6.0)
	Sfx.play(&"generator_start", breaker.global_position, 2.0)
	Game.noise(Vector3.ZERO, 60.0)
	_lights[1].light_energy = 1.7
	_line.play()
	say("", "", "The line is looking for a relay. Get something heavy against those doors.")


# --- What happens -------------------------------------------------------------

func step(dt: float, feet: Vector3) -> void:
	clock += dt
	match stage:
		Stage.CONNECTING:
			_waves(dt)
			var left := ceili(CONNECT_SECONDS - clock)
			survival.objective = "LINE OPEN IN %ds" % maxi(0, left)
			_dial.emission_energy_multiplier = 0.6 + 1.6 * clock / CONNECT_SECONDS + 0.3 * sin(clock * 9.0)
			if clock >= CONNECT_SECONDS:
				stage = Stage.RINGING
				clock = 0.0
				_line.stop()
				survival.objective = "PICK UP THE RED PHONE"
				say("", "", "It's ringing. The red one.", 3.0)
		Stage.RINGING:
			_waves(dt)
			if fmod(clock, 3.0) < dt:
				Sfx.play(&"phone_ring", PHONE, 3.0, 0.0)
			if handset.held_by:
				_talk()
		Stage.CHOICE:
			if handset.held_by == null and clock > 1.0:
				choose(&"stay")
		Stage.LIFTED:
			_lifted(dt, feet)
		Stage.LEFT:
			_warhead(dt)
		Stage.STAY:
			if clock > 3.0 and (absf(feet.x) > 7.0 or feet.z > 6.5 or feet.z < -8.5):
				var with := "Something walks out beside you." if _has_friend() else "Nobody walks out beside you."
				_end("YOU STAYED", "You put the phone down and went back outside.\n%s" % with)
	if handset.held_by == null and not handset.freeze and stage < Stage.LIFTED and handset.global_position.distance_to(PHONE) > 1.6:
		_cradle()


func _has_friend() -> bool:
	for k: StringName in Game.flags:
		if Game.flags[k] in [&"friend", &"befriended", true] and String(k) in ["biscuit", "dog", "nurse_adeline", "cook", "radio_man", "burnt_man", "old_maggie", "twin_cal", "twin_ross"]:
			return true
	return get_tree().get_nodes_in_group("friends").size() > 0


func _waves(dt: float) -> void:
	_next_wave -= dt
	if _next_wave <= 0.0 and _sent < 12:
		_sent += 1
		_next_wave = lerpf(8.0, 4.5, minf(1.0, clock / CONNECT_SECONDS))
	# They all know where you are.
	_wave -= dt
	if _wave <= 0.0:
		_wave = 2.5
		for e: Node in get_tree().get_nodes_in_group("enemies"):
			if e is WLTurned and e.mode == Zombie.Mode.WAITING:
				e.hear(Game.player.global_position)


func _talk() -> void:
	stage = Stage.TALKING
	survival.objective = "TALK TO MARSH"
	Sfx.play(&"handset", PHONE)
	say("C05", "MARSH", "Who is this? That line has been dead for two days.", 4.5)
	await get_tree().create_timer(5.0).timeout
	if stage != Stage.TALKING:
		return
	say("C06", "MARSH", "Lantern Two was reported lost with all hands. Soldier, what did you see down there?", 6.0)
	await get_tree().create_timer(6.5).timeout
	if stage != Stage.TALKING:
		return
	say("M01", "MARSH", "Are you bitten? Are you coughing? Tell me you're clean, soldier.", 5.0)
	stage = Stage.CHOICE
	clock = 0.0
	survival.objective = "TOUCH AN ANSWER"
	_answer("I'M CLEAN.\nCOME GET ME.", &"clean", Vector3(-4.1, 1.3, -5.3))
	_answer("THEY'RE STILL\nWALKING.", &"truth", Vector3(-1.0, 1.3, -5.3))
	_answer("PUT THE PHONE\nDOWN", &"", PHONE + Vector3(0, 0.62, -0.25))


func _answer(words: String, pick: StringName, at: Vector3) -> void:
	var n := Node3D.new()
	n.position = at
	add_child(n)
	Props._add(n, Props._box(0.5, 0.24, 0.015), Props._mat(Color(0.05, 0.05, 0.045), 0.6), Vector3.ZERO)
	var l := Label3D.new()
	l.text = words
	l.font_size = 64
	l.pixel_size = 0.0009
	l.outline_size = 0
	l.modulate = Color(0.95, 0.85, 0.55) if pick != &"" else Color(0.6, 0.58, 0.5)
	l.position.z = 0.01
	n.add_child(l)
	if pick != &"":
		var p := WLFixtures.Press.new()
		p.reach = 0.17
		n.add_child(p)
		p.pressed.connect(choose.bind(pick))
	_answers.append(n)


func _clear_answers() -> void:
	for a in _answers:
		a.queue_free()
	_answers.clear()


func choose(pick: StringName) -> void:
	if stage != Stage.CHOICE:
		return
	_clear_answers()
	clock = 0.0
	Game.flags[&"ending"] = pick
	match pick:
		&"clean":
			stage = Stage.LIFTED
			say("M02", "MARSH", "Good. Lantern Three is on its way to you. Get outside and stay in the open.", 5.0)
			survival.objective = "LANDING CIRCLE, OUT BACK"
			_make_heli()
		&"truth":
			stage = Stage.LEFT
			say("M03", "MARSH", "...I hoped nobody would live to say that out loud. I'm sorry, soldier.", 6.0)
			survival.objective = "..."
			get_tree().create_timer(6.5).timeout.connect(func() -> void:
				Sfx.play(&"line_hum", PHONE, 0.0, 0.0)
				clock = 0.0
				_told = "sent"
				say("M05", "RADIO", "This is an emergency broadcast. Impact in ninety seconds. Stay inside.", 6.0))
		_:
			stage = Stage.STAY
			Sfx.play(&"handset", PHONE)
			survival.objective = "GO BACK OUT"
			say("", "", "You put it down gently. It does not ring again.", 4.0)


# --- Endings ------------------------------------------------------------------

func _make_heli() -> void:
	_heli = Node3D.new()
	_heli.position = Vector3(30, 34, -60)
	add_child(_heli)
	var m := WLBuild.new()
	var olive := Color(0.75, 0.85, 0.65, 0.5)
	m.ball(Vector3(0, 1.5, 1.6), Vector3(1.0, 1.0, 1.7), &"paint", olive, Basis.IDENTITY, 8, 14)
	m.box(Vector3(0, 0.55, -0.6), Vector3(2.0, 0.12, 3.4), &"paint", olive, Basis.IDENTITY, false)
	m.box(Vector3(0, 2.45, -0.6), Vector3(2.0, 0.14, 3.4), &"paint", olive, Basis.IDENTITY, false)
	m.box(Vector3(0, 1.5, -2.3), Vector3(2.0, 1.9, 0.12), &"paint", olive, Basis.IDENTITY, false)
	m.tube([Vector3(0, 1.9, -2.2), Vector3(0, 2.1, -5.0), Vector3(0, 2.4, -7.6)], [0.75, 0.38, 0.2], &"paint", olive, 10)
	m.box(Vector3(0, 3.0, -7.5), Vector3(0.1, 1.6, 0.8), &"paint", olive, Basis(Vector3.RIGHT, 0.4), false)
	m.can(Vector3(0, 2.5, -0.2), 0.16, 0.5, &"metal", Color.WHITE, false)
	for s: float in [-1.0, 1.0]:
		m.tube([Vector3(s * 1.0, 0.1, 1.6), Vector3(s * 1.0, 0.05, -2.2)], [0.05, 0.05], &"metal", Color(0.7, 0.7, 0.7, 0.4), 6)
		for z: float in [0.9, -1.4]:
			m.tube([Vector3(s * 1.0, 0.06, z), Vector3(s * 0.7, 0.6, z)], [0.04, 0.04], &"metal", Color(0.7, 0.7, 0.7, 0.4), 5)
	m.box(Vector3(0, 0.95, -1.9), Vector3(1.8, 0.1, 0.5), &"cloth", olive, Basis.IDENTITY, false)
	WLBodies.add(m, Vector3(0.35, 0.45, 1.1), 0.0, &"chair", &"rotten", 140)
	m.finish(_heli)
	var rotor := MeshInstance3D.new()
	rotor.name = "Rotor"
	var blades := WLBuild.new()
	for k in 2:
		blades.box(Vector3(0, 3.05, -0.2), Vector3(11.0, 0.03, 0.32), &"char", Color.WHITE, Basis(Vector3.UP, k * PI / 2), false)
	var spin := Node3D.new()
	spin.name = "Spin"
	spin.position = Vector3(0, 0, -0.2)
	blades.xf = Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.2))
	blades.finish(spin)
	_heli.add_child(spin)
	rotor.queue_free()
	_heli_sound = WLSounds.at(&"heli_loop", _heli, 8.0, 90.0)
	_heli_sound.unit_size = 14.0
	var lamp := SpotLight3D.new()
	lamp.position = Vector3(0, 0.4, 2.6)
	lamp.rotation = Vector3(-1.2, 0, 0)
	lamp.spot_range = 30.0
	lamp.spot_angle = 24.0
	lamp.light_energy = 6.0
	_heli.add_child(lamp)


func _lifted(dt: float, feet: Vector3) -> void:
	_heli.get_node("Spin").rotation.y += dt * 26.0
	var t := clampf((clock - 8.0) / 24.0, 0.0, 1.0)
	var ease_in := 1.0 - pow(1.0 - t, 3.0)
	var was := _heli.position
	if _told != "aboard":
		_heli.position = Vector3(30, 34, -60).lerp(Vector3(4, 0.0, -17), ease_in)
		_heli.rotation = Vector3((1.0 - t) * 0.16, lerpf(-0.45, PI * 0.5, ease_in), 0)
		if t >= 1.0 and _told == "":
			_told = "landed"
			say("M04", "PILOT", "Lantern Three, on the ground. Get in, get in. [coughs] Don't mind the cough.", 6.0)
			survival.objective = "GET IN"
		if _told == "landed" and feet.distance_to(_heli.position) < 2.6:
			_told = "aboard"
			clock = 100.0
			survival.paused = true
			Game.player.rooted = true
			Sfx.play(&"cough", _heli.position + Vector3(0, 1.5, 1), 3.0)
	else:
		var up := clock - 100.0
		_heli.position.y = pow(maxf(0.0, up - 1.5), 1.6) * 0.5
		var seat := _heli.to_global(Vector3(0, 0.62, -0.9))
		Game.player.global_position += Vector3(0, 0, 0) + (seat - Game.player.global_position) * minf(1.0, dt * 6.0)
		if fmod(up, 4.0) < dt:
			Sfx.play(&"cough", _heli.to_global(Vector3(0.35, 1.5, 1.1)), 2.0)
		if up > 11.0:
			_end("LIFTED OUT", "Nine miles on, the pilot stops coughing.\nThe helicopter starts to drop.")
	if was == _heli.position and _told == "aboard":
		return


func _warhead(dt: float) -> void:
	if _told == "":
		return
	_siren -= dt
	if _siren <= 0.0 and clock > 4.0:
		_siren = 6.0
		Sfx.play(&"siren", Game.player.camera.global_position + Vector3(6, 8, 4), 2.0, 0.0)
	survival.objective = "IMPACT %02ds" % maxi(0, ceili(WARHEAD_SECONDS - clock))
	if clock > WARHEAD_SECONDS:
		if _white == 0.0:
			Sfx.play(&"blast", Game.player.camera.global_position, 10.0, 0.0)
			for h in Game.player.hands:
				h.buzz(1.0, 1.5)
		_white += dt
		survival.flash(1.0)
		survival._flash = 1.0
		if _white > 4.0:
			_end("LEFT BEHIND", "At 0340 a second warhead went off over Halden Valley.\nNobody launched that one either.")


## The last card: how it ended, and what you did on the way.
func _end(title: String, words: String) -> void:
	if stage == Stage.OVER:
		return
	stage = Stage.OVER
	survival.paused = true
	survival.hot = 0.0
	Game.player.rooted = true
	_caption.visible = false
	for e: Node in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	_card = Node3D.new()
	add_child(_card)
	# A dark room of its own, so nothing behind the words shows.
	var shell := Props._mat(Color(0.008, 0.007, 0.006), 1.0)
	shell.cull_mode = BaseMaterial3D.CULL_DISABLED
	shell.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shell.disable_fog = true
	var ball := SphereMesh.new()
	ball.radius = 4.0
	ball.height = 8.0
	Props._add(_card, ball, shell, Vector3.ZERO)
	var eye := Game.player.camera.global_position
	_card.global_position = eye
	var ahead := -Game.player.camera.global_basis.z * Vector3(1, 0, 1)
	_card.basis = Basis.looking_at(ahead.normalized() if ahead.length() > 0.1 else Vector3.FORWARD)
	var deaths: int = Game.flags.get(&"deaths", 0)
	var lines := [[title, 150, Color(0.75, 0.08, 0.05), 0.42], [words, 56, Color(0.85, 0.8, 0.7), 0.05],
		["You died %d time%s.   Deck: %s." % [deaths, "" if deaths == 1 else "s", _deck()], 40, Color(0.5, 0.47, 0.4), -0.3],
		["Close both fists to wake up again", 40, Color(0.8, 0.62, 0.25), -0.5]]
	for l: Array in lines:
		var t := Label3D.new()
		t.text = l[0]
		t.font_size = l[1]
		t.pixel_size = 0.0022
		t.outline_size = 0
		t.modulate = l[2]
		t.position = Vector3(0, l[3], -2.4)
		t.no_depth_test = true
		t.render_priority = 60
		_card.add_child(t)
	clock = 0.0
	survival._flash = 0.0


static func _deck() -> String:
	match Game.flags.get(&"deck", &""):
		&"killed":
			return "you let him rest"
		&"tags":
			return "you carry his tags"
		&"left":
			return "still by the helicopter"
	return "lost"


func _process(dt: float) -> void:
	super._process(dt)
	if stage != Stage.OVER or _card == null:
		return
	_card.global_position = Game.player.camera.global_position
	if clock > 2.0 and Game.player.hands.all(func(h: Hand) -> bool: return h.is_fist()):
		_card = null
		var survivor := survival
		survivor.paused = false
		survivor.patch_up()
		survivor.radiation = 0.0
		survivor.hunger = 72.0
		survivor.thirst = 64.0
		Game.player.rooted = false
		var deaths: int = Game.flags.get(&"deaths", 0)
		var run: int = int(Game.flags.get(&"run", 0)) + 1
		Game.flags.clear()
		Game.flags[&"run"] = run
		Game.flags[&"deaths"] = deaths
		finished.emit(&"base" if Game.has_level(&"base") else &"street")
