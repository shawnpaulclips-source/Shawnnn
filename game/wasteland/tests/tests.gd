extends Node
## Plays the street, the fort and the radio room with scripted hands.
## Run: godot --headless --xr-mode off --fixed-fps 72 res://wasteland/tests/tests.tscn
## ONLY=word runs the tests whose names contain it.

const DT := 1.0 / 72.0
const FAR := Vector3(0, 500, 0)

var main: Main
var p: Player
var s: WLSurvival
var left: Hand
var right: Hand
var _bad := 0
var _ran := 0


func _ready() -> void:
	var only := OS.get_environment("ONLY")
	for m in get_method_list():
		if m.name.begins_with("test_") and (only == "" or m.name.contains(only)):
			var before := _bad
			var at := Time.get_ticks_msec()
			await call(m.name)
			_ran += 1
			print("%s  %s  %.1fs" % ["ok  " if _bad == before else "FAIL", m.name, (Time.get_ticks_msec() - at) * 0.001])
			main.queue_free()
			await get_tree().process_frame
			await get_tree().process_frame
	print("%d tests, %d failed checks" % [_ran, _bad])
	get_tree().quit(1 if _bad > 0 or _ran == 0 else 0)


func check(ok: bool, what: String) -> void:
	if not ok:
		_bad += 1
		print("      not true: ", what)


func enter(id: StringName) -> WLLevel:
	seed(7)
	Game.flags.clear()
	Sfx.played.clear()
	main = Main.new()
	main.scripted = true
	main.first_level = id
	add_child(main)
	p = main.player
	s = WLSurvival.current
	left = p.hands[0]
	right = p.hands[1]
	rest()
	await steps(3)
	return main.level


func rest() -> void:
	for h in p.hands:
		h.grip = 0.0
		h.global_transform = Transform3D(Basis.IDENTITY, p.global_position + Vector3(-0.25 if h.left else 0.25, 0.9, -0.1))


func steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func stand(at: Vector3, yaw := 0.0) -> void:
	p.place(Transform3D(Basis(Vector3.UP, yaw), at))
	rest()
	await steps(2)


## Walks the body the way the stick would, walls, stairs, gravity and all.
func walk(to: Vector3, seconds := 12.0) -> bool:
	for i in int(seconds * 72.0):
		var way := (to - p.global_position) * Vector3(1, 0, 1)
		if way.length() < 0.15:
			return true
		p.velocity = way.normalized() * 1.9 + Vector3(0, 0.0 if p.is_on_floor() else p.velocity.y - 9.8 * DT, 0)
		p.move_and_slide()
		rest()
		await get_tree().physics_frame
	return false


func fall(seconds := 1.2) -> void:
	for i in int(seconds * 72.0):
		p.velocity = Vector3(0, p.velocity.y - 9.8 * DT if not p.is_on_floor() else 0.0, 0)
		p.move_and_slide()
		await get_tree().physics_frame


func hold(h: Hand, i: Item, at: Vector3, basis := Basis.IDENTITY) -> void:
	if i.get_parent() == null:
		Game.level.add_child(i)
	h.global_transform = Transform3D(basis, at)
	i.global_transform = Transform3D(basis, at)
	h.grip = 1.0
	h._closed = true
	h.take(i)


func drag(h: Hand, to: Vector3, speed := 1.5) -> void:
	var from := h.global_position
	var n := maxi(1, ceili(from.distance_to(to) / (speed * DT)))
	for i in n:
		h.global_position = from.lerp(to, float(i + 1) / n)
		await get_tree().physics_frame


func pull_handle(h: Hand, handle: WLHandle) -> void:
	h.grip = 0.0
	h.global_position = handle.global_position
	await steps(2)
	h.grip = 1.0
	await steps(2)


func calm(l: WLLevel) -> void:
	for e in l.spots:
		e.near = -100.0


# --- Meters -------------------------------------------------------------------

func test_meters_run_down_and_food_fills_them() -> void:
	calm(await enter(&"street"))
	s.hunger = 50.0
	s.thirst = 50.0
	await steps(72)
	check(s.hunger < 50.0 and s.thirst < 50.0, "both meters fall")
	var ration := WLItems.make(&"ration")
	hold(right, ration, p.mouth_position())
	await steps(72 * 6)
	check(s.hunger > 85.0, "a ration feeds you, hunger %.0f" % s.hunger)
	check(right.item == null, "the ration is gone")
	right.grip = 0.0
	await steps(2)
	var water := WLItems.make(&"water")
	hold(right, water, p.mouth_position())
	await steps(72)
	check(s.thirst < 51.0, "an upright bottle pours nothing")
	right.global_basis = Basis(Vector3.RIGHT, 2.0)
	right.global_position = p.mouth_position()
	water.follow()
	await steps(72 * 5)
	check(s.thirst > 85.0, "a tipped one does, thirst %.0f" % s.thirst)
	check(water.title == "Empty bottle", "and it ends up empty")


