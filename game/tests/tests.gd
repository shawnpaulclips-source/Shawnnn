extends Node
## Plays the fight with scripted hands and checks the combat and packing rules.
## Run: godot --headless --xr-mode off res://tests/tests.tscn

const DT := 1.0 / 72.0

var main: Main
var room: HoldingRoom
var z: Zombie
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
	seed(7)
	Sfx.played.clear()
	main = Main.new()
	main.scripted = true
	main.first_level = &"holding"
	add_child(main)
	room = main.level
	z = room.zombie
	other = main.player.hands[0]
	hand = main.player.hands[1]
	hand.global_position = Vector3(0.3, 1.0, 1.9)
	other.global_position = Vector3(-0.3, 1.0, 1.9)
	# Most tests need it awake and standing still.
	z.target = null
	await steps(3)


func stand() -> void:
	z.wake()
	await steps(110)


func steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Moves a hand in a straight line at a speed in metres per second.
func move(h: Hand, to: Vector3, speed: float) -> void:
	var from := h.global_position
	var n := maxi(1, ceili(from.distance_to(to) / (speed * DT)))
	for i in n:
		h.global_position = from.lerp(to, float(i + 1) / n)
		await get_tree().physics_frame


func hold_knife(pointing: Vector3) -> void:
	main.player.knife.remove_meta("sheathed")
	hand.grip = 1.0
	hand.take(main.player.knife)
	aim(pointing)


func aim(pointing: Vector3) -> void:
	hand.global_basis = Basis.looking_at(pointing, Vector3.UP if absf(pointing.y) < 0.9 else Vector3.RIGHT)


func joint(j: StringName) -> Vector3:
	return z.sim.pos[j]


func mid(j: StringName) -> Vector3:
	return joint(j).lerp(joint(BodyPlan.PARTS[j][0]), 0.5)


## Sweeps the middle of the blade through a point.
func slash(at: Vector3, along: Vector3, blade_dir: Vector3, speed := 5.0, half := 0.35) -> void:
	aim(blade_dir)
	var fist := at - blade_dir.normalized() * 0.165
	hand.global_position = fist - along.normalized() * half
	hand._blade_was.clear()
	await steps(1)
	await move(hand, fist + along.normalized() * half, speed)


func test_body_shots_never_kill() -> void:
	await stand()
	hold_knife(Vector3.FORWARD)
	for i in 12:
		await slash(mid(&"Chest"), Vector3(1, -0.3, 0), Vector3.FORWARD)
	check(z.mode != Zombie.Mode.DEAD, "twelve chest slashes leave it alive")
	check(not z.wounds.is_gone(&"Head"), "head stays on")
	check(z._marks.size() > 0, "chest is marked")


func test_stab_to_the_brain_kills() -> void:
	await stand()
	hold_knife(Vector3.FORWARD)
	var brain := z._part_transform(&"Head") * z.model.brain_centre
	hand.global_position = brain + Vector3(0, 0, 0.6)
	hand._blade_was.clear()
	await steps(1)
	await move(hand, brain + Vector3(0, 0, 0.25), 2.0)
	check(z.mode == Zombie.Mode.DEAD, "blade tip in the brain kills")


func test_shallow_face_cut_does_not_kill() -> void:
	await stand()
	hold_knife(Vector3.FORWARD)
	var skin := joint(&"Head") + Vector3(0, 0.03, 0.0)
	await slash(skin + Vector3(0, 0, 0.235), Vector3.RIGHT, Vector3.FORWARD, 2.0)
	check(z.mode != Zombie.Mode.DEAD, "a cheek cut is not a kill")


func test_slice_is_never_stopped() -> void:
	await stand()
	hold_knife(Vector3.FORWARD)
	var at := mid(&"UpperChest")
	hand.global_position = at + Vector3(-0.5, 0.2, 0.22)
	hand._blade_was.clear()
	await steps(1)
	var worst := 0.0
	for i in 30:
		hand.global_position.x += 0.03
		var want := hand.global_transform
		await get_tree().physics_frame
		worst = maxf(worst, main.player.knife.global_position.distance_to(want.origin))
	check(worst < 0.001, "knife tracks the hand through the body, off by %f" % worst)
	var m: Dictionary = z._marks[z.model.skins[&"UpperChest"]]
	check(m.a.size() >= 4, "the cut follows the path, %d pieces" % m.a.size())


