extends "res://tests/tests.gd"
## Holds someone up, disarms them, ties them and gives them work, with scripted
## hands. Run: godot --headless --xr-mode off --fixed-fps 72 res://survivor/tests.tscn

var who: Survivor
var gun: Item


func _ready() -> void:
	var only := OS.get_environment("ONLY")
	# PART=0/4 runs a quarter of them, so four copies can share the work.
	var part := (OS.get_environment("PART") + "/").split("/")
	var count := 0
	for m in get_method_list():
		if m.name.begins_with("human_") and (only == "" or m.name.contains(only)):
			count += 1
			if part.size() > 2 and count % int(part[1]) != int(part[0]):
				continue
			Game.flags.clear()
			Survivor._picked_clean.clear()
			await _fresh()
			main.player.place(Transform3D(Basis.IDENTITY, Vector3(0, 0, 2.2)))
			var before := _bad
			await call(m.name)
			_ran += 1
			print("%s  %s" % ["ok  " if _bad == before else "FAIL", m.name])
			Game.set_slow(false)
			main.queue_free()
			await get_tree().process_frame
	print("%d tests, %d failed checks" % [_ran, _bad])
	get_tree().quit(1 if _bad > 0 or _ran == 0 else 0)


## The room with the survivor in it instead of the zombie.
func meet(is_armed: int, at := Vector3(0, 0, -0.6), yaw := 0.0, temper := Survivor.Temper.LONER) -> void:
	z.queue_free()
	room.zombie = null
	who = Survivor.new()
	who.armed = is_armed
	who.temper = temper
	who.id = &"someone"
	room.spawn(who, at, yaw)
	z = who
	await steps(4)


func draw_gun() -> void:
	gun = StandinPistol.new()
	room.add_child(gun)
	hand.grip = 1.0
	hand.take(gun)
	lower()


func aim_at(p: Vector3) -> void:
	hand.global_position = Vector3(0.2, 1.35, 1.8)
	# The stand-in's barrel leaves the fist along its knuckles.
	var local := (gun.hold as Transform3D).basis * Vector3.FORWARD
	hand.global_basis = Basis(Quaternion(local.normalized(), (p - hand.global_position).normalized()))


func lower() -> void:
	hand.global_position = Vector3(0.3, 0.9, 2.0)
	hand.global_basis = Basis(Quaternion(((gun.hold as Transform3D).basis * Vector3.FORWARD).normalized(), Vector3(0.9, -0.4, 0.3).normalized()))


func hands_are_up() -> bool:
	return joint(&"LeftHand").y > joint(&"Neck").y and joint(&"RightHand").y > joint(&"Neck").y


## Gives up, then a bar goes on with the trigger.
func capture(zone: StringName = &"wrists") -> MetalBar:
	who.give_up()
	var bar := MetalBar.new()
	room.add_child(bar)
	bar.global_transform = hand.global_transform
	hand.grip = 1.0
	hand.take(bar)
	await press(bar, zone)
	return bar


func press(bar: MetalBar, zone: StringName) -> void:
	hand.trigger = 0.0
	for i in 60:
		_at_spot(zone)
		await get_tree().physics_frame
	hand.trigger = 1.0
	for i in 130:
		if bar.is_wrapped():
			break
		_at_spot(zone)
		await get_tree().physics_frame
	hand.trigger = 0.0
	hand.grip = 0.0
	await steps(50)


func _at_spot(zone: StringName) -> void:
	var line := MetalBar.line_of(z, zone)
	hand.global_basis = Basis(Vector3.UP, PI / 2)
	if line.is_empty():
		hand.global_position = joint(&"Chest") + Vector3(0, 0, 0.5)
	else:
		hand.global_position = line[0].lerp(line[1], 0.5) + Vector3(0, 0, 0.17 if zone == &"torso" else 0.05)


func human_freezes_at_gunpoint() -> void:
	await meet(0)
	await draw_gun()
	aim_at(joint(&"UpperChest"))
	await steps(70)
	check(who.mood == Survivor.Mood.YIELD, "gives up")
	check(hands_are_up(), "both hands above the neck, %.2f and %.2f" % [joint(&"LeftHand").y, joint(&"RightHand").y])
	check(who.saying == &"S02", "and says so")
	var at := who.global_position
	await steps(200)
	check(who.global_position.distance_to(at) < 0.1, "stands still, moved %.2f" % who.global_position.distance_to(at))
	lower()
	await steps(150)
	check(who.mood == Survivor.Mood.YIELD, "hands stay up two seconds after you look away")
	await steps(110)
	check(who.mood == Survivor.Mood.RUN, "then they run")


