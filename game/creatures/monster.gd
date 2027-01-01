class_name Monster
extends Zombie
## A monster that still thinks. It watches your hands: what you offer, what you
## raise, an open palm. Each one overrides the on_* calls and says its own lines.
## Turned hostile, it fights with everything a normal zombie has and more.

signal mood_changed(mood: int)
signal befriended

enum Mood { WARY, TALK, FRIEND, HOSTILE }

## Which model and which Game.flags entry.
var shape: StringName = &"cook"
var mood := Mood.WARY
var speech := Speech.new()
## Extra speed on top of the zombie walk when it hunts you.
var fast := 0.5
## Damage on top of the claws.
var strong := 4.0
var gore_look := {}
## How close you get before it speaks.
var notice := 5.0
var lines_hurt: Array[String] = ["..."]
## Blows a friend puts up with before it has had enough.
var patience := 2

## What the body does with itself: idle, talk, offer, take, reach, five, salute,
## cower, point, clutch, beckon, pray, stir, saw, fold.
var gesture := &"idle"
var gesture_left := 0.0
var point_at := Vector3.INF
## How it carries itself.
var stoop := 0.10
var bulk := 0.0
var shaky := 0.0
## 0 standing, 1 sitting on a chair.
var seat := 0.0
var look_at_point := Vector3.INF
var walk_to := Vector3.INF
var props: Dictionary[String, Node3D] = {}

var _t := randf() * 20.0
var _blend: Dictionary[StringName, Variant] = {}
var _roll := {"Left": 0.0, "Right": 0.0}
var _gaze := Vector2.ZERO
var _head_done := Basis.IDENTITY
var _met := false
var _menace := 0.0
var _palm := 0.0
var _hits := 0
var _five_ready := true
var _five_rest := 0.0
var _said_at: Dictionary[StringName, float] = {}


func _init() -> void:
	pass


func _ready() -> void:
	body_glb = "res://creatures/models/%s.glb" % shape
	super._ready()
	mode = Mode.HUNTING
	add_to_group("monsters")
	add_child(speech)
	speech.top_level = true
	dress(gore_look)


func dress(settings: Dictionary) -> void:
	var mats: Array[Material] = []
	for s in model.whole.mesh.get_surface_count():
		mats.append(model.whole.get_surface_override_material(s))
	for n in model.skins.values():
		mats.append(n.material_override)
	for m in mats:
		if m is ShaderMaterial:
			for k in settings:
				m.set_shader_parameter(k, settings[k])


func _old_wounds() -> void:
	pass


func is_calm() -> bool:
	return mode == Mode.DEAD or mood != Mood.HOSTILE


## Nothing wakes it: it was never asleep.
func wake() -> void:
	if mode == Mode.WAITING:
		mode = Mode.HUNTING


func hear(at: Vector3) -> void:
	if mood == Mood.HOSTILE and mode != Mode.DEAD:
		_heard = at


# --- What each monster overrides ----------------------------------------------

## First time you come close. `bloody` when your hands are red.
func on_meet(_bloody: bool) -> void:
	pass


## Every step while it is calm.
func on_calm(_p: Player, _dt: float) -> void:
	pass


func wants(_item: Item) -> bool:
	return false


func on_given(item: Item, _p: Player) -> void:
	item.queue_free()


func on_threat(_p: Player) -> void:
	say("Put that down.", 6.0)


func on_palm(_p: Player) -> void:
	pass


func on_hurt(_by: StringName) -> void:
	_hits += 1
	say(lines_hurt[mini(_hits - 1, lines_hurt.size() - 1)], 0.5)
	if _hits >= patience or mood != Mood.FRIEND:
		turn_on_you()


func on_hostile() -> void:
	pass


# --- Talking ------------------------------------------------------------------

## Says a line unless it said the same one within `again` seconds.
func say(line: String, again := 20.0, id: StringName = &"") -> bool:
	var key := StringName(line)
	if _t - _said_at.get(key, -1000.0) < again:
		return false
	_said_at[key] = _t
	speech.say(line, id)
	return true


func set_mood(m: Mood) -> void:
	if mood == m or mode == Mode.DEAD:
		return
	mood = m
	Game.flags[shape] = [&"wary", &"talk", &"friend", &"hostile"][m]
	mood_changed.emit(m)
	if m == Mood.FRIEND:
		befriended.emit()


