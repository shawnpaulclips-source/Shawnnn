extends Node
## Plays each creature with scripted hands and checks what it does.
## Run: godot --headless --xr-mode off --fixed-fps 72 res://creatures/tests/creature_tests.tscn
## ONLY=word runs the tests whose name contains it.

const FAR := Vector3(0.3, 1.0, 7.0)

var main: Main
var room: CreatureRoom
var p: Player
var hand: Hand
var other: Hand
var _bad := 0
var _ran := 0


func _ready() -> void:
	var only := OS.get_environment("ONLY")
	for m in get_method_list():
		if m.name.begins_with("test_") and (only == "" or m.name.contains(only)):
			await _fresh()
			var before := _bad
			await call(m.name)
			_ran += 1
			print("%s  %s" % ["ok  " if _bad == before else "FAIL", m.name])
			main.queue_free()
			await get_tree().process_frame
	print("%d tests, %d failed checks" % [_ran, _bad])
	get_tree().quit(1 if _bad > 0 or _ran == 0 else 0)


func check(ok: bool, what: String) -> void:
	if not ok:
		_bad += 1
		print("      not true: ", what)


func _fresh() -> void:
	seed(11)
	MicEar.fake = 0.0
	Sfx.played.clear()
	Game.flags.clear()
	main = Main.new()
	main.scripted = true
	main.first_level = &"creatures"
	add_child(main)
	room = main.level
	p = main.player
	other = p.hands[0]
	hand = p.hands[1]
	hands_away()
	await steps(2)


func hands_away() -> void:
	hand.global_position = p.global_position + Vector3(0.3, 0.9, 0.1)
	other.global_position = p.global_position + Vector3(-0.3, 0.9, 0.1)


func steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Waits until something is true, at most `seconds`.
func until(what: Callable, seconds: float) -> bool:
	for i in int(seconds * 72.0):
		if what.call():
			return true
		await get_tree().physics_frame
	return what.call()


func stand_at(at: Vector3) -> void:
	p.global_position = at
	hands_away()


func holding(item: Item, h: Hand = hand) -> Item:
	room.add_child(item)
	item.global_transform = h.global_transform
	h.grip = 1.0
	h.take(item)
	return item


func drop() -> void:
	hand.grip = 0.0
	await steps(2)


func move(h: Hand, to: Vector3, speed: float) -> void:
	var from := h.global_position
	var n := maxi(1, ceili(from.distance_to(to) / (speed / 72.0)))
	for i in n:
		h.global_position = from.lerp(to, float(i + 1) / n)
		await get_tree().physics_frame


# --- Animals ------------------------------------------------------------------

func test_every_name_on_the_board_appears() -> void:
	for title: String in CreatureRoom.NAMES:
		var c := room.summon(title)
		check(c != null, title + " exists")
		await steps(20)
		check(not c.is_dead(), title + " is alive")
		check(c.head_position().is_finite(), title + " has a head somewhere")


func _tame_dog(trust := 50.0) -> Biscuit:
	stand_at(Vector3(0, 0, 0.5))
	var d := room.summon("biscuit") as Biscuit
	d.start_free(trust)
	await steps(5)
	return d


func test_biscuit_from_growl_to_friend() -> void:
	var d := room.summon("biscuit") as Biscuit
	stand_at(Vector3(0, 0, 0.2))
	await steps(60)
	check(d.now[&"growl"] > 0.5, "it growls at a stranger")
	p.camera.position.y = 1.0
	hand.grip = 1.0
	hand.global_position = d.head_position() + Vector3(0, 0, 0.5)
	check(await until(func() -> bool: return d.sniffed, 6.0), "kneeling with a closed hand lets it sniff you")
	check(not d.free, "still chained")
	hand.grip = 0.0
	await steps(3)
	for i in 2:
		var treat := DogTreat.new()
		holding(treat)
		for k in 300:
			if hand.item == null:
				break
			hand.global_position = hand.global_position.lerp(d.mouth_position(), 0.08)
			await steps(1)
		await drop()
		hand.global_position = d.head_position() + Vector3(0, 0.2, 0.6)
		await steps(140)
	check(d.meals == 2, "two treats eaten from the hand, got %d" % d.meals)
	hand.global_position = d._collar.global_position
	await steps(1)
	hand.grip = 1.0
	await steps(2)
	check(d.free, "the chain comes off at the collar")
	check(d.get_parent() == main, "it now travels between levels with you")
	hand.grip = 0.0
	hands_away()
	p.camera.position.y = 1.68
	stand_at(Vector3(4, 0, 3))
	check(await until(func() -> bool: return d.global_position.distance_to(p.global_position) < 4.3, 8.0), "it follows")