func human_unarmed_gives_up_to_a_blade() -> void:
	await meet(0)
	hold_knife(Vector3(0, -0.1, -1))
	hand.global_position = Vector3(0, 1.45, 1.1)
	aim(joint(&"UpperChest") - hand.global_position)
	await steps(40)
	check(who.mood == Survivor.Mood.YIELD, "a raised knife is enough")


func human_armed_shoots_when_you_draw() -> void:
	await meet(1)
	await steps(60)
	check(who.mood == Survivor.Mood.GUARD, "holds you off")
	check(who.gun != null, "with a gun")
	await draw_gun()
	aim_at(joint(&"UpperChest"))
	await steps(72 * 5)
	check(who.rounds < 7, "shoots back")
	check(main.player.health < 100.0, "and can hit you")


func human_caught_from_behind_gives_up_armed() -> void:
	await meet(1, Vector3(0, 0, -1.5), PI)
	await draw_gun()
	aim_at(joint(&"UpperChest"))
	await steps(60)
	check(who.mood == Survivor.Mood.YIELD, "freezes, gun and all")
	check(who.gun != null and hands_are_up(), "gun in a raised hand")


func human_gun_can_be_taken_out_of_their_hand() -> void:
	await meet(1, Vector3(0, 0, -0.6), PI)
	who.give_up()
	await steps(60)
	var theirs := who.gun
	hand.global_position = theirs.global_position
	await steps(1)
	hand.grip = 1.0
	await steps(3)
	check(hand.item == theirs, "it is in your hand now")
	check(who.gun == null and not who.is_armed(), "they have nothing")
	check(theirs.get_parent() == room, "it no longer belongs to them")
	gun = theirs
	aim_at(joint(&"UpperChest"))
	await steps(40)
	check(who.mood == Survivor.Mood.YIELD and hands_are_up(), "held up with their own gun")


func human_hands_up_keeps_them_from_shooting() -> void:
	await meet(1)
	hand.global_position = Vector3(0.3, 1.9, 1.9)
	other.global_position = Vector3(-0.3, 1.9, 1.9)
	await steps(72 * 7)
	check(who.mood == Survivor.Mood.GUARD and who.rounds == 7, "does not shoot someone with their hands up")


func human_runs_out_of_bullets() -> void:
	await meet(1)
	await steps(60)
	who.rounds = 0
	who._angry = 5.0
	await steps(110)
	check(who.gun == null, "throws the empty gun away")
	check(who.mood != Survivor.Mood.GUARD, "stops fighting")


func human_bar_bends_around_wrists() -> void:
	await meet(0)
	var bar := await capture()
	check(bar.is_wrapped() and bar.zone == &"wrists", "closed around the wrists, bend %.2f" % bar.bend)
	check(who.bound.has(&"wrists") and who.mood == Survivor.Mood.CAPTIVE, "a captive")
	check(hand.item == null, "your hand is free")
	var gap := joint(&"LeftHand").distance_to(joint(&"RightHand"))
	check(gap < 0.11, "wrists held together, %.3f" % gap)
	check(bar.global_position.distance_to(joint(&"LeftHand")) < 0.15, "bar stays on them")


func human_bar_bends_by_pushing_the_ends_together() -> void:
	await meet(0)
	who.give_up()
	var bar := MetalBar.new()
	room.add_child(bar)
	hand.grip = 1.0
	hand.take(bar)
	# Hold it near one end, 0.35 m from the middle.
	bar._grip = Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.35))
	hand.global_basis = Basis(Vector3.UP, PI / 2)
	for i in 70:
		var at := joint(&"LeftHand").lerp(joint(&"RightHand"), 0.5) + Vector3(0, 0, 0.05)
		hand.global_position = at + Vector3(0.35, 0, 0)
		other.global_position = at - Vector3(0.35, 0, 0)
		if i == 60:
			other.grip = 1.0
		await get_tree().physics_frame
	check(bar.bend == 0.0, "nothing bends while the hands stay apart")
	for i in 60:
		var at := joint(&"LeftHand").lerp(joint(&"RightHand"), 0.5) + Vector3(0, 0, 0.05)
		var half := lerpf(0.35, 0.12, i / 59.0)
		hand.global_position = at + Vector3(half, 0, -0.05 * i / 59.0)
		other.global_position = at - Vector3(half, 0, 0.05 * i / 59.0)
		await get_tree().physics_frame
		if i == 20:
			check(bar.bend > 0.1 and bar.bend < 0.95, "half way round, %.2f" % bar.bend)
	check(bar.is_wrapped(), "closed, bend %.2f" % bar.bend)