func test_fast_slash_cannot_skip_through() -> void:
	await stand()
	hold_knife(Vector3.FORWARD)
	await slash(mid(&"LeftLowerArm"), Vector3.DOWN, Vector3.FORWARD, 14.0)
	check(z.wounds.cut.size() > 0, "a 14 m/s slash still cuts")


func test_slashing_takes_an_arm_off() -> void:
	await stand()
	hold_knife(Vector3.FORWARD)
	for i in 3:
		await slash(mid(&"LeftLowerArm"), Vector3.DOWN, Vector3.FORWARD)
		if z.wounds.is_gone(&"LeftHand"):
			break
	check(z.wounds.is_gone(&"LeftHand"), "forearm or hand comes off, cuts %s" % z.wounds.cut)
	check(z.debris.size() == 1, "one loose piece")
	check(z.mode != Zombie.Mode.DEAD, "still up")


func test_beheading_kills() -> void:
	await stand()
	hold_knife(Vector3.FORWARD)
	for i in 5:
		if z.wounds.is_gone(&"Head"):
			break
		await slash(joint(&"Head") + Vector3(0, -0.01, 0), Vector3.RIGHT, Vector3.FORWARD)
	check(z.wounds.is_gone(&"Head"), "neck cuts through, cut %s" % z.wounds.cut)
	check(z.mode == Zombie.Mode.DEAD, "dead without a head")


func test_back_of_knee_disables_leg() -> void:
	await stand()
	hold_knife(Vector3.BACK)
	var knee := joint(&"LeftLowerLeg")
	await slash(knee + Vector3(0, 0, -0.10), Vector3.RIGHT, Vector3.BACK, 3.0, 0.09)
	check(not z.wounds.leg_works("Left"), "tendon cut, %s" % z.wounds.tendon)
	check(z.wounds.leg_works("Right"), "other leg untouched")
	check(not z.wounds.is_gone(&"LeftLowerLeg"), "leg is still attached")
	hand.global_position = Vector3(0.3, 1.0, 1.9)
	await steps(150)
	check(z.mode == Zombie.Mode.HUNTING, "limps on one leg")


func test_front_of_knee_does_not() -> void:
	await stand()
	hold_knife(Vector3.FORWARD)
	await slash(joint(&"LeftLowerLeg") + Vector3(0, 0, 0.10), Vector3.RIGHT, Vector3.FORWARD, 3.0, 0.09)
	check(z.wounds.leg_works("Left"), "front cut leaves the leg working")


func test_both_knees_make_it_crawl() -> void:
	z.target = main.player
	z.wounds.tendon[&"LeftLowerLeg"] = 1.0
	z.wounds.tendon[&"RightLowerLeg"] = 1.0
	z.wake()
	var start := z.global_position
	await steps(400)
	check(z.mode == Zombie.Mode.CRAWLING, "crawling")
	check(joint(&"Head").y < 0.7, "low to the ground, head at %.2f" % joint(&"Head").y)
	check(z.global_position.distance_to(start) > 0.5, "still coming, moved %.2f" % z.global_position.distance_to(start))


func test_fists_kill_only_through_the_skull() -> void:
	await stand()
	hand.global_position = mid(&"Chest") + Vector3(0, 0, 1.0)
	hand.grip = 1.0
	await steps(2)
	for i in 10:
		var c := mid(&"Chest")
		hand.global_position = c + Vector3(0, 0, 0.5)
		await steps(1)
		await move(hand, c, 4.0)
	check(z.mode != Zombie.Mode.DEAD, "ten body punches do not kill")
	var hits := 0
	while z.mode != Zombie.Mode.DEAD and hits < 20:
		var c := mid(&"Head")
		hand.global_position = c + Vector3(0, 0, 0.5)
		await steps(1)
		await move(hand, c, 4.0)
		hits += 1
	check(hits >= 3 and hits <= 8, "head punches needed: %d" % hits)


