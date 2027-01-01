extends Node
## Plays the opening with scripted hands and checks each beat happens.
## ONLY=base|flight|crash godot --headless --xr-mode off --fixed-fps 72 res://opening/tests/play.tscn

var main: Main
var p: Player
var bad := 0
var next_level: StringName = &""


func _ready() -> void:
	var only := OS.get_environment("ONLY")
	for part: String in ["base", "flight", "crash"]:
		if only == "" or only == part:
			await call("play_" + part)
	print("opening: %d failed checks" % bad)
	get_tree().quit(1 if bad else 0)


func check(ok: bool, what: String) -> void:
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		bad += 1


func open(level: StringName) -> void:
	if main:
		main.queue_free()
		await get_tree().process_frame
	Game.flags.clear()
	main = Main.new()
	main.scripted = true
	main.first_level = level
	add_child(main)
	p = main.player
	next_level = &""
	Game.level_changed.connect(func(id: StringName) -> void: next_level = id, CONNECT_ONE_SHOT)
	hands_down()
	await steps(3)


func steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func hands_down() -> void:
	p.hands[0].global_position = p.global_position + Vector3(-0.3, 0.9, -0.2)
	p.hands[1].global_position = p.global_position + Vector3(0.3, 0.9, -0.2)


## Walks there like a player would, bumping into walls. False if it got stuck.
func walk(to: Vector3, near := 0.35, patience := 40.0) -> bool:
	while patience > 0.0:
		patience -= 1.0 / 72.0
		var d := (to - p.global_position) * Vector3(1, 0, 1)
		if d.length() < near:
			return true
		var was := p.global_position
		p.velocity = d.normalized() * 1.9
		p.move_and_slide()
		for h in p.hands:
			h.global_position += p.global_position - was
		await get_tree().physics_frame
	print("    stuck at ", p.global_position, " going to ", to)
	return false


func move(h: Hand, to: Vector3, speed := 1.5) -> void:
	var from := h.global_position
	var n := maxi(1, ceili(from.distance_to(to) / speed * 72.0))
	for i in n:
		h.global_position = from.lerp(to, (i + 1.0) / n)
		await get_tree().physics_frame


func until(ready: Callable, patience: float) -> bool:
	while not ready.call():
		patience -= 1.0 / 72.0
		if patience <= 0.0:
			return false
		await get_tree().physics_frame
	return true


func heard(talk: Talk, id: String, patience := 40.0) -> void:
	check(await until(func() -> bool: return talk.said.has(id), patience), "heard " + id)