func human_free_person_cannot_be_wrapped() -> void:
	await meet(0)
	who.mood = Survivor.Mood.ROAM
	check(who.resists_bar(), "nobody stands still for it unless they gave up")


func human_ankles_bound_cannot_walk() -> void:
	await meet(0)
	await capture()
	var second := await capture(&"ankles")
	check(second.zone == &"ankles", "second bar is round the ankles, %s" % second.zone)
	var at := who.global_position
	main.player.place(Transform3D(Basis.IDENTITY, Vector3(0, 0, 3.0)))
	await steps(150)
	check(who.global_position.distance_to(at) < 0.3, "stays put, moved %.2f" % who.global_position.distance_to(at))
	check(joint(&"Hips").y < 0.75, "on their knees, hips at %.2f" % joint(&"Hips").y)


func human_captive_follows_and_waits() -> void:
	await meet(0, Vector3(0, 0, -2.5))
	await capture()
	hand.global_position = Vector3(0.3, 0.9, 1.9)
	await steps(200)
	var far := who.global_position.distance_to(main.player.global_position)
	check(far < 2.0 and far > 0.6, "walks up behind you, %.2f m" % far)
	who.give_order(&"stay")
	var at := who.global_position
	main.player.place(Transform3D(Basis.IDENTITY, Vector3(1.0, 0, -2.6)))
	await steps(150)
	check(who.global_position.distance_to(at) < 0.3, "waits when told to")


func human_reads_hand_signals() -> void:
	await meet(0, Vector3(0, 0, -0.6))
	await capture()
	hand.item = null
	main.player.rooted = true
	await steps(60)
	var chest := joint(&"UpperChest")
	# Right palm faces -X of the hand.
	hand.global_position = main.player.camera.global_position + Vector3(0.1, -0.2, -0.5)
	var to := (chest - hand.global_position).normalized()
	var side := -to
	var down := (Vector3.DOWN - side * Vector3.DOWN.dot(side)).normalized()
	hand.global_basis = Basis(side, down, side.cross(down))
	await steps(70)
	check(who.order == &"stay", "flat palm means stay, got %s" % who.order)
	await steps(100)
	hand.global_basis = Basis(Quaternion(Vector3.LEFT, Vector3(0, 0.3, 1).normalized()))
	for i in 3:
		await move(hand, main.player.camera.global_position + Vector3(0.1, -0.3, -0.65), 1.2)
		await move(hand, main.player.camera.global_position + Vector3(0.1, -0.25, -0.34), 1.2)
	check(who.order == &"follow", "scooping means follow, got %s" % who.order)
	var thing := Props.ration()
	room.add_child(thing)
	thing.global_position = Vector3(1.0, 0.05, -1.5)
	await steps(100)
	hand.grip = 1.0
	for i in 70:
		hand.global_position = main.player.camera.global_position + Vector3(0.1, -0.2, -0.5)
		hand.global_basis = Basis(Quaternion(Vector3.DOWN, (thing.global_position - hand.global_position).normalized()))
		await get_tree().physics_frame
		if who.order == &"fetch":
			break
	check(who.order == &"fetch" and who._task_item == thing, "pointing at a thing means fetch, got %s" % who.order)


func human_fetches_and_hands_it_over() -> void:
	await meet(0)
	await capture()
	hand.global_position = Vector3(0.3, 0.9, 2.2)
	var thing := Props.bandage()
	room.add_child(thing)
	thing.global_position = Vector3(-1.2, 0.05, -2.0)
	await steps(20)
	who.give_order(&"fetch", thing.global_position, thing)
	for i in 72 * 9:
		await get_tree().physics_frame
		if who.carried == thing and who.global_position.distance_to(main.player.global_position) < 1.2:
			break
	check(who.carried == thing, "brings it")
	await steps(30)
	hand.global_position = thing.global_position
	await steps(1)
	hand.grip = 1.0
	await steps(3)
	check(hand.item == thing and who.carried == null, "you take it from their hands")