func test_biscuit_likes_petting() -> void:
	var d: Biscuit = await _tame_dog(40.0)
	await steps(150)
	var before := d.trust
	await move(hand, d.head_position() + Vector3(0.1, 0.5, 0), 3.0)
	await move(hand, d.head_position() + Vector3(0.05, 0.12, 0), 1.0)
	for i in 150:
		hand.global_position = hand.global_position.lerp(d._place[&"Head"] * (d.rest[&"LeftEar"] + Vector3(0.03, -0.01 + 0.01 * sin(i * 0.3), 0)), 0.15)
		await steps(1)
	check(d.trust > before, "petting raises trust")
	check(d.now[&"wag"] > 0.6, "the tail goes")
	check(d.now[&"scratch"] > 0.3, "the good ear makes its leg kick")
	check(d.times_hit == 0, "a stroke is not a slap")


func test_biscuit_remembers_a_punch() -> void:
	var d: Biscuit = await _tame_dog(50.0)
	await steps(30)
	hand.grip = 1.0
	hand.global_position = d.global_position + Vector3(0.6, 0.6, 0)
	await steps(2)
	await move(hand, d.global_position + Vector3(0, 0.6, 0), 4.0)
	check(d.times_hit >= 1, "it noticed")
	check(d.trust < 45.0, "trust drops")
	check(d.limp_time > 0.0, "it limps")
	for i in 30:
		d._damage(50.0, false)
	check(not d.is_dead(), "it cannot die")


func test_biscuit_fetches_a_bone() -> void:
	var d: Biscuit = await _tame_dog(50.0)
	await steps(60)
	var bone := holding(ChewBone.new())
	hand.global_position = p.global_position + Vector3(0.3, 1.3, 0.2)
	await steps(3)
	hand.item = null
	bone.released(Vector3(0.5, 2, -4.5), Vector3.ZERO)
	check(await until(func() -> bool: return d.carrying == bone, 9.0), "it picks the bone up")
	check(await until(func() -> bool: return d.carrying and d.global_position.distance_to(p.global_position) < 1.3, 9.0), "and brings it back")
	hand.grip = 0.0
	await steps(2)
	hand.global_position = d._jaws.global_position
	hand.grip = 1.0
	await steps(2)
	check(hand.item == bone, "and lets you take it")


func test_biscuit_loose_ear() -> void:
	var d: Biscuit = await _tame_dog(60.0)
	await steps(100)
	hand.grip = 0.0
	await steps(2)
	hand.global_position = d._place[&"RightEar"] * d.rest[&"RightEar"].lerp(d._caps[&"RightEar"][1], 0.6)
	hand.grip = 1.0
	await steps(2)
	check(d.ear_off and hand.item is Scrap, "the ear is in your hand")
	hand.global_position = d.head_position() + Vector3(0.6, 0.5, 0)
	await steps(10)
	hand.global_position += d._place[&"Head"] * d.rest[&"RightEar"] - hand.item.global_position
	await steps(2)
	hand.global_position += d._place[&"Head"] * d.rest[&"RightEar"] - hand.item.global_position
	await steps(1)
	hand.grip = 0.0
	await steps(3)
	check(d.skins[&"RightEar"].visible and not d.gone.has(&"RightEar"), "pressed back on, it stays")