func play_base() -> void:
	await open(&"base")
	print("base")
	var l: BaseLevel = main.level
	check(not p.pack.worn and p.pack.contents.is_empty(), "the gear starts on the counter")
	await heard(l.talk, "B02")
	await steps(40)
	var palm := l.deck.joint(&"RightMiddleProximal")
	check(palm.distance_to(p.camera.global_position) < 0.75, "his raised hand is in reach, %.2f m away" % palm.distance_to(p.camera.global_position))
	p.hands[1].global_position = palm + Vector3(0.1, 0, 0.5)
	await move(p.hands[1], palm, 4.0)
	await steps(3)
	check(l.high_five == "hard", "a fast slap is a hard high five")
	await heard(l.talk, "B03")
	hands_down()
	check(await walk(Vector3(0, 0, 3)) and await walk(Vector3(0, 0, -4)), "walked out of the barracks")
	await heard(l.talk, "B06")
	check(await walk(Vector3(-3.4, 0, -12.9)), "walked to the mess hall")
	await heard(l.talk, "B07")
	check(await walk(Vector3(-7.5, 0, -13.0)) and await walk(Vector3(-9.8, 0, -13.1)) and await walk(Vector3(-11.3, 0, -14.2)), "sat down across from Deck")
	check(await until(func() -> bool: return l._wrestling, 30.0), "Deck offers his arm")
	await steps(60)
	p.hands[1].global_position = l.deck.joint(&"RightHand")
	p.hands[1].grip = 1.0
	var anchor := p.hands[1].global_position
	for i in 220:
		p.hands[1].global_position = l.deck.joint(&"RightHand") + Vector3(-0.16, 0, 0)
		await get_tree().physics_frame
	check(l._wrestled == "won", "pulling hard wins the arm wrestle (%s)" % l._wrestled)
	p.hands[1].grip = 0.0
	hands_down()
	var food: Breakfast = l.find_children("*", "Breakfast", true, false)[0]
	p.hands[0].global_position = food.global_position
	p.hands[0].take(food)
	p.hands[0].grip = 1.0
	p.hands[0].global_position = p.mouth_position()
	food.follow()
	await steps(90)
	check(Game.flags.get(&"breakfast", 0) >= 1, "ate breakfast")
	p.hands[0].grip = 0.0
	hands_down()
	check(await walk(Vector3(-9.8, 0, -13.0)) and await walk(Vector3(-4.5, 0, -13.0)) and await walk(Vector3(-3, 0, -28)), "walked to the armory")
	check(await walk(Vector3(-5.5, 0, -28.9)) and await walk(Vector3(-10.3, 0, -28.6)), "walked up to the counter")
	for id: String in ["B08", "B09", "B10", "B11", "B12", "B13"]:
		await heard(l.talk, id, 30.0)
	var onto := 0
	for i: Node3D in get_tree().get_nodes_in_group("items"):
		if i.global_position.y > 0.9 and absf(i.global_position.z + 29.0) < 3.3 and i.global_position.x < -10.5:
			onto += 1
	if onto < 14:
		for i: Node3D in get_tree().get_nodes_in_group("items"):
			if i.global_position.z < -24.0 and i.global_position.z > -35.0:
				print("    ", (i as Item).title, " ", i.global_position)
	check(onto >= 14, "gear is still on the counter, %d things" % onto)
	p.hands[1].global_position = p.pack.global_position
	p.wear(p.pack)
	p._sheathe()
	hands_down()
	check(await walk(Vector3(-7, 0, -28.9)) and await walk(Vector3(-3, 0, -29)) and await walk(Vector3(4.5, 0, -28.9)) and await walk(Vector3(7.6, 0, -28.9)), "walked to the briefing")
	for id: String in ["R01", "R03", "R05", "R06", "R07"]:
		await heard(l.talk, id, 45.0)
	check(await walk(Vector3(4.5, 0, -28.9)) and await walk(Vector3(0, 0, -36)) and await walk(Vector3(0, 0, -50)), "walked through the open gate")
	check(await walk(Vector3(0, 0, -62)), "walked across the pad")
	check(await walk(HELI_DOOR, 0.5, 15.0), "reached the door")
	check(await until(func() -> bool: return next_level == &"flight", 40.0), "boarding leads to the flight")
	print("    flags ", Game.flags)
	check(p.pack.worn and p.knife.has_meta("sheathed"), "the pack and knife came along")


const HELI_DOOR := Vector3(0, 0, -64.1)


func play_flight() -> void:
	await open(&"flight")
	print("flight")
	var l: FlightLevel = main.level
	for id: String in ["F01", "F02", "F03", "F04", "F05", "F06", "F07"]:
		await heard(l.talk, id, 45.0)
	var far := absf(l.along - 1020.0)
	check(far < 160.0, "the man on the road is close when Deck sees him, %.0f m" % far)
	for id: String in ["F08", "F09", "F10", "F11", "F12", "F13", "F14"]:
		await heard(l.talk, id, 45.0)
	check(l.hollis.kind == "hollis_melted", "the pilot's face is gone")
	p.hands[1].grip = 1.0
	for i in 500:
		if l.stage_over():
			break
		p.hands[1].global_position = l.deck.joint(&"RightHand")
		await get_tree().physics_frame
	check(l.holding_deck, "held Deck's hand")
	p.hands[1].grip = 0.0
	check(await until(func() -> bool: return next_level == &"crash", 20.0), "the ground leads to the crash")
	check(Game.flags.get(&"held_deck", false), "the game remembers his hand")