func human_carries_and_gives_back_from_the_sack() -> void:
	await meet(0)
	await capture()
	await steps(20)
	var can := Props.bottle()
	can.remove_from_group("food")
	room.add_child(can)
	can.global_transform = hand.global_transform
	hand.grip = 1.0
	hand.take(can)
	for i in 20:
		hand.global_position = who.hands_position() + Vector3(0, 0.05, 0.1)
		await get_tree().physics_frame
	hand.grip = 0.0
	await steps(5)
	check(who.carried == can, "takes what you hand over")
	hand.global_position = Vector3(0.6, 0.9, 2.2)
	await steps(72 * 5)
	check(who.sack.has(can) and not can.visible, "puts it in the sack")
	# Ease in behind them: a hand that jumps there lands as a punch.
	await move(hand, who._bag.global_position - who.global_basis.z * 0.5 + Vector3(0.5, 0, 0), 1.0)
	for i in 60:
		hand.global_position = hand.global_position.lerp(who._bag.global_position, 0.08)
		await get_tree().physics_frame
	hand.grip = 1.0
	await steps(3)
	check(hand.item == can and can.visible, "comes back out when you reach in")


func human_searches_and_comes_back() -> void:
	await meet(0)
	await capture()
	hand.global_position = Vector3(0.3, 0.9, 2.2)
	for m in get_tree().get_nodes_in_group("items"):
		if m is Item and m.title == "Magazine":
			m.queue_free()
	await steps(3)
	who.give_order(&"search", Vector3(-1.5, 0, -2.0))
	for i in 72 * 25:
		await get_tree().physics_frame
		if who.order == &"follow":
			break
	check(who.order == &"follow" and who.saying in [&"S09", &"S21"], "comes back and reports, %s" % who.saying)
	check(Survivor._picked_clean.size() == 1, "that place is done")


func human_feeding_builds_trust_and_freedom_makes_a_partner() -> void:
	await meet(0)
	var bar := await capture()
	for i in 3:
		who.receive(Props.ration())
	check(who.trust >= 0.3, "trusts you more, %.2f" % who.trust)
	hand.global_position = bar.global_position
	hand.grip = 1.0
	hand.trigger = 1.0
	for i in 110:
		if not bar.is_wrapped():
			break
		hand.global_position = bar.global_position - bar.global_basis.x * 0.05
		await get_tree().physics_frame
	hand.trigger = 0.0
	check(not bar.is_wrapped() and who.bound.is_empty(), "pried off")
	check(not who.sim.is_tied(), "wrists are free")
	check(who.mood == Survivor.Mood.PARTNER, "stays with you by choice, trust %.2f" % who.trust)


func human_scared_captive_slips_away() -> void:
	await meet(0)
	await capture()
	main.player.global_position = Vector3(0, 0, 40)
	who._alone = 44.5
	await steps(120)
	check(who.mood == Survivor.Mood.RUN or who._said.has(&"S12"), "runs when left alone too long")


func human_bar_stops_a_zombie_clawing() -> void:
	await stand()
	var bar := MetalBar.new()
	room.add_child(bar)
	bar.global_transform = hand.global_transform
	hand.grip = 1.0
	hand.take(bar)
	await press(bar, &"wrists")
	check(bar.is_wrapped(), "wraps a zombie, bend %.2f" % bar.bend)
	check(z.grip_of("Left") == 0.0 and z.grip_of("Right") == 0.0, "it cannot claw")
	bar._strain = MetalBar.ZOMBIE_SECONDS - 0.1
	await steps(20)
	check(not bar.is_wrapped() and not z.sim.is_tied(), "it works the bar open in the end")


func human_bar_around_a_post_holds_the_body_there() -> void:
	await meet(0)
	room.block(Vector3(0.06, 2.0, 0.06), who.global_position + Vector3(0, 1.0, -0.24), room._bell_mat)
	who.give_up()
	await steps(20)
	var bar := MetalBar.new()
	room.add_child(bar)
	bar.wrap_on(who, &"torso")
	await steps(10)
	check(bar._post != null, "found the post")
	var at := joint(&"Chest")
	main.player.place(Transform3D(Basis.IDENTITY, Vector3(1.5, 0, 3.2)))
	await steps(200)
	check(joint(&"Chest").distance_to(at) < 0.3, "cannot leave it, moved %.2f" % joint(&"Chest").distance_to(at))
	bar.unwrap()
	check(who.grips.is_empty(), "and is let go")