func test_starving_weakens_and_kills() -> void:
	calm(await enter(&"street"))
	s.hunger = 0.0
	s.thirst = 0.0
	await steps(72)
	check(p.strength < 0.6, "hungry hands are weak")
	check(p.health < 100.0, "running on empty hurts")
	p.health = 1.0
	await steps(144)
	check(p._down, "and it can kill you")


func test_bandage_stops_bleeding() -> void:
	calm(await enter(&"street"))
	p.hurt(30.0, FAR)
	await steps(2)
	check(s.bleeding > 0.3, "a bite bleeds")
	left.global_position = p.global_position + Vector3(0, 1.1, -0.35)
	hold(right, WLItems.make(&"bandage"), left.to_global(Vector3(0, -0.14, 0)))
	await steps(140)
	check(s.bleeding == 0.0, "the bandage stops it")
	check(right.item == null, "and is used up")


func test_mask_keeps_the_dust_out() -> void:
	calm(await enter(&"street"))
	var face := p.camera.global_transform * Vector3(0, -0.04, -0.08)
	hold(right, WLItems.make(&"mask"), face + Vector3(0, 0, -0.5))
	await steps(3)
	await drag(right, face)
	await steps(3)
	check(s.masked, "the mask goes on")
	right.grip = 0.0
	s.radiation = 0.0
	rest()
	await steps(5)
	right.grip = 1.0
	right.global_position = face
	await steps(4)
	check(not s.masked and right.item != null, "and a fist at the chin takes it off")


func test_raw_meat_smells_and_cooks() -> void:
	calm(await enter(&"fort"))
	var fire: Node3D = get_tree().get_nodes_in_group("fire")[0]
	var meat := Props.bottle()
	meat.set_meta("food_kind", "meat")
	meat.add_to_group("food")
	Game.level.add_child(meat)
	meat.freeze = true
	meat.global_position = fire.global_position + Vector3(0, 0.1, 0)
	await steps(72 * 14)
	check(meat.has_meta("cooked"), "meat over the stove cooks")


func test_weight_slows_you() -> void:
	calm(await enter(&"street"))
	await steps(3)
	var light := p.pace
	var rock := WLItems.make(&"water")
	rock.mass = 30.0
	hold(right, rock, p.global_position + Vector3(0.3, 1, -0.3))
	await steps(3)
	check(light > 0.95 and p.pace < 0.75, "thirty kilos drags, pace %.2f to %.2f" % [light, p.pace])


# --- The street ---------------------------------------------------------------

func test_doors_open_by_hand_and_bodies_pass() -> void:
	var l := await enter(&"street") as WLStreet
	calm(l)
	check(l.guide.doors.size() > 8, "the street has doors")
	var opened := 0
	for d in l.guide.doors:
		if d.locked != "":
			continue
		var out := d.global_basis.z
		await stand(d.global_transform * Vector3(0.5, 0, 0.7))
		await pull_handle(right, d.handles[0])
		if right.item == null:
			print("      no grip on door at ", d.global_position)
			continue
		for k in 90:
			var a := minf(d.limit, k * 0.02) * d.swing
			right.global_position = d.to_global(Vector3(d.size.x - 0.07, 1.0, 0).rotated(Vector3.UP, a))
			await get_tree().physics_frame
		if d.value > 1.0:
			opened += 1
		else:
			print("      stuck door at ", d.global_position, " value ", d.value, " ", out)
		rest()
	var free := l.guide.doors.filter(func(d: WLOpenable) -> bool: return d.locked == "").size()
	check(opened == free, "%d of %d unlocked doors open by hand" % [opened, free])


func test_cupboards_give_up_what_is_inside() -> void:
	var l := await enter(&"street") as WLStreet
	calm(l)
	var got := 0
	var tried := 0
	for o: WLOpenable in l.find_children("*", "WLOpenable", true, false):
		if o.is_door or o.contents.is_empty() or o.locked != "" or tried >= 12:
			continue
		tried += 1
		o.set_value(o.limit)
		await steps(2)
		if not is_instance_valid(o.contents[0]):
			continue
		var i := o.contents[0]
		await stand(Vector3(i.global_position.x, 0, i.global_position.z) + o.global_basis.z * 0.7)
		right.global_position = i.global_position
		await steps(1)
		right.grip = 1.0
		await steps(3)
		if right.item and not right.item is WLHandle:
			got += 1
			check(right.item.get_parent() == l, "%s leaves the cupboard with you" % right.item.title)
			right.grip = 0.0
			await steps(2)
			right.item = null
		else:
			print("      got ", right.item, " out of ", o.kind, " at ", o.global_position, " holding ", i.title)
		rest()
		await steps(2)
	check(tried >= 10 and got == tried, "took something from %d of %d" % [got, tried])


