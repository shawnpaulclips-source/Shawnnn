extends "res://tests/tests.gd"
## Works every weapon with scripted hands.
## Run: godot --headless --xr-mode off --fixed-fps 72 res://weapons/tests/weapon_tests.tscn
## ONLY=word runs matching tests.

const ALL: Array[String] = ["m9_pistol", "m4_rifle", "pump_shotgun", "revolver", "hunting_rifle", "flare_gun", "fire_axe",
	"hatchet", "machete", "cleaver", "meat_hook", "screwdriver", "claw_hammer", "crowbar", "baseball_bat", "sledgehammer",
	"shovel", "pitchfork", "chainsaw", "nail_gun", "rib", "severed_arm", "petrol_bottle", "combat_knife", "kitchen_knife",
	"rock", "pencil", "nail", "board", "mag_m9", "mag_m4", "round_9mm", "round_556", "round_357", "round_308", "shell_12g",
	"shell_flare", "nail_strip", "nails", "box_9mm", "box_556", "box_357", "box_308", "box_12g", "fuel_can", "whetstone", "flashlight"]


func _ready() -> void:
	var only := OS.get_environment("ONLY")
	for m in get_method_list():
		if m.name.begins_with("check_") and (only == "" or m.name.contains(only)):
			await _fresh()
			Weapon.worn_in.clear()
			var before := _bad
			await call(m.name)
			_ran += 1
			print("%s  %s" % ["ok  " if _bad == before else "FAIL", m.name])
			main.queue_free()
			await get_tree().process_frame
	print("%d tests, %d failed checks" % [_ran, _bad])
	get_tree().quit(1 if _bad > 0 or _ran == 0 else 0)


## Puts a new weapon in the right hand, held the way it is meant to be.
func arm(id: String) -> Item:
	var w := Game.make("weapons/" + id) as Item
	room.add_child(w)
	w.global_transform = Transform3D.IDENTITY
	if w is Weapon and not w.grips.is_empty():
		var g: Dictionary = w.grips[0]
		w.global_transform = hand.global_transform * Transform3D(g.turns[0], -(g.turns[0] * w.mark(&"Grip")))
	hand.grip = 1.0
	hand.take(w)
	return w


## Points the barrel of the held gun at a place.
func aim_gun(g: Gun, target: Vector3) -> void:
	var helper := g.support
	g.support = null
	g.follow()
	# A long barrel moves as it turns, so close in on it gently.
	for i in 16:
		var have := g.global_basis * g.muzzle_dir
		var want := (target - g.global_transform * g.muzzle).normalized()
		hand.global_basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(have.normalized(), want), 0.45)) * hand.global_basis
		g.follow()
	if helper:
		helper.global_position = g.at(&"Grip2")
		g.support = helper


func pull() -> void:
	hand.trigger = 1.0
	await steps(2)
	hand.trigger = 0.0
	await steps(8)


## Swings the held thing so that `point` on it passes through `through`.
func swing(w: Weapon, point: Vector3, through: Vector3, dir: Vector3, speed: float, run := 0.35) -> void:
	var off := w.global_transform * point - hand.global_position
	hand.global_position = through - off - dir * run
	await steps(1)
	w._have_before = false
	hand._was = hand.global_transform
	await move(hand, through - off + dir * run, speed)


func check_every_weapon_builds_and_can_be_held() -> void:
	for id in ALL:
		var w := arm(id)
		check(w != null, id + " builds")
		await steps(2)
		check(hand.item == w, id + " stays in the hand")
		check(w.size.length() > 0.01 and w.size.length() < 1.8, "%s size %s" % [id, w.size])
		if w is Weapon:
			check(w.parts.has(&"Body"), id + " has its model")
			check((w.global_transform * w.held_point).distance_to(hand.global_position) < 0.002, id + " sits at the palm")
		hand.item = null
		w.free()