func human_bleeds_to_death_and_drops_everything() -> void:
	await meet(1, Vector3(0, 0, -0.6), PI)
	var theirs := who.gun
	who.sack.append(null)
	who.sack.clear()
	who.wounds.blood = 0.01
	who.shot(Vector3(0, 1.3, 2), joint(&"Chest") + Vector3(0, 0, -1), 1.0)
	await steps(20)
	check(who.is_dead(), "a chest shot kills a living person")
	check(who.gun == null and is_instance_valid(theirs) and theirs.get_parent() == room, "gun on the floor")
	check(Survivor.state_of(&"someone") == &"dead", "remembered")


func human_the_dead_go_for_them_too() -> void:
	var dead := z
	dead.wake()
	who = Survivor.new()
	who.armed = 0
	who.temper = Survivor.Temper.LONER
	room.spawn(who, dead.global_position + Vector3(0.9, 0, 0.3), 0.0)
	dead.target = main.player
	await steps(50)
	check(dead.target == who, "the nearer living person is hunted")
	who.hurt(20.0, dead.global_position)
	check(who.wounds.blood < 1.0, "and can be hurt")
	z = dead


func human_bitten_turns_with_the_bar_still_on() -> void:
	await meet(0)
	var bar := await capture()
	who.infected = 0.05
	await steps(20)
	check(bar.is_wrapped() and not bar.body is Survivor, "the bar is on what got up")
	check(bar.body.mode != Zombie.Mode.DEAD and bar.body.bound.has(&"wrists"), "and it is tied")


func human_follows_you_to_the_next_level() -> void:
	await meet(0)
	var bar := await capture()
	await steps(120)
	var can := Props.bottle()
	room.add_child(can)
	who._stow(can)
	main._leave()
	main._enter(&"holding")
	await steps(20)
	check(is_instance_valid(who) and who.get_parent() == main.level, "came along")
	check(who.global_position.distance_to(main.player.global_position) < 2.5, "is beside you")
	check(is_instance_valid(bar) and bar.is_wrapped(), "still tied")
	check(who.sack.size() == 1 and is_instance_valid(can), "still carrying your things")
	check(joint(&"Head").y > 1.2, "still standing")
	var twin := Survivor.new()
	twin.id = &"someone"
	main.level.add_child(twin)
	await steps(3)
	check(not is_instance_valid(twin), "the same person is never in two places")
	var stranger := Survivor.new()
	stranger.id = &"someone_else"
	main.level.add_child(stranger)
	await steps(3)
	check(is_instance_valid(stranger), "but there can be others")


func human_violent_one_charges_and_stabs() -> void:
	await meet(0, Vector3(0, 0, -2.0), 0.0, Survivor.Temper.VIOLENT)
	check(who.blade_item is Knife, "brings a knife")
	await steps(72 * 5)
	check(main.player.health < 100.0, "gets to you and uses it, %s at %.1f m" % [Survivor.Mood.keys()[who.mood], who.global_position.distance_to(main.player.global_position)])


func human_violent_one_fakes_giving_up() -> void:
	await meet(0, Vector3(0, 0, -2.4), 0.0, Survivor.Temper.VIOLENT)
	await draw_gun()
	aim_at(joint(&"UpperChest"))
	await steps(30)
	check(who.mood == Survivor.Mood.YIELD, "a gun from far off stops them, %s" % Survivor.Mood.keys()[who.mood])
	lower()
	main.player.place(Transform3D(Basis.IDENTITY, who.global_position + Vector3(0, 0, 1.1)))
	await steps(10)
	check(who.mood == Survivor.Mood.CHARGE, "until you walk up without aiming")


func human_sour_one_talks_and_drags_their_feet() -> void:
	await meet(0, Vector3(0, 0, -1.0), 0.0, Survivor.Temper.SOUR)
	await steps(80)
	check(who.saying in [&"S34", &"S35", &"S36", &"S37"], "makes a remark, %s" % who.saying)
	check(who.mood == Survivor.Mood.ROAM, "does not run or fight")
	who.give_up()
	who.tied(&"wrists")
	who.bound[&"wrists"] = true
	who.give_order(&"search", Vector3(-1, 0, -2))
	check(who.order == &"follow", "not yet")
	await steps(72 * 4)
	check(who.order == &"search", "in their own time")