func test_cake_wakes_the_party() -> void:
	var l := await enter(&"street") as WLStreet
	check(l.guests.size() == 4, "four guests")
	await stand(l.cake.global_position * Vector3(1, 0, 1) + Vector3(0, 0, 1.0))
	await steps(60)
	var before := l.guests.filter(func(g: Dictionary) -> bool: return (g.enemy as WLTurned).mode == Zombie.Mode.WAITING).size()
	check(before == 4, "they sit still while you come close, %d" % before)
	right.global_position = l.cake.global_position + Vector3(0, 0.12, 0)
	await steps(5)
	rest()
	await steps(200)
	var up := l.guests.filter(func(g: Dictionary) -> bool: return (g.enemy as WLTurned).mode != Zombie.Mode.WAITING).size()
	check(up == 4, "touch the cake and all of them get up, %d" % up)


func test_wires_trap_and_can_be_cut() -> void:
	var l := await enter(&"street") as WLStreet
	calm(l)
	check(l.wires.size() == 3, "three wires")
	var a: Dictionary = l.wires[0]
	p.knife.remove_meta("sheathed")
	hold(right, p.knife, (a.a + a.b) * 0.5 + Vector3(0, 0, 0.1), Basis.looking_at(Vector3.FORWARD))
	await steps(2)
	check(not a.live and p.health > 99.0, "a knife cuts one safely")
	right.grip = 0.0
	var c: Dictionary = l.wires[1]
	var mid: Vector3 = (c.a + c.b) * 0.5
	await stand(Vector3(mid.x, mid.y - 0.22, mid.z))
	await steps(3)
	check(not c.live and p.health < 75.0, "walking into one hurts")


func test_pit_drops_you_and_the_rafters_lead_out() -> void:
	var l := await enter(&"street") as WLStreet
	calm(l)
	var h := l._houses[4]
	await stand(h.base * Vector3(-1.3, 0, -2.75))
	await steps(3)
	check(l.pit_open, "the floor gives way")
	await steps(3)
	await fall()
	check(p.global_position.y < -2.0, "you land in the cellar at %.1f" % p.global_position.y)
	for to: Vector3 in [Vector3(-2.4, 0, -5.8), Vector3(-4.3, 0, -5.4), Vector3(-4.3, 0, -3.85), Vector3(-0.1, 0, -3.85), Vector3(0.5, 0, -3.85)]:
		if not await walk(h.base * to, 6.0):
			print("      stopped at ", h.base.affine_inverse() * p.global_position, " going to ", to)
	check(p.global_position.y > -0.2, "and can climb out, height %.2f" % p.global_position.y)


func test_safe_opens_with_its_key() -> void:
	var l := await enter(&"street") as WLStreet
	calm(l)
	check(l.safe.locked == "key", "locked first")
	hold(right, WLItems.key("Safe key"), l.safe.handle_position())
	await steps(3)
	check(l.safe.locked == "", "the key opens it")


func test_dirty_boots_wake_the_cleaner() -> void:
	var l := await enter(&"street") as WLStreet
	var h := l._houses[3]
	await stand(h.base * Vector3(-0.6, 0, 1.8))
	await steps(20)
	await stand(h.base * Vector3(-0.6, 0, 0.7))
	await steps(140)
	check(not l.boots_dirty, "the mat cleans them")
	await stand(h.base * Vector3(-3.0, 0, -1.5))
	await steps(30)
	check((l.cleaner.enemy as WLTurned).dormant, "clean boots are allowed in")
	l.boots_dirty = true
	await steps(5)
	check(not (l.cleaner.enemy as WLTurned).dormant, "dirty ones are not")


func test_the_dead_come_round_the_walls() -> void:
	var l := await enter(&"street") as WLStreet
	calm(l)
	var h := l._houses[1]
	# In the back bedroom, with the dead standing in the road.
	await stand(h.base * Vector3(-2.8, 0, -6.5))
	for d in l.guide.doors:
		if d.locked == "":
			d.set_value(d.limit)
	var z := WLTurned.new()
	l.spawn(z, h.base * Vector3(-0.6, 0, 4.0))
	z.wake()
	var gap := 99.0
	for k in 72 * 40:
		p.health = 100.0
		p._down = false
		await get_tree().physics_frame
		gap = minf(gap, z.global_position.distance_to(p.global_position))
		if gap < 1.0:
			break
	check(gap < 1.0, "it finds its way to you, %.1f m off at %s" % [gap, h.base.affine_inverse() * z.global_position])