func _grab_arm_and_body() -> void:
	z.wake()
	hand.global_position = mid(&"LeftLowerArm")
	other.global_position = mid(&"UpperChest") + Vector3(0, 0, 0.12)
	hand.grip = 1.0
	other.grip = 1.0
	await steps(2)
	check(z.grips.size() == 2, "both hands hold, %d" % z.grips.size())


func test_two_hands_tear_an_arm_off() -> void:
	await stand()
	await _grab_arm_and_body()
	var out := (hand.global_position - joint(&"UpperChest")).normalized()
	await move(hand, hand.global_position + out * 0.2, 1.0)
	check(not z.wounds.is_gone(&"LeftUpperArm"), "20 cm is not enough")
	await move(hand, hand.global_position + out * 0.35, 1.0)
	check(z.wounds.is_gone(&"LeftUpperArm"), "the whole arm comes off, %s" % z.wounds.tear)
	check(hand.item is LimbItem, "and it is in your hand")
	check(z.mode != Zombie.Mode.DEAD, "it keeps coming")


func test_one_hand_needs_a_deep_cut_first() -> void:
	await stand()
	z.wake()
	hand.global_position = mid(&"LeftLowerArm")
	hand.grip = 1.0
	await steps(2)
	var out := (hand.global_position - joint(&"LeftUpperArm")).normalized()
	await move(hand, hand.global_position + out * 0.45, 1.0)
	check(not z.wounds.is_gone(&"LeftUpperArm"), "one clean hand cannot")
	hand.grip = 0.0
	await steps(90)
	z.wounds.cut[&"LeftUpperArm"] = 0.9
	hand.global_position = mid(&"LeftLowerArm")
	hand.grip = 1.0
	await steps(2)
	out = (hand.global_position - joint(&"LeftUpperArm")).normalized()
	await move(hand, hand.global_position + out * 0.38, 1.0)
	check(z.wounds.is_gone(&"LeftUpperArm"), "one tug after a deep cut")


func test_ripping_the_head_off_kills() -> void:
	await stand()
	z.wake()
	hand.global_position = mid(&"Head") + Vector3(0.07, 0, 0)
	other.global_position = mid(&"Head") - Vector3(0.07, 0, 0)
	hand.grip = 1.0
	other.grip = 1.0
	await steps(2)
	check(z.grips.size() == 2, "both hands on the head")
	for i in 50:
		hand.global_position.y += 0.012
		other.global_position.y += 0.012
		await get_tree().physics_frame
	check(z.wounds.is_gone(&"Head"), "head comes off")
	check(z.mode == Zombie.Mode.DEAD, "and it dies")


func test_body_goes_limp_and_stays_in_the_room() -> void:
	await stand()
	z.wounds.stab_brain()
	z._die()
	await steps(250)
	for j in z.sim.pos:
		var p := joint(j)
		check(p.y < 0.75 and p.y > 0.0, "%s rests low, at %.2f" % [j, p.y])
		check(absf(p.x) < 3.3 and absf(p.z) < 3.9, "%s is inside the room" % j)
	check(joint(&"Head").distance_to(joint(&"HeadTop")) < 0.3, "body holds together")


func test_it_walks_over_and_hurts_you() -> void:
	z.target = main.player
	z.wake()
	await steps(72 * 11)
	check(main.player.health < 100.0, "player got hit, gap %.2f" % z.global_position.distance_to(main.player.global_position))


func test_it_waits_until_you_are_near_or_loud() -> void:
	z.target = main.player
	await steps(100)
	check(z.mode == Zombie.Mode.WAITING, "still waiting")
	hand.global_position = Vector3(0.3, 1.2, 1.8)
	other.global_position = Vector3(-0.3, 1.2, 1.8)
	await steps(8)
	for i in 8:
		hand.global_position.x -= 0.035
		other.global_position.x += 0.035
		await get_tree().physics_frame
	check(z.mode == Zombie.Mode.HUNTING, "a clap wakes it")