func check_grips_from_every_angle() -> void:
	# However the hand is turned, closing it must not twist the handle far.
	for id: String in ["machete", "baseball_bat", "fire_axe", "claw_hammer", "m4_rifle", "rock"]:
		var w := Game.make("weapons/" + id) as Weapon
		room.add_child(w)
		w.freeze = true
		var g: Dictionary = w.grips[-1] if id == "m4_rifle" else w.grips[0]
		for k in 8:
			w.global_transform = Transform3D(Basis.from_euler(Vector3(k * 0.4, k * 0.7, 0)), Vector3(0, 1.3, 1.5))
			var t: Basis = g.turns[k % g.turns.size()]
			hand.global_transform = Transform3D((w.global_basis * t.inverse()).orthonormalized().rotated(Vector3.UP, 0.25),
				w.global_transform * ((g.a as Vector3).lerp(g.b, 0.7)))
			var before := w.global_basis.get_rotation_quaternion()
			w.held_by = null
			w.grabbed(hand)
			check(w.global_basis.get_rotation_quaternion().angle_to(before) < 0.35, "%s keeps its angle, %d" % [id, k])
			check((w.global_transform * w.held_point).distance_to(hand.global_position) < 0.002, id + " is in the palm")
		w.free()


func check_pistol_kills_through_the_head() -> void:
	await stand()
	var g: Gun = arm("m9_pistol")
	hand.global_position = joint(&"Head") + Vector3(0.1, 0, 1.6)
	check(g.rounds_left() == 15, "loaded with 15, has %d" % g.rounds_left())
	aim_gun(g, z._part_transform(&"Head") * z.model.brain_centre)
	await pull()
	check(g.rounds_left() == 14, "one round used")
	check(z.is_dead(), "dead")


func check_gun_runs_dry_and_reloads_by_hand() -> void:
	var g: Gun = arm("m9_pistol")
	g.jam_chance = 0.0
	hand.global_basis = Basis(Vector3.RIGHT, PI / 2)
	hand.global_position = Vector3(0, 1.4, 1.5)
	g.condition = 1.0
	for i in 15:
		g.condition = 1.0
		await pull()
	check(g.rounds_left() == 0, "empty, has %d" % g.rounds_left())
	check(g.locked_back, "slide locks back")
	var was := g.rounds_left()
	await pull()
	check(Sfx.played.get(&"gun_empty", 0) > 0 and g.rounds_left() == was, "clicks")
	g.flip()
	check(g.magazine == null, "the magazine drops")
	# Other hand brings a new one to the well.
	var m := Game.make("weapons/mag_m9") as Magazine
	room.add_child(m)
	other.grip = 1.0
	other.take(m)
	other.global_position += g.at(&"MagWell") - m.global_transform * m.mark(&"Grip")
	await steps(3)
	check(g.magazine == m and other.item == null, "it goes in")
	check(not g.ready_to_fire(), "nothing chambered yet")
	other.grip = 0.0
	await steps(3)
	other.global_position = g.at(&"Rack")
	await steps(2)
	other.grip = 1.0
	await steps(2)
	await move(other, other.global_position + g.global_basis.z * 0.07, 0.6)
	other.grip = 0.0
	await steps(20)
	check(g.ready_to_fire(), "racking the slide chambers a round")
	check(g.rounds_left() == 15, "15 left, has %d" % g.rounds_left())


func check_jam_clears_by_racking() -> void:
	var g: Gun = arm("m9_pistol")
	hand.global_position = Vector3(0, 1.4, 1.5)
	g.jam_chance = 1.0
	await pull()
	check(g.jammed and not g.ready_to_fire(), "jammed")
	g.jam_chance = 0.0
	g.rack_back()
	g.rack_forward()
	check(g.ready_to_fire(), "cleared")