func test_biscuit_drags_a_zombie_off_you() -> void:
	var d: Biscuit = await _tame_dog(90.0)
	var z := Zombie.new()
	room.spawn(z, p.global_position + Vector3(0, 0, -1.9))
	z.wake()
	check(await until(func() -> bool: return z.grips.has(d._jaws), 8.0), "its jaws close on the zombie")
	check(d.mode == Biscuit.Mode.FIGHT, "it is fighting")


func test_biscuit_wears_a_helmet() -> void:
	var d: Biscuit = await _tame_dog(50.0)
	await steps(120)
	holding(DogGear.make(&"helmet"))
	for i in 20:
		hand.global_position += d._gear_spot(&"helmet").origin - hand.item.global_position
		await steps(1)
	await drop()
	await steps(3)
	check(d.gear.has(&"helmet"), "the helmet is on")
	check(d.armour < 1.0, "and it helps")


func test_starved_dog_leaves() -> void:
	var d: Biscuit = await _tame_dog(50.0)
	Game.flags[&"day"] = 1
	await steps(4)
	Game.flags[&"day"] = 3
	await steps(4)
	check(d.mode == Biscuit.Mode.LEAVING, "two days without food and it goes")


func test_dogs_hunt_and_can_be_pried_off() -> void:
	stand_at(Vector3(0, 0, 2.5))
	var pack := room.summon("dog_pack") as DogPack
	hand.global_position = p.global_position + Vector3(0.1, 1.2, -0.5)
	var latched := func() -> Array: return pack.dogs.filter(func(d: ZombieDog) -> bool: return d.mode == ZombieDog.Mode.LATCHED)
	check(await until(func() -> bool: return not latched.call().is_empty(), 14.0), "one takes the arm you block with")
	check(p.health < 100.0, "it hurts")
	if latched.call().is_empty():
		return
	var d: ZombieDog = latched.call()[0]
	var free_hand := other if d._prey_hand == hand else hand
	free_hand.grip = 0.0
	await steps(2)
	free_hand.global_position = d.mouth_position()
	free_hand.grip = 1.0
	await steps(2)
	check(free_hand.gripping == d, "you can get a grip on it")
	await move(free_hand, free_hand.global_position + (free_hand.global_position - d._prey_hand.global_position + Vector3(0, 0.05, 0)).normalized() * 0.3, 0.8)
	await steps(3)
	check(d.mode != ZombieDog.Mode.LATCHED, "prying the jaws gets it off")


func test_dog_dies_and_loses_a_leg() -> void:
	var d := ZombieDog.new()
	room.spawn(d, Vector3(0, 0, -3))
	d.target = null
	await steps(5)
	var leg := d.sever(&"LeftFrontUpper")
	check(leg is Scrap and leg.get_meta("food_kind") == "meat", "a leg comes off as meat")
	check(not d.dead, "three legs will do")
	d.shot(d.head_position() + Vector3(0, 0, 2), d.head_position() - Vector3(0, 0, 1), 1.0)
	check(d.dead, "a rifle round through the head ends it")
	await steps(80)


func test_rats_go_for_food_first() -> void:
	stand_at(Vector3(0, 0, 1.0))
	var nest := room.summon("rat_swarm") as RatSwarm
	var meat := Props.ration()
	room.add_child(meat)
	meat.global_position = Vector3(2.0, 0.2, -3.0)
	await steps(80)
	var eating := nest.rats.filter(func(r: ZombieRat) -> bool: return r.mode == ZombieRat.Mode.EAT).size()
	check(eating >= 6, "the food pulls them in, %d of 8" % eating)


func test_rats_eat_bodies() -> void:
	stand_at(Vector3(6, 0, 6))
	var z := Zombie.new()
	room.spawn(z, Vector3(0, 0, -3))
	await steps(2)
	z.wounds.stab_brain()
	z._die()
	var nest := room.summon("rat_swarm") as RatSwarm
	await steps(120)
	check(nest.rats.any(func(r: ZombieRat) -> bool: return r.mode == ZombieRat.Mode.GNAW), "they find the body")
	z.set_meta("eaten", 139.9)
	check(await until(func() -> bool: return not is_instance_valid(z), 6.0), "and in the end it is gone")