func human_friendly_one_comes_over_with_a_gift() -> void:
	await meet(0, Vector3(0, 0, -2.5), 0.0, Survivor.Temper.FRIENDLY)
	for i in 72 * 7:
		await get_tree().physics_frame
		if who.carried:
			break
	check(who.mood == Survivor.Mood.PARTNER, "joins you")
	check(who.carried != null and who.carried.is_in_group("food"), "holds something out")
	check(Survivor.state_of(&"someone") == &"partner", "remembered as a partner")


func human_trickster_robs_you_when_you_look_away() -> void:
	await meet(0, Vector3(0, 0, 1.0), 0.0, Survivor.Temper.TRICKSTER)
	await steps(72 * 11)
	check(who.mood == Survivor.Mood.PARTNER, "plays along")
	who._scheme = Survivor.PATIENCE
	await steps(20)
	check(main.player.pack.contents.size() == 5, "not while you watch")
	who._scheme = Survivor.PATIENCE
	main.player.origin.rotate_y(PI)
	await steps(10)
	check(main.player.pack.contents.size() == 3, "two things gone, %d left" % main.player.pack.contents.size())
	check(who.mood == Survivor.Mood.RUN, "and they are off, %s" % Survivor.Mood.keys()[who.mood])
	var loot := who.sack.duplicate()
	who.wounds.stab_brain()
	who._die()
	check(loot.size() >= 2 and who.sack.is_empty() and loot[-1].visible and loot[-1].is_in_group("items"), "drops it when killed")


func human_threatened_friend_stops_being_one() -> void:
	await meet(0, Vector3(0, 0, -0.2), 0.0, Survivor.Temper.FRIENDLY)
	await steps(72 * 2)
	await draw_gun()
	for i in 72 * 5:
		aim_at(joint(&"UpperChest"))
		await get_tree().physics_frame
	check(who.mood == Survivor.Mood.YIELD, "gives up instead, %s" % Survivor.Mood.keys()[who.mood])


func human_knocked_out_then_wakes_up_tied() -> void:
	await meet(0)
	who.give_up()
	await steps(30)
	for i in 4:
		if who.is_out():
			break
		hand.grip = 1.0
		who.give_up()
		await move(hand, mid(&"Head") + Vector3(0, 0, 0.5), 1.3)
		await move(hand, mid(&"Head") + Vector3(0, 0, 0.06), 5.0)
	check(who.is_out() and not who.is_dead(), "out cold, not dead, skull %.2f" % who.wounds.skull)
	await steps(150)
	check(joint(&"Head").y < 0.6, "lying down, head at %.2f" % joint(&"Head").y)
	check(not who.resists_bar(), "can be tied while out")
	var bar := MetalBar.new()
	room.add_child(bar)
	bar.wrap_on(who, &"wrists")
	check(who.mood == Survivor.Mood.CAPTIVE, "a captive without a word")
	who._out_left = 0.05
	await steps(200)
	check(not who.is_out() and joint(&"Head").y > 1.1, "comes round and gets up, head at %.2f" % joint(&"Head").y)
	check(who._said.has(&"S29"), "and finds the bar")


func human_out_cold_gets_eaten() -> void:
	var dead := z
	dead.wake()
	who = Survivor.new()
	who.armed = 0
	who.temper = Survivor.Temper.LONER
	room.spawn(who, dead.global_position + Vector3(0.9, 0, 0.3), 0.0)
	dead.target = who
	await steps(3)
	who.go_out(60.0)
	var by: Array = []
	who.eaten.connect(func(e: Zombie) -> void: by.append(e))
	for i in 72 * 25:
		await get_tree().physics_frame
		if who.is_dead():
			break
	check(by.size() > 0 and by[0] == dead, "the zombie eats them")
	check(who._marks.size() > 0, "bites show")
	check(who.is_dead(), "and it kills them, blood %.2f after %d bites" % [who.wounds.blood, by.size()])


func human_bandage_helps() -> void:
	await meet(0)
	who.mood = Survivor.Mood.CAPTIVE
	who.wounds.blood = 0.3
	who._grudge = true
	who.receive(Props.bandage())
	check(who.wounds.blood > 0.7 and who.trust >= 0.2 and not who._grudge, "patched up and grateful")