func check_rounds_go_into_a_magazine() -> void:
	var m: Magazine = arm("mag_m9")
	m.rounds = 3
	m.refresh()
	var b := Game.make("weapons/box_9mm") as Ammo
	room.add_child(b)
	other.grip = 1.0
	other.take(b)
	other.global_position += m.global_transform * Vector3(0, m.size.y * 0.5, 0) - b.global_position
	await steps(72)
	check(m.rounds >= 5 and m.rounds <= 8, "one by one, has %d" % m.rounds)
	check(b.count == 50 - (m.rounds - 3), "taken from the box")


func check_shotgun_pumps_and_takes_a_limb() -> void:
	await stand()
	var g: Gun = arm("pump_shotgun")
	check(g.rounds_left() == 6, "six shells")
	hand.global_position = mid(&"LeftUpperArm") + Vector3(0.05, 0, 1.1)
	for i in 3:
		if z.wounds.is_gone(&"LeftUpperArm") or z.wounds.is_gone(&"LeftLowerArm"):
			break
		other.grip = 0.0
		await steps(2)
		other.global_position = g.at(&"Grip2")
		await steps(1)
		other.grip = 1.0
		await steps(2)
		aim_gun(g, mid(&"LeftUpperArm"))
		await pull()
		check(not g.ready_to_fire(), "needs pumping")
		g.rack_back()
		g.rack_forward()
	check(z.wounds.is_gone(&"LeftUpperArm") or z.wounds.is_gone(&"LeftLowerArm"), "the arm comes off within three shells, cut %s" % [z.wounds.cut])


func check_pumping_with_the_other_hand() -> void:
	var g: Gun = arm("pump_shotgun")
	hand.global_position = Vector3(0, 1.3, 1.5)
	await steps(2)
	g.chamber = Gun.SPENT
	other.grip = 0.0
	other.global_position = g.at(&"Grip2")
	await steps(2)
	other.grip = 1.0
	await steps(2)
	check(g.support == other, "the other hand holds the pump")
	var back := (hand.global_position - other.global_position).normalized()
	await move(other, other.global_position + back * 0.1, 0.8)
	await move(other, other.global_position - back * 0.1, 0.8)
	check(g.ready_to_fire(), "pumped")


func check_revolver_loads_one_at_a_time() -> void:
	var g: Gun = arm("revolver")
	hand.global_position = Vector3(0, 1.4, 1.5)
	for i in 6:
		await pull()
	check(g.rounds_left() == 0, "six shots")
	g.flip()
	check(g.open and g.wheel.count(Gun.EMPTY) == 6, "cases fall out")
	var r := Game.make("weapons/round_357") as Ammo
	room.add_child(r)
	other.grip = 1.0
	other.take(r)
	other.global_position += g.at(&"Load") - r.global_position
	await steps(3)
	check(g.rounds_left() == 1 and other.item == null, "one goes in")


func check_rifle_goes_through_two() -> void:
	await stand()
	var z2 := room.spawn(Zombie.new(), z.global_position + Vector3(0, 0, -0.9)) as Zombie
	z2.target = null
	z2.wake()
	await steps(110)
	var g: Gun = arm("hunting_rifle")
	var a := z._part_transform(&"Head") * z.model.brain_centre
	var b := z2._part_transform(&"Head") * z2.model.brain_centre
	hand.global_position = a + (a - b).normalized() * 1.5
	for i in 3:
		aim_gun(g, b)
		hand.global_position += (a + (a - b).normalized() * 1.2) - g.global_transform * g.muzzle
		g.follow()
	await pull()
	check(z.is_dead() and z2.is_dead(), "both dead: %s %s" % [z.is_dead(), z2.is_dead()])


func check_gunfire_is_heard() -> void:
	check(z.is_calm(), "waiting")
	arm("m9_pistol")
	hand.global_position = Vector3(0, 1.4, 1.5)
	hand.global_basis = Basis(Vector3.RIGHT, 0.0)
	await pull()
	check(not z.is_calm(), "a shot wakes it")