func test_rats_climb_when_you_stand_still() -> void:
	stand_at(Vector3(0, 0, -1.0))
	var nest := room.summon("rat_swarm") as RatSwarm
	check(await until(func() -> bool: return nest.rats.any(func(r: ZombieRat) -> bool: return r.mode == ZombieRat.Mode.CLIMB), 9.0), "up your legs")


func test_cat_drops_on_you_and_is_pulled_off() -> void:
	stand_at(Vector3(2.5, 0, -3.0))
	var c := room.summon("zombie_cat") as ZombieCat
	c.patience = 0.5
	p.camera.rotation.y = PI
	check(await until(func() -> bool: return c.mode == ZombieCat.Mode.CLING, 9.0), "it lands on your shoulders")
	hand.grip = 0.0
	await steps(2)
	hand.global_position = c._place[&"Chest"] * c.rest[&"Chest"]
	hand.grip = 1.0
	await steps(2)
	check(c.held_by == hand, "you have it by the scruff")
	hand.grip = 0.0
	await steps(3)
	check(c.held_by == null, "and off it goes")


# --- Monsters -----------------------------------------------------------------

## Stands a step in front of it, waits for hello.
func meet(title: String, apart := 1.3) -> Monster:
	var m := room.summon(title) as Monster
	stand_at(CreatureRoom.SPOT + Vector3(0, 0, apart))
	await steps(40)
	return m


## Carries what is in your hand into its palm.
func give(m: Monster, item: Item) -> void:
	holding(item)
	hand.global_position = p.camera.global_position + Vector3(0.1, -0.3, -0.45)
	for i in 240:
		if hand.item == null:
			break
		hand.global_position = hand.global_position.lerp(m.sim.pos[&"RightHandEnd"], 0.06)
		await steps(1)
	hand.grip = 0.0
	hands_away()
	await steps(3)


func test_cook_wants_you_to_eat() -> void:
	var m: CookMonster = await meet("cook")
	check(m.mood == Monster.Mood.TALK, "he talks first")
	check(await until(func() -> bool: return m._bowl != null, 14.0), "he holds out a bowl")
	if m._bowl == null:
		return
	await steps(30)
	hand.grip = 0.0
	hand.global_position = m._bowl.global_position
	await steps(1)
	hand.grip = 1.0
	await steps(2)
	check(hand.item is StewBowl, "you can take it")
	hand.global_position = p.mouth_position()
	await steps(160)
	check(m.mood == Monster.Mood.FRIEND, "eat it and he loves you")
	check(Game.flags.get(&"bad_meat", 0) == 1, "it was bad meat")


func test_cook_hates_waste() -> void:
	var m: CookMonster = await meet("cook")
	m._was_spilled()
	check(m.mood != Monster.Mood.HOSTILE, "once is an accident")
	m._was_spilled()
	check(m.mood == Monster.Mood.HOSTILE, "twice is not")


func test_nurse_takes_a_bandage_and_heals_you() -> void:
	var m: NurseAdeline = await meet("nurse_adeline")
	await give(m, Props.bandage())
	check(m.mood == Monster.Mood.FRIEND, "a bandage makes a friend")
	p.health = 40.0
	p._since_hurt = -100.0
	check(await until(func() -> bool: return p.health > 90.0, 12.0), "she patches you up")


func test_radio_man_wants_quiet() -> void:
	var m: RadioMan = await meet("radio_man", 3.0)
	Game.noise(p.global_position, 10.0)
	check(m.gesture == &"clutch", "a bang hurts him")
	m._quiet = 19.5
	check(await until(func() -> bool: return m.mood == Monster.Mood.FRIEND, 2.0), "quiet makes a friend")
	var angry := RadioMan.new()
	room.spawn(angry, Vector3(3, 0, -3))
	await steps(3)
	for i in 3:
		angry.hear(p.global_position)
	check(angry.mood == Monster.Mood.HOSTILE, "three bangs do not")