func test_shut_doors_get_broken_down() -> void:
	var l := await enter(&"street") as WLStreet
	calm(l)
	var h := l._houses[1]
	await stand(h.base * Vector3(-0.6, 0, -2.0))
	var front: WLOpenable
	for d in l.guide.doors:
		if d.global_position.distance_to(h.base * Vector3(-1.05, 0, 0)) < 0.1:
			front = d
	check(front != null, "the front door is where the safe house looks for it")
	front.set_value(0.0)
	front.locked = ""
	front.strength = 3
	var z := WLTurned.new()
	l.spawn(z, h.base * Vector3(-0.6, 0, 2.5))
	z.wake()
	for k in 72 * 25:
		p.health = 100.0
		if not front.is_shut():
			break
		await get_tree().physics_frame
	check(not front.is_shut(), "it breaks the door in, strength %d, body at %s" % [front.strength, h.base.affine_inverse() * z.global_position])


func test_your_body_gets_up_with_your_bag() -> void:
	var l := await enter(&"street") as WLStreet
	calm(l)
	await stand(Vector3(0, 0, -20))
	var pack := p.pack
	var had := pack.contents.size()
	p.hurt(200.0, FAR)
	await steps(72 * 3)
	check(p.health > 90.0, "you wake up")
	check(is_instance_valid(l._you), "your body is up too")
	check(not pack.worn, "and it has the bag")
	await steps(10)
	check(pack.global_position.distance_to(l._you.global_position) < 2.0, "on its back")
	await stand(l._you.global_position + Vector3(0, 0, 1.2))
	right.global_position = pack.global_position
	await steps(1)
	right.grip = 1.0
	await steps(3)
	check(right.item == pack, "you can pull it off, got %s" % right.item)
	check(pack.contents.size() == had, "with everything still in it")


func test_rain_and_lightning() -> void:
	var l := await enter(&"street") as WLStreet
	calm(l)
	l._weather = 0.0
	await steps(72 * 7)
	check(l.rain > 0.5, "black rain comes down")
	var was := s.radiation
	await steps(72)
	check(s.radiation > was, "and it is hot")
	l.lightning()
	await steps(4)
	check(l._crowd != null, "the crowd is ready for the flash")


func test_street_ends_at_the_fort() -> void:
	var l := await enter(&"street") as WLStreet
	calm(l)
	await stand(Vector3(0, 0, -107))
	await walk(Vector3(0, 0, -109), 3.0)
	await steps(72 * 2)
	check(main.level is WLFort, "the gate leads into Fort Halden")


# --- The fort -----------------------------------------------------------------

func test_generator_to_radio_room() -> void:
	var l := await enter(&"fort") as WLFort
	calm(l)
	check(l.radio_door.locked == "power", "the radio building has no power")
	var can: Item = null
	for i: Item in get_tree().get_nodes_in_group("items"):
		if i.title == "Fuel can":
			can = i
	check(can != null, "there is a fuel can")
	await stand(l.generator_at + Vector3(0, 0, 1.3))
	var tip := Basis(Vector3.RIGHT, -1.5)
	var cap := l.generator_at + Vector3(-0.5, 1.0, 0)
	hold(right, can, cap - tip * Vector3(0, 0.2, -0.15), Basis.IDENTITY)
	right.global_basis = tip
	can.follow()
	await steps(72 * 4)
	if l.fuel < 1.0:
		print("      spout ", can.to_global(Vector3(0, 0.2, -0.15)), " cap ", cap, " up ", can.global_basis.y.y)
	check(l.fuel >= 1.0, "it fills, %.2f" % l.fuel)
	right.grip = 0.0
	rest()
	await steps(3)
	var cord := l.get_node("Cord") as WLHandle
	await pull_handle(left, cord)
	check(left.item == cord, "a hand on the cord")
	var home := left.global_position
	for k in 3:
		await drag(left, home + Vector3(0, 0.15, 0.8), 2.5)
		await drag(left, home, 2.5)
	check(l.power, "three hard pulls start it, %d" % l._pulls)
	check(l.radio_door.locked == "", "and the door unlocks")
	rest()
	left.grip = 0.0
	l.radio_door.set_value(l.radio_door.limit)
	await stand(Vector3(0, 0, -82))
	await walk(Vector3(0, 0, -85), 4.0)
	await steps(72 * 2)
	check(main.level is WLRadioRoom, "you get into the radio room")