func check_axe_takes_an_arm_in_one() -> void:
	await stand()
	var w: Weapon = arm("fire_axe")
	hand.global_basis = Basis.looking_at(Vector3.FORWARD, Vector3.UP)
	w.follow()
	await swing(w, w.blade_base.lerp(w.blade_tip, 0.5), mid(&"LeftUpperArm"), Vector3.DOWN, 6.0)
	check(z.wounds.is_gone(&"LeftUpperArm") or z.wounds.is_gone(&"LeftLowerArm"), "off in one swing, cut %s" % [z.wounds.cut])


func check_sledgehammer_crushes_a_skull_in_one() -> void:
	await stand()
	var w: Weapon = arm("sledgehammer")
	hand.global_basis = Basis.looking_at(Vector3.FORWARD, Vector3.UP)
	w.follow()
	await swing(w, w.mark(&"Strike"), mid(&"Head"), Vector3.DOWN, 5.5)
	check(z.is_dead(), "dead, skull %.2f" % z.wounds.skull)


func check_rib_snaps_after_five() -> void:
	await stand()
	var w: Melee = arm("rib") as Melee
	hand.global_basis = Basis.looking_at(Vector3.FORWARD, Vector3.UP)
	w.follow()
	for i in 5:
		check(not w.broken, "still whole at stab %d" % i)
		await swing(w, w.blade_tip, mid(&"Chest") + Vector3(0, 0, 0.05), Vector3.FORWARD, 2.0, 0.3)
	check(w.broken and not w.has_blade(), "snapped")


func check_chainsaw_starts_by_cord_and_cuts() -> void:
	await stand()
	var w: Melee = arm("chainsaw") as Melee
	hand.global_basis = Basis.looking_at(Vector3.FORWARD, Vector3.UP)
	hand.global_position = Vector3(0.5, 1.2, 1.0)
	for i in 12:
		if w.running:
			break
		other.grip = 0.0
		other.global_position = w.at(&"Cord")
		await steps(2)
		other.grip = 1.0
		await steps(2)
		await move(other, other.global_position + Vector3(-0.4, 0.2, 0.1), 2.0)
	check(w.running, "running")
	other.grip = 0.0
	hand.trigger = 1.0
	await steps(40)
	var off := w.global_transform * w.blade_base.lerp(w.blade_tip, 0.6) - hand.global_position
	hand.global_position = mid(&"LeftUpperArm") - off + Vector3(0, 0.15, 0)
	for i in 90:
		if z.wounds.is_gone(&"LeftUpperArm") or z.wounds.is_gone(&"LeftLowerArm"):
			break
		hand.global_position = hand.global_position.lerp(mid(&"LeftUpperArm") - off, 0.1)
		await steps(1)
	check(z.wounds.is_gone(&"LeftUpperArm") or z.wounds.is_gone(&"LeftLowerArm"), "through the arm, cut %s" % [z.wounds.cut])


func check_hammer_drives_a_nail_into_a_head() -> void:
	await stand()
	await _hammer_into_head("nail")
	check(z.wounds.brain > 0.0 or z.is_dead(), "it reaches the brain")


func check_hammer_drives_a_pencil_into_a_head() -> void:
	await stand()
	await _hammer_into_head("pencil")
	check(z.is_dead(), "dead")


func _hammer_into_head(id: String) -> void:
	z.process_mode = Node.PROCESS_MODE_DISABLED
	var h: Weapon = arm("claw_hammer")
	var s := Game.make("weapons/" + id) as Spike
	room.add_child(s)
	other.grip = 1.0
	s.global_transform = Transform3D(Basis.IDENTITY, other.global_position)
	other.global_basis = Basis.IDENTITY
	other.take(s)
	var brain := z._part_transform(&"Head") * z.model.brain_centre
	other.global_basis = Basis.IDENTITY
	other.global_position += (brain + Vector3(0, 0, 0.105)) - s.to_global(s.blade_tip)
	await steps(2)
	# Head of the hammer travels along the nail.
	hand.global_basis = Basis.looking_at(Vector3.UP, Vector3.BACK)
	h.follow()
	for i in 6:
		await swing(h, h.mark(&"Strike"), s.head_at(), Vector3.FORWARD, 4.0, 0.12)
	check(s.driven and s.into == z, "it is in")
	check(other.item == null, "and out of the fingers")
	check(s.depth > 0.05, "%.3f deep" % s.depth)