func test_pike_salutes_dog_tags_once() -> void:
	var m: SergeantPike = await meet("sergeant_pike", 4.0)
	holding(DogTags.new())
	hand.global_position = p.camera.global_position + Vector3(0.1, -0.1, -0.45)
	check(await until(func() -> bool: return m.gesture == &"salute", 2.0), "he salutes the tags")
	hands_away()
	check(await until(func() -> bool: return m.mood == Monster.Mood.HOSTILE, 9.0), "then he comes for you")


func test_pike_commands_the_dead_and_his_plate_holds() -> void:
	var m: SergeantPike = await meet("sergeant_pike", 7.0)
	var z := Zombie.new()
	room.spawn(z, Vector3(-5, 0, -5))
	await steps(3)
	m.turn_on_you()
	m._order = 0.0
	await steps(3)
	check(z.mode == Zombie.Mode.HUNTING, "his order wakes the dead")
	var chest := m.sim.pos[&"Chest"]
	m.shot(chest + Vector3(0, 0, 3), chest - Vector3(0, 0, 3), 1.0)
	check(m._marks.is_empty(), "the plate stops a bullet")
	for i in 6:
		chest = m.sim.pos[&"Chest"]
		m.shot(chest + Vector3(0, 0, 3), chest - Vector3(0, 0, 3), 1.0)
	check(not m._marks.is_empty(), "but not forever")


func test_twins_are_cut_apart() -> void:
	var t := room.summon("the_twins") as TheTwins
	stand_at(CreatureRoom.SPOT + Vector3(-0.6, 0, 1.0))
	await steps(60)
	check(t.is_calm(), "they only argue")
	holding(Knife.new())
	hand.global_basis = Basis.looking_at(Vector3.FORWARD)
	for i in 30:
		if not t.is_joined:
			break
		var b := t.bridge()
		var middle := b[0].lerp(b[1], 0.5) + Vector3(0, 0, 0.17)
		hand.global_position = middle + Vector3(0, 0.3, 0)
		hand._blade_was.clear()
		await steps(1)
		await move(hand, middle - Vector3(0, 0.3, 0), 3.0)
	check(not t.is_joined, "the flesh between them parts")
	check(t.ross.mood == Monster.Mood.FRIEND, "the one on your side is grateful, mood %d" % t.ross.mood)
	check(t.cal.mood == Monster.Mood.HOSTILE, "the other is not")


func test_collector_pays_for_an_eye() -> void:
	var m: Collector = await meet("collector")
	var eye := BitItem.new()
	eye.kind = &"eye"
	eye.size = Vector3.ONE * 0.03
	eye.box(eye.size)
	await give(m, eye)
	check(m._deals == 1, "he takes it")
	check(await until(func() -> bool: return m.presenting(), 12.0), "and pays")
	m._greed = 2.0
	m._presenting = null
	check(await until(func() -> bool: return m.mood == Monster.Mood.HOSTILE, 14.0), "never trust him")


func test_choir_pulls_and_dies_nine_times() -> void:
	var c := room.summon("choir") as Choir
	stand_at(CreatureRoom.SPOT + Vector3(0, 0, 3.0))
	var before := p.global_position.distance_to(c.global_position)
	await steps(150)
	check(p.global_position.distance_to(c.global_position) < before - 0.1, "your feet drift toward it")
	check(c.is_calm(), "it only asks")
	for i in 9:
		var e := c._ends(i)
		var at := e[0].lerp(e[1], 0.5)
		c.shot(at + Vector3(0, 2, 0.01), at - Vector3(0, 0.05, 0), 1.0)
		check(not c.is_calm() or c.is_dead(), "hurting one angers all")
	check(c.is_dead(), "nine heads, nine shots, %d left" % c.heads_left)


func test_choir_offers_a_place() -> void:
	room.summon("choir")
	stand_at(CreatureRoom.SPOT + Vector3(0, 0, 1.4))
	p.camera.position.y = 0.9
	check(await until(func() -> bool: return Game.flags.get(&"choir") == &"joined", 10.0), "kneel long enough and you are the tenth")