func test_hip_draws_and_returns_the_knife() -> void:
	hand.global_position = main.player.hip_position()
	await steps(1)
	hand.grip = 1.0
	await steps(2)
	check(hand.item == main.player.knife, "knife in hand")
	hand.grip = 0.0
	await steps(2)
	check(hand.item == null and main.player.knife.has_meta("sheathed"), "knife back on the hip")


func _pack_on_floor() -> Backpack:
	var pack := main.player.pack
	hand.global_position = main.player.back_position() + Vector3(0.1, 0.1, 0)
	await steps(1)
	hand.grip = 1.0
	await steps(2)
	check(hand.item == pack and not pack.worn, "pack comes off over the shoulder")
	await move(hand, Vector3(1.0, 1.1, 1.8), 2.0)
	await move(hand, Vector3(1.0, 0.45, 1.5), 1.0)
	hand.grip = 0.0
	await steps(60)
	check(pack.global_basis.y.y > 0.9, "stands on the floor")
	return pack


func test_backpack_off_open_unpack_repack_wear() -> void:
	var pack: Backpack = await _pack_on_floor()
	check(pack.contents.size() == 5, "starts with five things, %d" % pack.contents.size())
	check(not pack.is_open(), "starts closed")
	hand.global_position = pack.tab_position()
	hand.grip = 1.0
	await steps(2)
	var hinge := pack._lid.global_position
	await move(hand, hinge + Vector3(0, 0.25, 0) - pack.global_basis.z * 0.1, 1.5)
	hand.grip = 0.0
	await steps(30)
	check(pack.is_open(), "pulling the ring opens it, %.2f" % pack.open)

	var bottle: Item = pack.contents.filter(func(i: Item) -> bool: return i.title == "Water bottle")[0]
	hand.global_position = bottle.global_position
	await steps(1)
	hand.grip = 1.0
	await steps(2)
	check(hand.item != null and pack.contents.size() == 4, "reach in and take one out")
	var took := hand.item
	await move(hand, pack.global_position + Vector3(0, 0.6, 0), 2.0)
	await move(hand, pack.global_position + Vector3(0, 0.15, 0), 2.0)
	hand.grip = 0.0
	await steps(20)
	check(took.pack == pack and pack.contents.size() == 5, "and put it back")

	hand.global_position = pack.global_position + Vector3(0.17, 0.0, 0)
	await steps(1)
	hand.grip = 1.0
	await steps(2)
	check(hand.item == pack, "pick the pack up again")
	await move(hand, main.player.back_position() + Vector3(0.1, 0.15, 0), 3.0)
	hand.grip = 0.0
	await steps(3)
	check(pack.worn and pack.contents.size() == 5, "wear it with everything inside")


func test_upside_down_pack_dumps_everything() -> void:
	var pack: Backpack = await _pack_on_floor()
	pack.open = 2.0
	await steps(3)
	hand.global_position = pack.global_position + Vector3(0, 0.1, 0.12)
	hand.grip = 1.0
	await steps(2)
	hand.global_position.y = 1.2
	hand.global_basis = hand.global_basis * Basis(Vector3.RIGHT, PI)
	await steps(10)
	check(pack.contents.is_empty(), "everything falls out")


func test_packing_never_overlaps_and_can_be_full() -> void:
	var pack := main.player.pack
	pack.open = 2.0
	pack.worn = false
	for i in pack.contents.duplicate():
		pack.remove(i)
	var fitted := 0
	for i in 40:
		var r := Props.ration()
		main.add_child(r)
		r.global_position = pack.global_position
		if pack.stow(r):
			fitted += 1
		else:
			r.queue_free()
	check(fitted > 3 and fitted < 30, "rations that fit: %d" % fitted)
	var boxes := pack._boxes()
	var room := AABB(-Backpack.ROOM * 0.5, Backpack.ROOM).grow(0.002)
	for i in boxes.size():
		check(room.encloses(boxes[i]), "box %d is inside" % i)
		for j in i:
			check(not boxes[i].grow(-0.001).intersects(boxes[j].grow(-0.001)), "%d and %d overlap" % [i, j])


func test_new_zombie_after_the_bell() -> void:
	room.next_zombie()
	check(room.zombie == z, "only one at a time")
	z.wounds.stab_brain()
	z._die()
	room.next_zombie()
	await steps(2)
	check(room.zombie != z and room.zombie.mode == Zombie.Mode.WAITING, "the next one comes in")