func check_board_goes_up_with_two_nails() -> void:
	var b := Game.make("weapons/board") as Board
	room.add_child(b)
	# Flat against the left wall.
	b.global_transform = Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(-HoldingRoom.W / 2 + 0.02, 1.2, 1.5))
	await steps(1)
	b.released(Vector3.ZERO, Vector3.ZERO)
	await steps(5)
	check(b.freeze, "stays where it is leaned")
	for z_at: float in [-0.4, 0.4]:
		var s := Game.make("weapons/nail") as Spike
		room.add_child(s)
		s.freeze = true
		s.global_basis = Basis.looking_at(Vector3.LEFT)
		s.global_position = b.global_position + Vector3(0.012, 0, z_at) + Vector3(0.05, 0, 0)
		await steps(2)
		for i in 4:
			s.drive(4.0)
		check(s.driven, "nail is in")
	check(b.is_up(), "two nails hold it")
	check(not b.batter(50.0) and b.batter(60.0) and not b.is_up(), "and it can be beaten down")


func check_hatchet_sticks() -> void:
	await stand()
	var w: Weapon = arm("hatchet")
	hand.global_position = mid(&"Chest") + Vector3(0, 0.05, 1.3)
	hand.global_basis = Basis.looking_at(Vector3.UP, Vector3.BACK)
	w.follow()
	await steps(2)
	hand.item = null
	w.released(Vector3(0, 0.6, -7), Vector3.ZERO)
	for i in 20:
		await steps(3)
		if w.freeze:
			break
	check(w.freeze and w._into == z, "stuck in the body, at %s, body %s, in %s" % [w.global_position, mid(&"Chest"), w._into])


func check_meat_hook_drags() -> void:
	await stand()
	var w: Weapon = arm("meat_hook")
	hand.global_basis = Basis.looking_at(Vector3.UP, Vector3.BACK)
	w.follow()
	await swing(w, w.blade_tip, mid(&"Chest") + Vector3(0, 0, 0.03), Vector3.FORWARD, 2.0, 0.25)
	check(w._hook != null, "hooked")
	var before := joint(&"Chest")
	await move(hand, hand.global_position + Vector3(0, 0, 0.9), 1.0)
	check(joint(&"Chest").z > before.z + 0.3, "dragged %.2f" % (joint(&"Chest").z - before.z))
	w.use()
	check(w._hook == null, "trigger lets go")


func check_pitchfork_pins_to_the_floor() -> void:
	z.wounds.stab_brain()
	z._die()
	await steps(150)
	var w: Weapon = arm("pitchfork")
	hand.global_basis = Basis.looking_at(Vector3.DOWN, Vector3.FORWARD)
	w.follow()
	var over := joint(&"Chest")
	var off := w.global_transform * w.mark(&"Tip") - hand.global_position
	hand.global_position = Vector3(over.x, 0.6, over.z) - off
	await steps(1)
	await move(hand, Vector3(over.x, 0.0, over.z) - off, 3.0)
	await steps(3)
	check(w._pin != null and hand.item == null and w.freeze, "planted")


func check_fire_bottle() -> void:
	await stand()
	var w: Weapon = arm("petrol_bottle")
	await pull()
	check(w.lit, "lit")
	hand.item = null
	w.global_position = mid(&"Chest") + Vector3(0, 0, 0.9)
	w.released(Vector3(0, 0.3, -6), Vector3.ZERO)
	await steps(50)
	check(not is_instance_valid(w), "breaks")
	check(z.find_children("*", "Node3D", false, false).any(func(n: Node) -> bool: return n is Fire), "it is on fire")