func test_burnt_man_drinks() -> void:
	var m: BurntMan = await meet("burnt_man")
	m.route = Vector3(4, 0, -5)
	await give(m, Props.bottle())
	check(m.mood == Monster.Mood.FRIEND, "water is all he wanted")
	check(Game.flags.get(&"burnt_route", false), "the route opens")
	check(await until(func() -> bool: return m.global_position.distance_to(m.route) < 0.6, 14.0), "he leads the way")


func test_burnt_man_never_fights() -> void:
	var m: BurntMan = await meet("burnt_man")
	m.shot(m.sim.pos[&"Chest"] + Vector3(0, 0, 1), m.sim.pos[&"Chest"] - Vector3(0, 0, 1), 0.5)
	check(m.is_calm(), "even when shot")
	m.wounds.stab_brain()
	m._die()
	check(Game.flags.get(&"burnt_man") == &"mercy", "an end is a mercy")


func test_surgeon_replaces_an_arm() -> void:
	var m: Surgeon = await meet("surgeon", 5.0)
	m.turn_on_you()
	await steps(10)
	m.sever(&"LeftUpperArm")
	check(m.wounds.is_gone(&"LeftHand"), "the arm is off")
	check(await until(func() -> bool: return not m.wounds.is_gone(&"LeftHand"), 9.0), "he fits another")
	check(m.spares == 2, "one spare used")
	await steps(60)
	check(not m.is_dead() and m.sim.has(&"LeftHandEnd"), "and it works")
	m.wounds.stab_brain()
	m._die()
	await steps(30)
	check(m.is_dead(), "no spare for the brain")


func test_maggie_and_her_rats() -> void:
	var m: OldMaggie = await meet("old_maggie", 2.0)
	await steps(200)
	check(p.health >= 100.0, "her rats leave you alone")
	m._sat = 21.9
	await steps(20)
	check(m.mood == Monster.Mood.FRIEND, "sit with her and she likes you")
	m.swarm.rats[0].die()
	await steps(3)
	check(m.mood == Monster.Mood.HOSTILE, "kill a rat and she does not")
	check(not m.swarm.rats[1].tame, "and neither do they")


func test_listener_hears_you() -> void:
	var m := room.summon("listener") as Listener
	stand_at(Vector3(0, 0, 3))
	await steps(140)
	check(m.is_calm(), "silence is safety")
	check(p.health >= 100.0, "nothing happens")
	MicEar.fake = 0.4
	await steps(4)
	check(not m.is_calm(), "your real voice gives you away")
	check(await until(func() -> bool: return p.health < 100.0, 9.0), "and it is fast")


func test_high_five() -> void:
	var m: NurseAdeline = await meet("nurse_adeline", 1.1)
	m.set_mood(Monster.Mood.FRIEND)
	hand.global_position = p.camera.global_position + Vector3(0.15, -0.05, -0.40)
	check(await until(func() -> bool: return m.gesture == &"five", 2.0), "she raises a hand back")
	var palm := func() -> Vector3: return m.sim.pos[&"RightHand"].lerp(m.sim.pos[&"RightHandEnd"], 0.6)
	await steps(50)
	hand.global_position = palm.call() + Vector3(0, 0.05, 0.3)
	await steps(6)
	await move(hand, palm.call(), 2.0)
	await steps(3)
	check(Sfx.played.get(&"high_five", 0) > 0, "contact")
	check(not m.wounds.is_gone(&"RightHand"), "a gentle one leaves the hand on")
	hand.global_position = p.camera.global_position + Vector3(0.15, -0.05, -0.40)
	await steps(230)
	hand.global_position = palm.call() + Vector3(0, 0.1, 0.5)
	await steps(6)
	await move(hand, palm.call() - Vector3(0, 0, 0.05), 9.0)
	await steps(3)
	check(m.wounds.is_gone(&"RightHand"), "a hard one does not")
	check(m.mood == Monster.Mood.FRIEND, "no hard feelings")


func test_greeting_changes_with_blood() -> void:
	hand.bloody(0.9)
	check(Monster.bloody_hands(p), "red hands are noticed")