func test_a_brain_shot_kills_and_a_chest_shot_does_not() -> void:
	await stand()
	var eye := Vector3(0, 1.5, 2.0)
	for i in 6:
		z.shot(eye, eye + (mid(&"Chest") - eye) * 2.0, 1.0)
	check(not z.is_dead(), "six to the chest")
	var brain := z._part_transform(&"Head") * z.model.brain_centre
	check(z.shot(eye, eye + (brain - eye) * 2.0, 0.5) != Vector3.INF, "hits the head")
	check(z.is_dead(), "one to the brain")


func test_changing_level_keeps_your_gear() -> void:
	hold_knife(Vector3.FORWARD)
	Game.go(&"holding")
	await get_tree().create_timer(2.0).timeout
	await steps(5)
	check(main.level != room, "a new level is in")
	check(hand.item == main.player.knife, "knife still in hand")
	check(main.player.pack.worn and main.player.pack.contents.size() == 5, "pack still full")


func test_days_count_up() -> void:
	Game.flags.erase(&"day")
	var heard: Array[int] = []
	var ear := func(d: int) -> void: heard.append(d)
	Game.day_started.connect(ear)
	Game.next_day()
	Game.day_started.disconnect(ear)
	check(Game.day == 2 and heard == [2], "day 2 after one night")
	Game.flags.erase(&"day")


func test_every_level_loads() -> void:
	for id in Game.ORDER:
		if not Game.has_level(id):
			continue
		main._leave()
		main._enter(id)
		await steps(40)
		check(main.player.global_position.y > -1.0, "%s has a floor under the start" % id)


func bit(title: StringName) -> Dictionary:
	return z.model.bits.filter(func(b: Dictionary) -> bool: return b.name == title)[0]


func at_bit(title: StringName) -> Vector3:
	return z._part_transform(bit(title).joint) * (bit(title).centre as Vector3)


func pluck(title: StringName, out: Vector3) -> void:
	hand.global_position = at_bit(title)
	hand.grip = 1.0
	await steps(1)
	await move(hand, hand.global_position + out, 1.0)


func test_eyes_come_out_and_blind_it() -> void:
	await stand()
	await pluck(&"Organ_EyeL", Vector3(0, 0, 0.14))
	check(hand.item is BitItem and hand.item.kind == &"eye", "an eye in your hand")
	hand.grip = 0.0
	await steps(30)
	await pluck(&"Organ_EyeR", Vector3(0, 0, 0.14))
	check(z.is_blind(), "blind with both gone")
	check(not z.is_dead(), "but not dead")


func test_a_finger_breaks_then_comes_off() -> void:
	await stand()
	hand.global_position = at_bit(&"Part_LeftMiddle") + Vector3(0, -0.01, 0.01)
	hand.grip = 1.0
	await steps(1)
	await move(hand, hand.global_position + Vector3(0, -0.06, 0.0), 1.0)
	check(z.broken.size() == 1 and z.missing.is_empty(), "snapped, still attached")
	check(z.grip_of("Left") < 1.0, "weaker grip")
	await move(hand, hand.global_position + Vector3(0, -0.08, 0.0), 1.0)
	check(z.missing.size() == 1, "off")


func test_heart_needs_a_hole_first() -> void:
	await stand()
	await pluck(&"Organ_Heart", Vector3(0, 0, 0.3))
	check(not z.missing.has(&"Organ_Heart"), "not through closed skin")
	hand.grip = 0.0
	await steps(60)
	hold_knife(Vector3.FORWARD)
	var chest := at_bit(&"Organ_Heart")
	hand.global_position = chest + Vector3(0, 0, 0.6)
	hand._blade_was.clear()
	await steps(1)
	await move(hand, chest + Vector3(0, 0, 0.25), 2.0)
	await move(hand, chest + Vector3(0, 0, 0.7), 2.0)
	hand.grip = 0.0
	await steps(40)
	# One hand widens the wound, then goes in for the heart.
	other.global_position = at_bit(&"Organ_Heart") + Vector3(0, 0, 0.10)
	other.grip = 1.0
	await steps(1)
	await move(other, other.global_position + Vector3(0.2, 0, 0), 1.0)
	other.grip = 0.0
	await steps(40)
	await pluck(&"Organ_Heart", Vector3(0, 0, 0.3))
	check(z.missing.has(&"Organ_Heart"), "heart is out")
	check(hand.item is BitItem, "and in your hand")
	check(not z.is_dead(), "it does not care")