func check_flare_sticks_and_calls() -> void:
	await stand()
	var g: Gun = arm("flare_gun")
	hand.global_position = mid(&"Chest") + Vector3(0, 0.1, 1.4)
	aim_gun(g, mid(&"Chest"))
	await pull()
	await steps(10)
	check(room.get_children().any(func(n: Node) -> bool: return n is Flare and n._stuck), "flare stuck")
	g.flip()
	check(g.chamber == Gun.EMPTY and g.open, "opens empty")


func check_nail_gun_pins() -> void:
	z.target = null
	await stand()
	z.global_position = Vector3(0, 0, -HoldingRoom.D / 2 + 0.35)
	z.sim.setup(z.model.rest, z.global_transform)
	await steps(20)
	var g: Gun = arm("nail_gun")
	hand.global_position = mid(&"Chest") + Vector3(0, 0, 1.2)
	aim_gun(g, mid(&"Chest"))
	await pull()
	check(z.grips.size() == 1, "nailed to the door, %d. body %s, wounds %s" % [z.grips.size(), mid(&"Chest"), z._marks.size()])


func check_holster_and_sling() -> void:
	var g: Weapon = arm("m9_pistol")
	hand.global_position = g._slot_place().origin
	await steps(8)
	hand.grip = 0.0
	await steps(3)
	check(g.is_hung(), "pistol on the hip")
	hand.grip = 1.0
	await steps(3)
	check(hand.item == g and not g.is_hung(), "drawn again")
	hand.item = null
	g.free()
	var r: Weapon = arm("m4_rifle")
	hand.global_position = r._slot_place().origin
	await steps(8)
	hand.grip = 0.0
	await steps(3)
	check(r.is_hung(), "rifle on the chest")


func check_second_hand_keeps_it() -> void:
	var r: Weapon = arm("m4_rifle")
	hand.global_position = Vector3(0, 1.3, 1.5)
	other.grip = 0.0
	await steps(2)
	other.global_position = r.at(&"Grip2")
	await steps(2)
	other.grip = 1.0
	await steps(3)
	check(r.support == other, "two hands")
	hand.grip = 0.0
	await steps(3)
	check(other.item == r and r.grip_kind == &"fore", "the other hand still holds it")
	hand.global_position = r.at(&"Grip")
	await steps(2)
	hand.grip = 1.0
	await steps(3)
	check(hand.item == r and r.grip_kind == &"pistol" and r.support == other, "and it changes back")


func check_enemy_can_carry_and_lose_it() -> void:
	var w := Game.make("weapons/kitchen_knife") as Weapon
	room.add_child(w)
	var fist := Node3D.new()
	room.add_child(fist)
	fist.global_position = Vector3(0.5, 1.2, 1.0)
	w.carry_by(fist)
	await steps(3)
	check((w.global_transform * w.held_point).distance_to(fist.global_position) < 0.01, "follows the fist")
	check(w.npc_cuts and w.npc_reach > 0.15, "ready to hurt")
	hand.grip = 0.0
	hand.global_position = fist.global_position
	await steps(2)
	hand.grip = 1.0
	await steps(3)
	check(hand.item == w, "wrenched away")


func check_npc_can_shoot_the_player() -> void:
	var g := Game.make("weapons/m9_pistol") as Gun
	room.add_child(g)
	g.freeze = true
	var from := Vector3(1.5, 1.4, 0)
	check(g.fire_from(from, main.player.camera.global_position - Vector3(0, 0.3, 0) - from), "fires")
	check(main.player.health < 100.0, "and it hits")


func check_range_opens() -> void:
	main._leave()
	main._enter(&"weapon_range")
	await steps(30)
	var r := main.level as WeaponRange
	check(r.made.size() >= 40, "stocked with %d" % r.made.size())
	for n in r.made:
		check(is_instance_valid(n) and n.global_position.y > -0.5, "%s stays in the room" % n.get("title"))