func turn_on_you() -> void:
	if mood == Mood.HOSTILE or mode == Mode.DEAD:
		return
	set_mood(Mood.HOSTILE)
	gesture = &"idle"
	gesture_left = 0.0
	seat = 0.0
	walk_to = Vector3.INF
	Sfx.play(&"zombie_attack", head_position())
	on_hostile()


func do(what: StringName, seconds := 2.5) -> void:
	gesture = what
	gesture_left = seconds


func _die() -> void:
	if mode == Mode.DEAD:
		return
	speech.hush()
	Game.flags[shape] = &"dead"
	for k in props.keys():
		drop_prop(k)
	super._die()


# --- Deciding -----------------------------------------------------------------

func _think(dt: float) -> void:
	_t += dt
	if target == null:
		target = Game.player
	if sim.has(&"HeadTop"):
		speech.global_position = sim.pos[&"HeadTop"] + Vector3(0, 0.20, 0)
	if mode == Mode.DEAD or target is not Player:
		super._think(dt)
		return
	var p := target as Player
	if mood == Mood.HOSTILE:
		look_at_point = p.camera.global_position
		var health_was := p.health
		super._think(dt)
		if mode == Mode.HUNTING and _speed > 0.3:
			global_position += _clear(global_basis.z * fast * dt)
		if p.health < health_was:
			p.hurt(strong, head_position())
		return
	sim.muscle = move_toward(sim.muscle, 1.0, dt * 0.9)
	if not _can_stand():
		turn_on_you()
		return
	gesture_left -= dt
	if gesture_left <= 0.0:
		gesture = &"talk" if speech.speaking else &"idle"
	_jaw = 0.06 + (0.26 * absf(sin(_t * 9.0)) * (0.6 + 0.4 * sin(_t * 2.3)) if speech.speaking else 0.0)
	var far := p.global_position.distance_to(global_position)
	look_at_point = p.camera.global_position if far < notice + 3.0 else Vector3.INF
	if not _met and far < notice and _can_see(p):
		_met = true
		if mood == Mood.WARY:
			set_mood(Mood.TALK)
		on_meet(bloody_hands(p))
	_read_hands(p, dt)
	if mood == Mood.HOSTILE:
		return
	if _met:
		on_calm(p, dt)
	if mood == Mood.HOSTILE or mode == Mode.DEAD:
		return
	_stroll(dt, p, far)