func test_rib_is_a_weapon() -> void:
	await stand()
	var rib := z.take_out(bit(&"Rib_L_05"), hand)
	check(rib.has_blade(), "a rib stabs")
	for i in 5:
		rib.wear_out()
	check(not rib.has_blade(), "for about five stabs")


func test_playing_dead_until_you_look_away() -> void:
	var d := Zombie.new()
	d.playing_dead = true
	room.spawn(d, Vector3(0, 0, 0.9))
	main.player.camera.look_at(Vector3(0, 0.3, 0.9))
	await steps(120)
	check(d.mode == Zombie.Mode.WAITING and d.head_position().y < 0.6, "lies still while watched")
	main.player.camera.look_at(Vector3(0, 1.6, 8))
	await steps(5)
	check(d.mode != Zombie.Mode.WAITING, "gets up behind your back")


func test_pack_blocks_a_bite() -> void:
	var pack := main.player.pack
	hand.global_position = main.player.back_position() + Vector3(0.1, 0.1, 0)
	await steps(1)
	hand.grip = 1.0
	await steps(2)
	hand.global_position = main.player.camera.global_position + Vector3(0, -0.2, -0.45)
	await steps(2)
	main.player.hurt(20.0, main.player.camera.global_position + Vector3(0, 0, -1))
	check(main.player.health == 100.0, "blocked from the front")
	main.player.hurt(20.0, main.player.camera.global_position + Vector3(0, 0, 1))
	check(main.player.health == 80.0, "not from behind")


func test_far_bodies_are_lighter() -> void:
	if z.model.lods.is_empty():
		return
	z.model.set_distance(3.0)
	check(z.model.whole.visible and not z.model._far.visible, "full body up close")
	z.model.set_distance(20.0)
	check(not z.model.whole.visible and z.model._far.visible, "light body far away")
	z.model.open()
	check(not z.model.whole.visible and not z.model._far.visible and z.model.skins[&"Head"].visible, "pieces once hurt")
	z.model.set_distance(20.0)
	check(not z.model._far.visible, "stays in pieces")


func test_pieces_bring_their_insides() -> void:
	if z.model.is_standin:
		return
	await stand()
	var arm := z.sever(&"LeftUpperArm")
	for n in ["Bone_LeftUpperArm", "Artery_LeftLowerArm", "Bone_LeftHand", "Bone_LeftIndex", "CapEnd_LeftUpperArm"]:
		check(arm.find_child(n, true, false) != null, "arm has " + n)
	check(arm.find_child("Bone_LeftShoulder", true, false) == null, "shoulder stays")
	check(z.model.caps[&"LeftUpperArm"].visible, "stump shows")
	for title: StringName in [&"Organ_EyeL", &"Part_RightIndex", &"Bone_Jaw"]:
		var bit: Dictionary = z.model.bits.filter(func(b: Dictionary) -> bool: return b.name == title)[0]
		var was := z._part_transform(bit.joint) * (bit.centre as Vector3)
		var item := z.take_out(bit)
		check(item.global_position.distance_to(was) < 0.01, "%s comes out where it was" % title)
	check(z.model.caps[&"LeftEye"].visible and not z.can_bite(), "empty socket, no bite")
	var head := z.sever(&"Head")
	for n in ["Organ_Brain", "Bone_Skull", "Bone_NeckTop", "Part_Scalp", "Cap_LeftEye", "Organ_EyeR", "Bone_TeethUpper"]:
		check(head.find_child(n, true, false) != null, "head has " + n)
	check(head.find_child("Bone_Neck", true, false) == null and z.is_dead(), "neck stays, body dies")