func play_crash() -> void:
	await open(&"crash")
	print("crash")
	var l: CrashLevel = main.level
	check(p.camera.global_position.y < 0.8, "woke up lying down, eyes %.2f m up" % p.camera.global_position.y)
	check(not p.pack.worn and p.pack.contents.is_empty(), "the bag burst")
	check(await until(func() -> bool: return l.stage == CrashLevel.Stage.STRAPPED, 15.0), "eyes opened")
	await steps(200)
	var c := l._chest()
	p.hands[1].global_position = c.origin + Vector3(0, 0.25, 0)
	p.hands[1].take(p.knife)
	p.knife.remove_meta("sheathed")
	p.hands[1].grip = 1.0
	await move(p.hands[1], c.origin + Vector3(0, -0.2, 0), 1.0)
	check(await until(func() -> bool: return l.stage == CrashLevel.Stage.HURT, 2.0), "the knife cut the strap")
	await steps(20)
	check(not l.strap.visible, "the strap is gone")
	p.hands[0].grip = 0.0
	p.hands[0].global_position = l.shard.global_position
	await steps(3)
	p.hands[0].grip = 1.0
	await steps(3)
	check(l.shard.held_by == p.hands[0], "gripped the metal in the leg")
	await until(func() -> bool: return p.health < 95.0, 10.0)
	check(p.health < 95.0, "pulling it out hurt, health %.0f" % p.health)
	p.hands[0].grip = 0.0
	await steps(5)
	var wrap: Item = null
	for i: Node in get_tree().get_nodes_in_group("items"):
		# The one you can reach from the seat.
		if i is Item and i.title == "Bandage" and i.global_position.distance_to(l._thigh()) < 0.7:
			wrap = i
	p.hands[0].global_position = wrap.global_position
	p.hands[0].take(wrap)
	p.hands[0].grip = 1.0
	p.hands[0].global_position = l._thigh()
	await until(func() -> bool: return l.bandaged, 1.0)
	check(l.bandaged, "bandaged it")
	p.hands[0].grip = 0.0
	await until(func() -> bool: return l.stage == CrashLevel.Stage.RISING, 20.0)
	var low := p.camera.global_position.y
	for n in 3:
		for h in p.hands:
			h.global_position = p.global_position + Vector3(0.2, 0.12, -0.3)
		await move(p.hands[0], p.hands[0].global_position + Vector3(0, -0.45, 0), 0.7)
	var high := p.camera.global_position.y
	check(high - low > 0.8, "three pushes lifted the head %.2f m" % (high - low))
	check(await until(func() -> bool: return l.stage == CrashLevel.Stage.UP, 20.0), "on your feet")
	hands_down()
	check(l.deck.is_calm() and not l.deck.is_dead(), "Deck is waiting")
	check(await walk(Vector3(-3.5, 0, -6.5)) and await walk(Vector3(3.5, 0, -6.8), 0.4), "walked round the nose of the wreck")
	await heard(l.talk, "C03", 10.0)
	check(await until(func() -> bool: return not l.deck.is_calm(), 20.0), "he comes for you")
	for i in 250:
		# Ease the hand in. A hand that jumps there is a punch.
		p.hands[0].global_position = p.hands[0].global_position.move_toward(l.tags.global_position, 0.04)
		await steps(1)
		if p.hands[0].global_position.distance_to(l.tags.global_position) < 0.03:
			break
	p.hands[0].grip = 1.0
	await steps(3)
	check(Game.flags.get(&"deck") == &"tags", "took his tags")
	check(await walk(Vector3(0, 0, -23.0)), "the way north is open")
	await walk(Vector3(0, 0, -25.5), 0.3, 5.0)
	check(await until(func() -> bool: return next_level != &"", 10.0), "walking north leaves the crash")
	print("    went to ", next_level, " flags ", Game.flags)