func test_scanner_takes_a_finger() -> void:
	var l := await enter(&"fort") as WLFort
	calm(l)
	await stand(l.scanner_at * Vector3(1, 0, 1) + Vector3(0, 0, 0.8))
	right.global_position = l.scanner_at
	await steps(5)
	check(l.armory_door.locked == "print", "your own hand is refused")
	var finger := BitItem.new()
	finger.kind = &"finger"
	l.add_child(finger)
	rest()
	await steps(120)
	hold(right, finger, l.scanner_at)
	await steps(5)
	check(l.armory_door.locked == "", "a dead soldier's finger is not")


func test_ward_battery_dies() -> void:
	var l := await enter(&"fort") as WLFort
	calm(l)
	await stand(Vector3(-11.5, 0, -28))
	await steps(72 * 2)
	check(l.battery == 0.0 and l._ward_lights[0].light_energy < 0.05, "the red light goes out on you")


# --- The radio room -----------------------------------------------------------

func _to_the_choice(l: WLRadioRoom) -> void:
	calm(l)
	await stand(Vector3(5.1, 0, -1.6))
	await pull_handle(right, l.breaker)
	check(right.item == l.breaker, "a hand on the breaker")
	await drag(right, right.global_position + Vector3(0, -0.5, 0), 1.0)
	check(l.stage == WLRadioRoom.Stage.CONNECTING, "throwing it opens the line")
	rest()
	l.clock = 74.5
	await steps(60)
	check(l.stage == WLRadioRoom.Stage.RINGING, "it rings")
	await stand(l.PHONE * Vector3(1, 0, 1) + Vector3(0, 0, 0.9))
	right.global_position = l.handset.global_position
	await steps(1)
	right.grip = 1.0
	await steps(3)
	check(right.item == l.handset, "you pick it up, got %s" % right.item)
	right.global_position = p.global_position + Vector3(0.1, 1.6, -0.1)
	await steps(72 * 12)
	check(l.stage == WLRadioRoom.Stage.CHOICE, "Marsh asks, stage %d" % l.stage)


func _ends(l: WLRadioRoom, seconds: int) -> void:
	for k in 72 * seconds:
		p.health = maxf(p.health, 50.0)
		await get_tree().physics_frame
		if l.stage == WLRadioRoom.Stage.OVER:
			break
	check(l.stage == WLRadioRoom.Stage.OVER and l._card != null, "the last card shows")


func test_ending_lifted_out() -> void:
	var l := await enter(&"radio_room") as WLRadioRoom
	await _to_the_choice(l)
	left.global_position = Vector3(-4.1, 1.3, -5.3)
	await steps(3)
	check(Game.flags.get(&"ending") == &"clean", "you say you are clean")
	rest()
	await stand(Vector3(4, 0, -14))
	await steps(72 * 34)
	await stand(Vector3(4, 0, -15.5))
	await _ends(l, 14)
	check(Game.flags.get(&"ending") == &"clean", "ending kept")


func test_ending_left_behind_and_wake_again() -> void:
	var l := await enter(&"radio_room") as WLRadioRoom
	await _to_the_choice(l)
	left.global_position = Vector3(-1.0, 1.3, -5.3)
	await steps(3)
	check(Game.flags.get(&"ending") == &"truth", "you tell the truth")
	rest()
	await steps(72 * 8)
	l.clock = 58.0
	await _ends(l, 10)
	await steps(72 * 3)
	left.grip = 1.0
	right.grip = 1.0
	await steps(72 * 3)
	check(main.level != l and not p.rooted, "both fists start it again")


func test_ending_stay() -> void:
	var l := await enter(&"radio_room") as WLRadioRoom
	await _to_the_choice(l)
	await steps(80)
	right.grip = 0.0
	await steps(5)
	check(l.stage == WLRadioRoom.Stage.STAY, "hanging up is an answer")
	await steps(72 * 3)
	await stand(Vector3(0, 0, 8))
	await _ends(l, 3)


func test_dying_in_the_radio_room_starts_the_call_over() -> void:
	var l := await enter(&"radio_room") as WLRadioRoom
	l.throw_breaker()
	await steps(72 * 10)
	p._down = false
	p.hurt(500.0, FAR)
	await steps(72 * 3)
	check(l.stage == WLRadioRoom.Stage.DARK and p.health > 90.0, "back to the breaker")
	l.throw_breaker()
	await steps(72 * 8)
	var awake := l.spots.filter(func(k: Dictionary) -> bool: return k.has("when") and k.enemy != null and not k.get("parked", true)).size()
	check(awake > 0, "and they come again")