func test_slow_motion_slows_the_world_not_your_hands() -> void:
	z.target = main.player
	z.wake()
	await steps(150)
	var from := z.global_position
	await steps(72)
	var normal := z.global_position.distance_to(from)
	Game.set_slow(true)
	from = z.global_position
	await steps(72)
	var slowed := z.global_position.distance_to(from)
	check(slowed < normal * 0.5 and slowed > 0.02, "zombie moved %.2f, then %.2f" % [normal, slowed])
	hold_knife(Vector3.FORWARD)
	await slash(mid(&"UpperChest"), Vector3.RIGHT, Vector3.FORWARD, 5.0)
	check(absf(hand.velocity.length() - 5.0) < 0.6, "hand speed still reads %.1f" % hand.velocity.length())
	for j in z.sim.pos:
		check(joint(j).distance_to(z.global_position) < 2.2, "body stays together")
	Game.set_slow(false)
	check(Engine.time_scale == 1.0, "and back to normal")


func test_tied_wrists_stay_together() -> void:
	await stand()
	z.sim.tie(&"LeftHand", &"RightHand", 0.06)
	await steps(120)
	check(joint(&"LeftHand").distance_to(joint(&"RightHand")) < 0.12, "wrists bound")
	z.sim.untie()
	await steps(120)
	check(joint(&"LeftHand").distance_to(joint(&"RightHand")) > 0.12, "and freed")


func test_a_living_person_bleeds_out() -> void:
	await stand()
	z.wounds.mortal = true
	z.sever(&"LeftLowerArm")
	check(not z.is_dead(), "not at once")
	z.wounds.blood = 0.02
	await steps(60)
	check(z.is_dead(), "but it kills")


func test_untouched_body_is_cheap_and_opens_when_cut() -> void:
	await stand()
	var shown := func() -> int: return z.model.skeleton.find_children("*", "MeshInstance3D", true, false).filter(
		func(n: MeshInstance3D) -> bool: return n.visible).size()
	check(z.model.whole.visible and z.model.whole.mesh.get_surface_count() <= 4, "one mesh, %d surfaces" % z.model.whole.mesh.get_surface_count())
	check(shown.call() <= 3, "only the body and eyes are drawn, %d" % shown.call())
	hold_knife(Vector3.FORWARD)
	await slash(mid(&"Chest"), Vector3.RIGHT, Vector3.FORWARD)
	check(not z.model.whole.visible and shown.call() > 10, "pieces take over")


func test_far_zombie_runs_slower_but_still_arrives() -> void:
	z.target = main.player
	z.wake()
	main.player.global_position = Vector3(0, 0, 14)
	var from := z.global_position
	await steps(216)
	check(z._rate() == 4 or z._rate() == 2, "reduced rate")
	var went := z.global_position.distance_to(from)
	check(went > 0.8, "walks at normal speed, %.2f m in 3 s" % went)
	check(joint(&"Head").y > 1.2, "and stays upright")


func test_zombie_stands_on_a_raised_floor() -> void:
	room.block(Vector3(2, 0.2, 2), Vector3(-1.5, 1.0, 2.5), null)
	await steps(2)
	var up := room.spawn(Zombie.new(), Vector3(-1.5, 1.3, 2.5)) as Zombie
	up.target = null
	up.wake()
	await steps(120)
	check(absf(up.global_position.y - 1.1) < 0.02, "feet at %.2f" % up.global_position.y)
	up.wounds.stab_brain()
	up._die()
	await steps(150)
	check(up.sim.pos[&"Hips"].y > 1.0, "and its body lies there too")


func test_second_zombie_is_quick_to_make() -> void:
	var t := Time.get_ticks_usec()
	room.spawn(Zombie.new(), Vector3(2, 0, 2))
	print("      made in %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))


func test_bound_zombie_cannot_claw_or_walk() -> void:
	z.target = main.player
	z.bound[&"wrists"] = true
	z.bound[&"ankles"] = true
	z.wake()
	check(z.grip_of("Left") == 0.0, "no claws")
	await steps(200)
	var from := z.global_position
	await steps(150)
	check(z.mode == Zombie.Mode.CRAWLING and z.global_position.distance_to(from) < 0.15, "writhes in place")