func _can_see(p: Player) -> bool:
	var q := PhysicsRayQueryParameters3D.create(head_position(), p.camera.global_position, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _clear(move: Vector3) -> Vector3:
	var from := global_position + Vector3(0, 0.4, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + move.normalized() * 0.4, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return move if hit.is_empty() else move.slide(hit.normal) * Vector3(1, 0, 1)


## Walks where it was sent, otherwise just turns to keep an eye on you.
func _stroll(dt: float, p: Player, far: float) -> void:
	var goal := walk_to
	var held := not grips.is_empty()
	if goal != Vector3.INF:
		var to := (goal - global_position) * Vector3(1, 0, 1)
		if to.length() < 0.25:
			walk_to = Vector3.INF
		_heading = rotate_toward(_heading, atan2(to.x, to.z), dt * 2.2)
		_speed = move_toward(_speed, 0.0 if held else 0.7, dt * 1.5)
		global_position += _clear(Vector3(sin(_heading), 0, cos(_heading)) * _speed * dt)
	else:
		_speed = move_toward(_speed, 0.0, dt * 2.0)
		if far < notice + 1.0 and seat < 0.5:
			var to := p.global_position - global_position
			_heading = rotate_toward(_heading, atan2(to.x, to.z), dt * 1.4)
	global_rotation = Vector3(0, _heading, 0)


static func bloody_hands(p: Player) -> bool:
	for h in p.hands:
		for c in h.get_children():
			if c is BloodCoat and c.amount > 0.25:
				return true
	return false


# --- Reading your hands -------------------------------------------------------

func _read_hands(p: Player, dt: float) -> void:
	var threat := false
	var palm := false
	var eye := p.camera.global_position
	var near := p.global_position.distance_to(global_position)
	_five_rest -= dt
	for h in p.hands:
		if h.item and near < 2.4 and wants(h.item):
			# Something it wants, held out: it reaches for it.
			var gap := h.item.global_position.distance_to(sim.pos[&"RightHandEnd"]) if sim.has(&"RightHandEnd") else h.item.global_position.distance_to(sim.pos[&"UpperChest"]) - 0.4
			if h.global_position.distance_to(eye) > 0.34:
				point_at = h.item.global_position
				do(&"take", 0.3)
				if gap < 0.20:
					_take(h, p)
			continue
		if h.item and (h.item.has_blade() or h.item.has_method("fire")) and near < 4.0:
			var aimed: bool = h.item.has_method("fire") and (-h.global_basis.z).dot((sim.pos[&"UpperChest"] - h.global_position).normalized()) > 0.9
			threat = threat or aimed or h.global_position.y > eye.y - 0.30
		if h.item == null and not h.is_fist() and h.global_position.y > eye.y - 0.35 and near < 3.0:
			var out := h.global_position - eye
			if Vector2(out.x, out.z).length() > 0.26 and out.normalized().dot((sim.pos[&"UpperChest"] - eye).normalized()) > 0.4:
				palm = true
				if mood == Mood.FRIEND and near < 1.5 and _five_rest <= 0.0 and gesture != &"take" and not presenting():
					point_at = h.global_position
					do(&"five", 0.4)
	_menace = clampf(_menace + (dt if threat else -dt * 0.6), 0.0, 3.0)
	if _menace > 0.9 and threat:
		on_threat(p)
	_palm = _palm + dt if palm else 0.0
	if _palm > 0.5:
		on_palm(p)
	if mood == Mood.FRIEND and gesture == &"five":
		_check_five(p)


func _take(h: Hand, p: Player) -> void:
	var item := h.item
	h.item = null
	item.held_by = null
	h.buzz(0.4, 0.08)
	Sfx.play(&"item_grab", item.global_position)
	gesture_left = 0.0
	on_given(item, p)


func _check_five(p: Player) -> void:
	var side := "Right"
	if wounds.is_gone(&"RightHand"):
		return
	var mine := sim.pos[&"RightHand"].lerp(sim.pos[&"RightHandEnd"], 0.6)
	for h in p.hands:
		if h.item or h.is_fist() or h.global_position.distance_to(mine) > 0.15:
			continue
		var hard := h.velocity.length()
		if hard < 0.6:
			continue
		_five_rest = 2.5
		gesture_left = 0.25
		h.buzz(clampf(hard / 5.0, 0.3, 1.0), 0.08)
		Sfx.play(&"high_five", mine, 2.0)
		sim.push(&"RightHand", h.velocity * 0.5, _step())
		if hard > 4.6:
			# Too much enthusiasm for a wrist that has been dead for weeks.
			var limb := sever(StringName(side + "Hand"))
			if limb:
				limb.linear_velocity = h.velocity * 0.6 + Vector3.UP
			say(hand_lost_line(), 5.0)
		else:
			on_five(p)
		return


func on_five(_p: Player) -> void:
	say("Heh.", 4.0)


func hand_lost_line() -> String:
	return "...I was using that."


# --- Hurting it ---------------------------------------------------------------

func _felt(by: StringName) -> void:
	if mode != Mode.DEAD and mood != Mood.HOSTILE:
		on_hurt(by)


func blade(source: int, base_was: Vector3, tip_was: Vector3, base: Vector3, tip: Vector3, dt: float) -> float:
	var touching := _touching.size()
	var deep := super.blade(source, base_was, tip_was, base, tip, dt)
	if deep > 0.0 and _touching.size() > touching:
		_felt(&"blade")
	return deep


func blunt(source: int, was: Vector3, at: Vector3, radius: float, heaviness: float, open_hand: bool, dt: float) -> float:
	# A pat or a high five is not an attack.
	if open_hand and mood != Mood.HOSTILE and mode != Mode.DEAD:
		if gesture == &"five" or _five_rest > 0.0 or (at - was).length() / dt < 2.6:
			return 0.0
	# Neither is bumping it with the thing you are handing over.
	if gesture in [&"take", &"offer"] and mood != Mood.HOSTILE and (at - was).length() / dt < 3.5:
		return 0.0
	var hit := super.blunt(source, was, at, radius, heaviness, open_hand, dt)
	if hit > 0.0:
		_felt(&"fist")
	return hit


func shot(from: Vector3, to: Vector3, power: float) -> Vector3:
	var hit := super.shot(from, to, power)
	if hit != Vector3.INF:
		_felt(&"shot")
	return hit


func sever(part: StringName) -> LimbItem:
	var side := _side(part)
	var limb := super.sever(part)
	if limb:
		if props.has(side) and wounds.is_gone(StringName(side + "Hand")):
			drop_prop(side)
		if _five_rest <= 0.0:
			_felt(&"torn")
	return limb


# --- Props held in its hands --------------------------------------------------

## Fixes a mesh to a hand. Its origin sits in the palm, -Z out past the fingers.
func hold_prop(side: String, node: Node3D) -> void:
	drop_prop(side)
	add_child(node)
	node.top_level = true
	props[side] = node


func drop_prop(side: String) -> void:
	if props.has(side):
		if is_instance_valid(props[side]):
			props[side].queue_free()
		props.erase(side)


# --- Pose ---------------------------------------------------------------------

func _ease_to(key: StringName, to: Variant, rate: float) -> Variant:
	if not _blend.has(key):
		_blend[key] = to
	else:
		_blend[key] = lerp(_blend[key], to, 1.0 - exp(-_step() * rate))
	return _blend[key]


func _animate_stand() -> void:
	if mood == Mood.HOSTILE:
		_animate_hunt()
		return
	var rest := model.rest
	var tall := rest[&"Head"].y / BodyPlan.STANDIN_REST[&"Head"].y
	var g := gesture
	var beat := _gait * TAU
	var moving := clampf(_speed / WALK_SPEED, 0.0, 1.2)
	var breath := sin(_t * 1.5)
	var shake := Vector3(sin(_t * 31.0), sin(_t * 27.0 + 1.0), sin(_t * 29.0 + 2.0)) * 0.004 * shaky
	var nod := 0.03 * breath
	var bend := stoop + breath * 0.008
	var twist := sin(_t * 0.5) * 0.03
	var hips := Vector3(sin(beat) * 0.03 * moving + sin(_t * 0.45) * 0.018, rest[&"Hips"].y - 0.025 * tall + absf(sin(beat)) * 0.02 * moving, 0)
	if speech.speaking:
		nod += sin(_t * 4.1) * 0.07
		twist += sin(_t * 1.3) * 0.05
	match g:
		&"cower":
			bend += 0.32
			nod -= 0.25
			hips.y -= 0.16 * tall
			hips.z -= 0.10
		&"clutch":
			bend += 0.36 + sin(_t * 5.0) * 0.05
			nod -= 0.3
		&"salute":
			bend = -0.03
			nod = 0.02
		&"offer", &"take", &"reach":
			bend += 0.14
		&"stir", &"saw":
			bend += 0.16
			twist += sin(_t * 3.0) * 0.06
			nod -= 0.3
		&"five":
			bend -= 0.05
	bend = _ease_to(&"bend", bend, 5.0)
	nod = _ease_to(&"nod", nod, 7.0)
	var sit: float = _ease_to(&"seat", seat, 3.0)
	var rock := sin(_t * 1.9) * 0.07 * sit
	hips = _ease_to(&"hips", hips.lerp(Vector3(0, 0.50 * tall, -0.10), sit), 9.0)
	var lean := Basis(Vector3.RIGHT, bend - 0.14 * sit + rock) * Basis(Vector3.UP, twist) * Basis(Vector3.BACK, sin(beat) * 0.05 * moving)
	_torso_targets(hips, lean, nod)
	var eye_line := Vector2.ZERO
	if look_at_point != Vector3.INF and g not in [&"clutch", &"stir", &"saw"]:
		var to := global_transform.affine_inverse() * look_at_point - Vector3(0, rest[&"HeadTop"].y - 0.1 - 0.4 * sit, 0)
		eye_line = Vector2(clampf(atan2(to.x, to.z), -1.1, 1.1), clampf(-atan2(to.y, Vector2(to.x, to.z).length()), -0.6, 0.6))
	_gaze = _gaze.lerp(eye_line, 1.0 - exp(-_step() * 5.0))
	for side in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		var hip: Vector3 = hips + lean * (rest[StringName(side + "UpperLeg")] - rest[&"Hips"])
		var q := fposmod(_gait + (0.0 if s > 0.0 else 0.5), 1.0)
		var z := lerpf(0.21, -0.21, q / 0.6) if q < 0.6 else lerpf(-0.21, 0.21, (q - 0.6) / 0.4)
		var lift := 0.0 if q < 0.6 else sin((q - 0.6) / 0.4 * PI) * 0.09
		var ankle := Vector3(rest[StringName(side + "UpperLeg")].x + (0.03 + bulk) * s,
			rest[StringName(side + "Foot")].y + lift * moving, z * moving + 0.04 * s)
		ankle = ankle.lerp(Vector3(rest[StringName(side + "UpperLeg")].x + 0.03 * s, rest[StringName(side + "Foot")].y, 0.36 * tall), sit)
		_leg_targets(side, hip, ankle)
		_pose_arm(side, s, hips + lean * (rest[StringName(side + "UpperArm")] - rest[&"Hips"]), lean, tall, moving, sit, shake)


func _pose_arm(side: String, s: float, shoulder: Vector3, lean: Basis, tall: float, moving: float, sit: float, shake: Vector3) -> void:
	var right := s < 0.0
	var inward := Vector3(-s, 0, 0)
	var hang := shoulder + lean * (Vector3((0.07 + bulk) * s, -0.50, 0.05 + sin(_gait * TAU) * 0.10 * s * moving) * tall)
	hang = hang.lerp(shoulder + Vector3(0.0, -0.34, 0.28) * tall, sit)
	var hand := hang
	var roll := 0.0
	var pole := Vector3(0.5 * s, -1.0, -0.5)
	var goal := global_transform.affine_inverse() * point_at if point_at != Vector3.INF else shoulder + Vector3(0, 0, 0.5)
	match gesture:
		&"talk":
			# One hand does most of the talking, the other answers now and then.
			var busy := maxf(0.0, sin(_t * (1.1 if right else 0.8) + (0.0 if right else 2.0)))
			hand = hang.lerp(shoulder + Vector3(0.04 * s, -0.24 + 0.07 * sin(_t * 3.7 + s), 0.33 + 0.05 * sin(_t * 2.9)) * tall, busy)
			roll = -1.3 * busy * s
		&"offer":
			if right or props.has("Left"):
				hand = shoulder + Vector3(-0.10 * -s * 0.6, -0.20 + 0.01 * sin(_t * 2.0), 0.46) * tall
				roll = -2.6 * s
		&"take":
			if right:
				hand = shoulder + (goal - shoulder).limit_length(0.53 * tall)
				roll = 1.6
		&"reach":
			hand = shoulder + ((goal - shoulder) if point_at != Vector3.INF else Vector3(0, -0.1, 0.5)).limit_length(0.52 * tall)
		&"five":
			if right:
				hand = shoulder + Vector3(-0.06, 0.13, 0.34) * tall
				pole = Vector3(-0.8, -1, 0)
				roll = 0.3
		&"salute":
			if right:
				hand = model.rest[&"Head"] + Vector3(-0.10, 0.13, 0.12) * tall
				pole = Vector3(-1, -0.2, 0.2)
		&"cower":
			hand = shoulder + Vector3(-0.10 * s, 0.10 + 0.01 * sin(_t * 20.0), 0.26) * tall
		&"point":
			if right:
				hand = shoulder + (goal - shoulder).normalized() * 0.53 * tall
		&"clutch":
			hand = global_transform.affine_inverse() * sim.pos[&"Head"] + Vector3(0.11 * s, 0.10, 0.01) * tall
			pole = Vector3(s, 0.2, 0.2)
		&"beckon":
			if right:
				hand = shoulder + Vector3(0.0, -0.10, 0.40 + 0.06 * sin(_t * 6.0)) * tall
				roll = 2.6
		&"pray":
			hand = Vector3(0.025 * s, shoulder.y - 0.13 * tall, shoulder.z + 0.27 * tall)
			pole = Vector3(s, -0.6, 0)
		&"fold":
			hand = Vector3(-0.07 * s, shoulder.y - (0.24 if right else 0.20) * tall, shoulder.z + 0.24 * tall)
			pole = Vector3(s, -0.7, 0.1)
		&"stir":
			if right:
				hand = shoulder + Vector3(0.12 + 0.10 * cos(_t * 2.6), -0.33, 0.42 + 0.10 * sin(_t * 2.6)) * tall
			else:
				hand = shoulder + Vector3(0.05, -0.38, 0.34) * tall
		&"saw":
			if right:
				hand = shoulder + Vector3(0.10, -0.34, 0.34 + 0.12 * sin(_t * 9.0)) * tall
			else:
				hand = shoulder + Vector3(-0.10, -0.36, 0.36) * tall
	hand = _ease_to(StringName(side + "Hand"), hand, 12.0 if gesture in [&"take", &"five"] else 6.5)
	_roll[side] = lerpf(_roll[side], roll, 1.0 - exp(-_step() * 7.0))
	_arm_targets(side, shoulder, hand + shake * (3.0 if gesture != &"idle" else 1.0), pole + inward * 0.0)


## Hunting: faster and more deliberate than the dead. Heavy ones swing wide.
func _animate_hunt() -> void:
	_blend.clear()
	super._animate_stand()
	if _attack <= 0.0 or bulk <= 0.0:
		return
	var rest := model.rest
	var wind := smoothstep(0.0, 0.75, _attack)
	var hit := smoothstep(0.85, 1.05, _attack)
	var at := global_transform.affine_inverse() * sim.target[&"RightUpperArm"]
	var far := rest[&"RightUpperArm"].distance_to(rest[&"RightLowerArm"]) + rest[&"RightLowerArm"].distance_to(rest[&"RightHand"])
	_arm_targets("Right", at, at + Vector3(-0.15, 0.85, -0.25).lerp(Vector3(0.25, -0.35, 0.85), hit).normalized() * far * lerpf(0.8, 0.96, wind), Vector3(-1, 0, -0.5))


func _pose() -> void:
	if mode != Mode.DEAD and sim.has(&"HeadTop") and _turns.has(&"Head") and not _turns[&"Head"].is_equal_approx(_head_done):
		# The simulation swings the head but cannot turn it, so look here.
		var up := global_basis.orthonormalized()
		var at := Vector2.ZERO if mood == Mood.HOSTILE else _gaze
		var turn := Basis(Vector3.UP, at.x * 0.85) * up * Basis(Vector3.RIGHT, at.y * 0.8) * up.transposed()
		_turns[&"Head"] = turn * _turns[&"Head"]
		_turns[&"Neck"] = Basis(Vector3.UP, at.x * 0.35) * _turns[&"Neck"]
		_head_done = _turns[&"Head"]
		for side in ["Left", "Right"]:
			var hand := StringName(side + "Hand")
			if absf(_roll[side]) > 0.01 and sim.has(StringName(side + "HandEnd")) and mood != Mood.HOSTILE:
				var fore := StringName(side + "LowerArm")
				var axis: Vector3 = (sim.pos[hand] - sim.pos[fore]).normalized()
				_turns[hand] = Basis(axis, _roll[side]) * _turns[hand]
				_turns[fore] = Basis(axis, _roll[side] * 0.5) * _turns[fore]
	super._pose()
	for side: String in props:
		var hand := StringName(side + "Hand")
		var tip := StringName(side + "HandEnd")
		if sim.has(hand) and sim.has(tip) and is_instance_valid(props[side]):
			var out := (sim.pos[tip] - sim.pos[hand]).normalized()
			var up := Vector3.UP if absf(out.y) < 0.95 else global_basis.z
			props[side].global_transform = Transform3D(Basis.looking_at(out, up), sim.pos[hand].lerp(sim.pos[tip], 0.8))


# --- Handing things over ------------------------------------------------------

## Puts a real item in its palm for you to take. Returns it.
func present(item: Item) -> Item:
	(Game.level if Game.level else get_parent()).add_child(item)
	_presenting = item
	item.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	item.freeze = true
	_carry_gift()
	return item


var _presenting: Item

## True while it still holds something out to you.
func presenting() -> bool:
	if _presenting and (not is_instance_valid(_presenting) or _presenting.held_by or _presenting.pack):
		_presenting = null
	return _presenting != null


func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if presenting():
		if mode == Mode.DEAD or mood == Mood.HOSTILE or wounds.is_gone(&"RightHand"):
			_presenting.freeze = false
			_presenting = null
		else:
			do(&"offer", 0.3)
			_carry_gift()


func _carry_gift() -> void:
	if sim.has(&"RightHandEnd"):
		_presenting.global_transform = Transform3D(Basis(Vector3.UP, _heading), sim.pos[&"RightHandEnd"] + Vector3(0, 0.035 + _presenting.size.y * 0.5, 0))


## The first of these that another thread has built, or a fallback that always exists.
static func loot(paths: Array, fallback: Callable) -> Item:
	paths = paths.duplicate()
	paths.shuffle()
	for path: String in paths:
		if ResourceLoader.exists("res://%s.gd" % path) or ResourceLoader.exists("res://%s.tscn" % path):
			var made := Game.make(path)
			if made is Item:
				return made
	return fallback.call()
