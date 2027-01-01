class_name Zombie
extends Enemy
## One zombie: decides what to do, feeds the body simulation, and turns blades,
## fists and pulling hands into wounds.

enum Mode { WAITING, HUNTING, CRAWLING, DEAD }

const WALK_SPEED := 0.62
const CRAWL_SPEED := 0.38
const WAKE_DISTANCE := 2.6
const REACH := 1.0
const MAX_WOUNDS := 24
const JAW_SNAP_SECONDS := 5.0

var mode := Mode.WAITING
var wounds := Wounds.new()
var sim := BodySim.new()
var model: ZombieModel
## hand -> {part, a, b, t, start, anchor, turn, hands}
var grips: Dictionary[Object, Dictionary] = {}
## Parts that came off, newest last.
var debris: Array[LimbItem] = []

## Another body to wear, such as res://models/people/deck.glb.
@export var body_glb := ""
## Spawned lying still. It opens its eyes when you are close and looking away.
var playing_dead := false
## What is tied up: wrists, ankles, torso. Whoever ties it also adds the sim ties.
var bound: Dictionary[StringName, bool] = {}
## Names of small pieces that are gone, and fingers that are broken.
var missing: Dictionary[StringName, bool] = {}
var broken: Dictionary[StringName, bool] = {}

var _turns: Dictionary[StringName, Basis] = {}
var _was: Dictionary[StringName, Transform3D] = {}
var _marks: Dictionary[MeshInstance3D, Dictionary] = {}
var _strips: Dictionary[int, Dictionary] = {}
var _picks: Dictionary[Object, Dictionary] = {}
var _cuts: Dictionary[StringName, float] = {}
var _touching: Dictionary[int, bool] = {}
var _gait := 0.0
var _speed := 0.0
var _heading := 0.0
var _attack := 0.0
var _next_noise := 2.0
var _bleeds: Array[Dictionary] = []
var _heard := Vector3.INF
var _last_known := Vector3.ZERO
var _owed := 0.0
var _tick := randi() % 8
## Seconds a dead body has barely moved.
var _still := 0.0
var _jaw := 0.05
var _steps := 0
## World seconds it has existed, so its swaying slows with slow motion.
var _age := randf() * 20.0


func _ready() -> void:
	super._ready()
	model = ZombieModel.create(self, body_glb)
	sim.setup(model.rest, global_transform)
	_heading = global_rotation.y
	_turns = sim.orientations()
	for j in BodyPlan.PARTS:
		_was[j] = _part_transform(j)
	_old_wounds()
	if playing_dead:
		sim.muscle = 0.0
	_pose()


func _physics_process(dt: float) -> void:
	_owed += dt
	_age += dt
	_tick += 1
	if _tick % _rate() != 0:
		return
	dt = _owed
	_owed = 0.0
	sim.space = get_world_3d().direct_space_state
	_find_floor(dt)
	_think(dt)
	_animate(dt)
	_update_grips()
	sim.step(dt, 0.55)
	for j in BodyPlan.PARTS:
		if sim.has(BodyPlan.PARTS[j][0]):
			_was[j] = _part_transform(j)
	_turns = sim.orientations()
	_bleed(dt)
	_pose()


## Follows stairs, attics and basements. Keeps the last height over a gap.
func _find_floor(dt: float) -> void:
	var at := sim.pos[&"Hips"] if mode == Mode.DEAD else global_position + Vector3(0, 0.6, 0)
	var q := PhysicsRayQueryParameters3D.create(at, at + Vector3(0, -3.0, 0), 1)
	var hit := sim.space.intersect_ray(q)
	if hit.is_empty():
		return
	sim.floor_y = hit.position.y
	global_position.y = move_toward(global_position.y, sim.floor_y, dt * 4.0)


## Metres from the player's eyes.
func _far_off() -> float:
	return Game.player.camera.global_position.distance_to(global_position) if Game.player else 0.0


## Bodies nobody is close to think and move less often.
func _rate() -> int:
	if target == null or not grips.is_empty():
		return 1
	var far := target.global_position.distance_to(global_position)
	if mode == Mode.DEAD and _still > 2.0:
		return 8
	if far > 15.0 or (mode == Mode.WAITING and far > 4.0):
		return 4
	return 2 if far > 8.0 else 1


func _pose() -> void:
	model.set_distance(_far_off())
	model.pose(sim.pos, _turns, _jaw)
	var look := 0.25
	if target and target.has_method("light_on") and sim.has(&"HeadTop"):
		look += 5.0 * target.light_on(sim.pos[&"Head"])
	for e in model.eyes:
		if is_instance_valid(e) and e.material_override is StandardMaterial3D:
			e.material_override.emission_energy_multiplier = look


func is_dead() -> bool:
	return mode == Mode.DEAD


func is_calm() -> bool:
	return mode == Mode.DEAD or mode == Mode.WAITING


func head_position() -> Vector3:
	return sim.pos[&"Head"]


# --- Deciding -----------------------------------------------------------------

func wake() -> void:
	if mode == Mode.WAITING:
		mode = Mode.HUNTING
		sim.muscle = 0.5
		Sfx.play(&"zombie_attack", sim.pos[&"Head"])


## A noise it can hear: it turns toward it, and wakes if it was waiting.
func hear(at: Vector3) -> void:
	if mode == Mode.DEAD:
		return
	_heard = at
	wake()


func _think(dt: float) -> void:
	if mode == Mode.DEAD:
		_speed = 0.0
		var moved := sim.pos[&"Chest"].distance_to(sim.prev[&"Chest"]) / sim._last_dt
		_still = _still + dt if moved < 0.05 else 0.0
		return
	sim.muscle = move_toward(sim.muscle, 1.0, dt * 0.9)
	var goal := target.global_position if target else global_position
	if is_blind() and mode != Mode.WAITING:
		# Without eyes it can only go where the last sound was.
		goal = _last_known
		if target and target.global_position.distance_to(global_position) < 0.9:
			goal = target.global_position
	else:
		_last_known = goal
	if _heard != Vector3.INF:
		goal = _heard
		_last_known = _heard
		if global_position.distance_to(_heard) < 1.2 or (target and target.global_position.distance_to(global_position) < 2.0):
			_heard = Vector3.INF
	var to := goal - global_position
	to.y = 0.0
	var far := to.length()
	if mode == Mode.WAITING:
		if playing_dead:
			sim.muscle = 0.0
			if target and far < 1.9 and _unwatched():
				playing_dead = false
				wake()
				sim.muscle = 0.1
		elif target and far < WAKE_DISTANCE:
			wake()
		return
	if mode == Mode.HUNTING and not _can_stand():
		mode = Mode.CRAWLING
		sim.muscle = 0.12
		Sfx.play(&"zombie_hurt", sim.pos[&"Head"])

	_heading = rotate_toward(_heading, atan2(to.x, to.z), dt * 1.6 * sim.muscle)
	global_rotation = Vector3(0, _heading, 0)
	var top := CRAWL_SPEED if mode == Mode.CRAWLING else WALK_SPEED
	if mode == Mode.HUNTING and not (wounds.leg_works("Left") and wounds.leg_works("Right")):
		top *= 0.55
	if missing.has(&"Organ_Heart"):
		top *= 0.7
	if mode == Mode.CRAWLING and not (wounds.arm_works("Left") or wounds.arm_works("Right")):
		top = 0.0
	if bound.has(&"ankles") and (bound.has(&"wrists") or bound.has(&"torso")):
		top = 0.0
	var held := not grips.is_empty()
	var want := 0.0 if far < 0.72 or held or sim.muscle < 0.6 else top
	_speed = move_toward(_speed, want, dt * 1.5)
	var move := global_basis.z * _speed * dt
	if sim.space:
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.3, 0),
			global_position + Vector3(0, 0.3, 0) + global_basis.z * 0.35, 1)
		if not sim.space.intersect_ray(q).is_empty():
			move = Vector3.ZERO
	global_position += move
	# Stay with the body when it has been dragged or knocked aside.
	var drift := sim.pos[&"Hips"] - global_position
	drift.y = 0.0
	if mode == Mode.CRAWLING:
		drift += global_basis.z * 0.3
	global_position += drift * minf(1.0, dt * 3.0) * (1.0 if held or sim.muscle < 0.7 else 0.15)
	_think_attack(dt, far)
	_next_noise -= dt
	if _next_noise <= 0.0:
		_next_noise = randf_range(3.0, 6.5)
		if can_call():
			Sfx.play(&"zombie_idle", sim.pos[&"Head"])


## True when the player is not looking at the body.
func _unwatched() -> bool:
	var eye: Node3D = target.camera if target is Player else target
	return (-eye.global_basis.z).dot((sim.pos[&"Chest"] - eye.global_position).normalized()) < 0.55


func _lost(kind: StringName) -> int:
	var n := 0
	for b in model.bits:
		if b.kind == kind and missing.has(b.name):
			n += 1
	return n


func is_blind() -> bool:
	return _lost(&"eye") >= 2


func can_bite() -> bool:
	return _lost(&"jaw") == 0


func can_call() -> bool:
	return can_bite() and not (missing.has(&"Organ_LungL") and missing.has(&"Organ_LungR"))


## How well a hand holds on, 0..1, by the fingers it has left.
func grip_of(side: String) -> float:
	if not wounds.arm_works(side) or bound.has(&"wrists") or bound.has(&"torso"):
		return 0.0
	var gone := 0
	for f in ZombieModel.FINGERS:
		var n := StringName("Part_" + side + f)
		if missing.has(n) or broken.has(n):
			gone += 1
	return 1.0 - gone / 5.0


func _can_stand() -> bool:
	if bound.has(&"ankles") or wounds.is_gone(&"LeftFoot") or wounds.is_gone(&"RightFoot"):
		return false
	return wounds.leg_works("Left") or wounds.leg_works("Right")


func _think_attack(dt: float, far: float) -> void:
	_jaw = move_toward(_jaw, 0.08, dt * 2.0)
	if target == null or far > REACH or sim.muscle < 0.6:
		_attack = maxf(0.0, _attack - dt)
		return
	var before := _attack
	_attack += dt
	if before < 0.7 and _attack >= 0.7 and can_call():
		Sfx.play(&"zombie_attack", sim.pos[&"Head"])
	if _attack > 0.7:
		_jaw = 0.5
	if _attack >= 1.15:
		_attack = -0.7
		var claws := maxf(grip_of("Left"), grip_of("Right"))
		if claws > 0.0:
			target.hurt(4.0 + 9.0 * claws, sim.pos[&"Head"])
		elif far < 0.85 and can_bite():
			target.hurt(17.0, sim.pos[&"Head"])


# --- Animation targets --------------------------------------------------------

func _animate(dt: float) -> void:
	for j in sim.pos:
		sim.strength[j] = 0.0 if mode == Mode.DEAD else 1.0
	if mode == Mode.DEAD:
		return
	for side in ["Left", "Right"]:
		if not wounds.leg_works(side):
			for end in ["LowerLeg", "Foot", "Toes"]:
				sim.strength[StringName(side + end)] = 0.0
	for g in grips.values():
		for j in sim.pos:
			if BodyPlan.is_under(j, _limb_root(g.part)):
				sim.strength[j] *= 0.3
	_gait += dt * _speed * (1.3 if mode == Mode.HUNTING else 1.0)
	var step := int(_gait * 2.0)
	if step != _steps:
		_steps = step
		_footstep()
	if mode == Mode.CRAWLING:
		_animate_crawl()
	else:
		_animate_stand()


func _footstep() -> void:
	Sfx.play(&"zombie_footstep", global_position, -6.0)


func _death_sound() -> void:
	Sfx.play(&"zombie_death", sim.pos[&"Neck"])


func _animate_stand() -> void:
	var t := _age
	var rest := model.rest
	var limp := 0.0 if wounds.leg_works("Left") and wounds.leg_works("Right") else 1.0
	var sway := sin(_gait * TAU) * 0.035 + sin(t * 0.7) * 0.012
	var waiting := mode == Mode.WAITING
	var hips := Vector3(sway, rest[&"Hips"].y - 0.055 - limp * 0.06 + absf(sin(_gait * TAU)) * 0.02, 0.0)
	var reach := clampf(_attack, 0.0, 1.0)
	var bend := 0.42 if waiting else 0.16 + limp * 0.12 + reach * 0.18
	var lean := Basis(Vector3.RIGHT, bend) * Basis(Vector3.BACK, sin(_gait * TAU) * 0.07 + 0.05)
	_torso_targets(hips, lean, -0.35 if waiting else 0.15 + sin(t * 1.9) * 0.06)
	var scale_by := _speed / WALK_SPEED
	for side in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		var p := fposmod(_gait + (0.0 if s > 0.0 else 0.5), 1.0)
		var z := lerpf(0.21, -0.21, p / 0.6) if p < 0.6 else lerpf(-0.21, 0.21, (p - 0.6) / 0.4)
		var lift := 0.0 if p < 0.6 else sin((p - 0.6) / 0.4 * PI) * 0.09
		var ankle := Vector3(rest[StringName(side + "UpperLeg")].x + 0.02 * s,
			rest[StringName(side + "Foot")].y + lift * scale_by, z * scale_by + 0.03 * s)
		_leg_targets(side, hips + lean * (rest[StringName(side + "UpperLeg")] - rest[&"Hips"]), ankle)
		var shoulder: Vector3 = hips + lean * (rest[StringName(side + "UpperArm")] - rest[&"Hips"])
		var hand := shoulder + Vector3(0.07 * s, -0.47, 0.13 + sin(_gait * TAU) * 0.08 * s)
		if bound.has(&"torso"):
			hand = shoulder + lean * Vector3(0.02 * s, -0.5, 0.0)
		elif not waiting:
			var wob := Vector3(sin(t * 1.3 + s), cos(t * 1.7 + s), 0) * 0.04
			hand = shoulder + Vector3(-0.03 * s, -0.14 - 0.10 * (1.0 + s * 0.6), 0.40) + wob
			if _attack > 0.0:
				var wind := smoothstep(0.0, 0.7, _attack)
				var hit := smoothstep(0.85, 1.05, _attack)
				hand = shoulder + Vector3(-0.05 * s, 0.16 * wind - 0.32 * hit, 0.33 - 0.12 * wind + 0.32 * hit)
		_arm_targets(side, shoulder, hand, Vector3(0.5 * s, -1.0, -0.3))


func _animate_crawl() -> void:
	var rest := model.rest
	var lean := Basis(Vector3.RIGHT, 1.32 + sin(_gait * TAU) * 0.05) * Basis(Vector3.UP, sin(_gait * TAU) * 0.18)
	var hips := Vector3(0, 0.15, -0.3)
	_torso_targets(hips, lean, -0.95)
	for side in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		for j in ["UpperLeg", "LowerLeg", "Foot", "Toes"]:
			var joint := StringName(side + j)
			_aim(joint, hips + lean * (rest[joint] - rest[&"Hips"]) * Vector3(1, 0.4, 1))
			if sim.has(joint) and j != "UpperLeg":
				sim.strength[joint] = 0.0
		var p := fposmod(_gait * 1.6 + (0.0 if s > 0.0 else 0.5), 1.0)
		var shoulder: Vector3 = hips + lean * (rest[StringName(side + "UpperArm")] - rest[&"Hips"])
		var z := lerpf(0.45, 0.02, p / 0.65) if p < 0.65 else lerpf(0.02, 0.45, (p - 0.65) / 0.35)
		var hand := Vector3(0.2 * s, 0.05 + (0.0 if p < 0.65 else sin((p - 0.65) / 0.35 * PI) * 0.16), shoulder.z + z)
		if _attack > 0.5:
			hand = shoulder + Vector3(-0.05 * s, 0.3, 0.4)
		_arm_targets(side, shoulder, hand, Vector3(s, 0.6, -0.4))


func _aim(joint: StringName, local: Vector3) -> void:
	if sim.has(joint):
		sim.target[joint] = global_transform * local


func _torso_targets(hips: Vector3, lean: Basis, nod: float) -> void:
	var rest := model.rest
	_aim(&"Hips", hips)
	for j: StringName in [&"Spine", &"Chest", &"UpperChest", &"Neck", &"Head",
			&"LeftUpperArm", &"RightUpperArm", &"LeftUpperLeg", &"RightUpperLeg"]:
		_aim(j, hips + lean * (rest[j] - rest[&"Hips"]))
	var skull := Basis(Vector3.RIGHT, nod) * lean if nod < 0.0 else lean * Basis(Vector3.RIGHT, -nod)
	if mode == Mode.WAITING:
		skull = lean * Basis(Vector3.RIGHT, 0.5)
	_aim(&"HeadTop", hips + lean * (rest[&"Head"] - rest[&"Hips"]) + skull * (rest[&"HeadTop"] - rest[&"Head"]))


func _leg_targets(side: String, hip: Vector3, ankle: Vector3) -> void:
	var r := model.rest
	var thigh := StringName(side + "UpperLeg")
	var shin := StringName(side + "LowerLeg")
	var foot := StringName(side + "Foot")
	var toes := StringName(side + "Toes")
	var bent := _two_bone(hip, ankle, r[thigh].distance_to(r[shin]), r[shin].distance_to(r[foot]), Vector3.BACK)
	_aim(thigh, hip)
	_aim(shin, bent[0])
	_aim(foot, bent[1])
	_aim(toes, bent[1] + (r[toes] - r[foot]))


func _arm_targets(side: String, shoulder: Vector3, hand: Vector3, pole: Vector3) -> void:
	var r := model.rest
	var upper := StringName(side + "UpperArm")
	var fore := StringName(side + "LowerArm")
	var wrist := StringName(side + "Hand")
	var tip := StringName(side + "HandEnd")
	var bent := _two_bone(shoulder, hand, r[upper].distance_to(r[fore]), r[fore].distance_to(r[wrist]), pole)
	_aim(upper, shoulder)
	_aim(fore, bent[0])
	_aim(wrist, bent[1])
	var flat: Vector3 = (bent[1] - bent[0]).normalized() + Vector3(0, -0.35, 0)
	_aim(tip, bent[1] + flat.normalized() * r[wrist].distance_to(r[tip]))


static func _two_bone(a: Vector3, c: Vector3, l1: float, l2: float, pole: Vector3) -> Array[Vector3]:
	var d := c - a
	var far := clampf(d.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.995)
	var dir := d.normalized()
	var along := (l1 * l1 - l2 * l2 + far * far) / (2.0 * far)
	var out := (pole - dir * pole.dot(dir)).normalized()
	return [a + dir * along + out * sqrt(maxf(0.0, l1 * l1 - along * along)), a + dir * far]


## World seconds in this step. Hands pass real seconds, which differ in slow motion.
func _step() -> float:
	return sim._last_dt


static func _side(joint: StringName) -> String:
	return "Left" if joint.begins_with("Left") else "Right"


# --- Blades -------------------------------------------------------------------

func _part_transform(joint: StringName) -> Transform3D:
	var b: Basis = _turns.get(joint, Basis.IDENTITY)
	return Transform3D(b, sim.pos[joint] - b * model.rest[joint])


## Moves a blade through the body for one step. It is never stopped or turned
## aside: whatever it passes through is cut. Returns how deep it went, 0..1.
func blade(source: int, base_was: Vector3, tip_was: Vector3, base: Vector3, tip: Vector3, dt: float) -> float:
	var travel := maxf(base.distance_to(base_was), tip.distance_to(tip_was))
	var deepest := 0.0
	var speed := travel / dt
	_cuts.clear()
	for joint in BodyPlan.PARTS:
		var end: StringName = BodyPlan.PARTS[joint][0]
		if not (sim.has(joint) and sim.has(end)) or wounds.is_gone(joint):
			continue
		var r: float = BodyPlan.PARTS[joint][1]
		var middle := sim.pos[joint].lerp(sim.pos[end], 0.5)
		if middle.distance_to(base.lerp(tip, 0.5)) > 0.55 + travel:
			_end_strip(source, joint)
			continue
		var now := _part_transform(joint).affine_inverse()
		var before := _was[joint].affine_inverse()
		var got := _blade_part(source, joint, model.rest[joint], model.rest[end], r,
			before * base_was, before * tip_was, now * base, now * tip, speed)
		deepest = maxf(deepest, got)
	for joint: StringName in _cuts:
		if wounds.slice(joint, _cuts[joint]):
			sever(joint)
	return deepest


## Everything here is in rest space, where the part does not move.
func _blade_part(source: int, joint: StringName, a: Vector3, b: Vector3, r: float,
		base0: Vector3, tip0: Vector3, base1: Vector3, tip1: Vector3, speed: float) -> float:
	const SAMPLES := 10
	var travel := maxf(base0.distance_to(base1), tip0.distance_to(tip1))
	var steps := clampi(ceili(travel / 0.012), 1, 24)
	var length := base1.distance_to(tip1)
	var force := clampf(0.4 + speed * 0.2, 0.4, 1.0)
	var deepest := 0.0
	var area := 0.0
	var brain_area := 0.0
	var knee_area := 0.0
	var touched := Vector3.ZERO
	var cut_at := Vector3.ZERO
	var stabbed := false
	var brain_r := BodyPlan.BRAIN_RADIUS
	for s in range(1, steps + 1):
		var t := float(s) / steps
		var u := float(s - 1) / steps
		var inside := 0
		var surface := Vector3.ZERO
		for k in SAMPLES + 1:
			var f := float(k) / SAMPLES
			var p := base0.lerp(base1, t).lerp(tip0.lerp(tip1, t), f)
			var axis := Geometry3D.get_closest_point_to_segment(p, a, b)
			var d := p.distance_to(axis)
			if d >= r:
				continue
			var was := base0.lerp(base1, u).lerp(tip0.lerp(tip1, u), f)
			var edge := (tip1 - base1).normalized()
			var side := (p - was) - edge * (p - was).dot(edge)
			var bit := side.length() * length / SAMPLES * force
			if inside == 0:
				surface = axis + (p - axis).normalized() * r
				cut_at = p
			inside += 1
			area += bit
			deepest = maxf(deepest, (r - d) / r)
			if joint == &"Head" and p.distance_to(model.brain_centre) < brain_r:
				brain_area += bit
				if k == SAMPLES and p.distance_to(model.brain_centre) < brain_r - 0.01:
					stabbed = true
			if joint.ends_with("LowerLeg") or joint.ends_with("UpperLeg"):
				var knee := model.rest[_side(joint) + "LowerLeg"]
				if absf(p.y - knee.y) < 0.10 and p.z < knee.z - 0.02:
					knee_area += bit
		if inside == 0:
			_end_strip(source, joint)
			continue
		touched = surface
		_strip(source, joint, surface, float(inside) / SAMPLES * length, force)
	if deepest == 0.0:
		return 0.0

	var world := _part_transform(joint)
	_first_contact(source, joint, world * touched, speed)
	var shove := world.basis * ((base1 + tip1) - (base0 + tip0)) * 0.5
	sim.push(joint, shove * 3.0, _step())
	if mode != Mode.DEAD:
		wake()
		sim.muscle = minf(sim.muscle, 0.85)
	if stabbed:
		wounds.stab_brain()
	if brain_area > 0.0:
		wounds.slice_brain(brain_area)
	if knee_area > 0.0:
		var shin := StringName(_side(joint) + "LowerLeg")
		if wounds.slice_knee(shin, knee_area):
			_add_wound(shin, model.rest[shin] + Vector3(-0.045, 0, -0.06), model.rest[shin] + Vector3(0.045, 0, -0.06), 0.014, 0.6)
			Sfx.play(&"flesh_tear", world * touched)
			sim.muscle = minf(sim.muscle, 0.25)
	_cut_joint(joint, cut_at, area)
	if wounds.dead():
		_die()
	return deepest


## Blade travel counts toward whichever end of the part it is nearer to.
func _cut_joint(joint: StringName, at: Vector3, area: float) -> void:
	var near := joint
	var end: StringName = BodyPlan.PARTS[joint][0]
	if BodyPlan.PARTS.has(end) and at.distance_to(model.rest[end]) < at.distance_to(model.rest[joint]):
		near = end
	# The neck belongs to no part of its own, so cuts there count for the head.
	if joint == &"UpperChest" and at.y > model.rest[&"Neck"].y - 0.01:
		near = &"Head"
	if joint == &"Head" and at.y > model.rest[&"Head"].y + 0.07:
		return
	if near == joint and not BodyPlan.PARTS[joint][2]:
		return
	# Neighbouring parts overlap at a joint, so the same travel is counted once.
	_cuts[near] = maxf(_cuts.get(near, 0.0), area)


func _first_contact(source: int, joint: StringName, at: Vector3, speed: float) -> void:
	var key := hash([source, joint])
	if _touching.has(key):
		return
	_touching[key] = true
	Sfx.play(&"knife_slice" if speed > 1.2 else &"knife_stab", at)
	Gore.spray(at, (at - sim.pos[joint]).normalized(), clampf(speed * 0.12, 0.1, 0.8))
	_bleeds.append({"joint": joint, "at": _part_transform(joint).affine_inverse() * at, "left": 9.0, "next": 0.2})


## Extends the cut along the exact path of the blade.
func _strip(source: int, joint: StringName, at: Vector3, depth: float, force: float) -> void:
	var key := hash([source, joint])
	var radius := clampf(0.005 + depth * 0.09 * force, 0.006, 0.017)
	var deep := clampf(depth * 5.0 * force, 0.15, 0.85)
	var strip: Dictionary = _strips.get(key, {})
	if strip.is_empty() or strip.from.distance_to(at) > 0.05:
		var from: Vector3 = strip.to if not strip.is_empty() and strip.to.distance_to(at) < 0.08 else at
		_strips[key] = {"from": from, "to": at, "slot": _add_wound(joint, from, at, radius, deep)}
	else:
		strip.to = at
		var mark: Dictionary = _marks[model.skins[joint]]
		var slot: int = strip.slot
		mark.a[slot].w = maxf(mark.a[slot].w, radius)
		mark.b[slot] = Vector4(at.x, at.y, at.z, maxf(mark.b[slot].w, deep))
		mark.dirty = true


func _end_strip(source: int, joint: StringName) -> void:
	var key := hash([source, joint])
	_strips.erase(key)
	_touching.erase(key)


# --- Wound marks on the skin --------------------------------------------------

func _add_wound(joint: StringName, a: Vector3, b: Vector3, radius: float, depth: float) -> int:
	if depth > 0.0:
		model.open()
	var skin := model.skins[joint]
	if not _marks.has(skin):
		_marks[skin] = {"a": [], "b": [], "next": 0, "dirty": false}
	var m := _marks[skin]
	var slot: int = m.next % MAX_WOUNDS
	m.next += 1
	if slot >= m.a.size():
		m.a.append(Vector4())
		m.b.append(Vector4())
	m.a[slot] = Vector4(a.x, a.y, a.z, radius)
	m.b[slot] = Vector4(b.x, b.y, b.z, depth)
	m.dirty = true
	return slot


func _flush_marks() -> void:
	# An untouched body is one mesh, so there is nothing to mark on its pieces yet.
	if model.whole.visible:
		return
	for skin in _marks:
		var m := _marks[skin]
		if not m.dirty:
			continue
		m.dirty = false
		var a := PackedVector4Array(m.a)
		var b := PackedVector4Array(m.b)
		a.resize(MAX_WOUNDS)
		b.resize(MAX_WOUNDS)
		for layer: MeshInstance3D in [skin, model.meat[skin]]:
			var mat: ShaderMaterial = layer.material_override
			mat.set_shader_parameter("wound_a", a)
			mat.set_shader_parameter("wound_b", b)
			mat.set_shader_parameter("wound_count", m.a.size())
		model.meat[skin].visible = true
		for under: MeshInstance3D in model.panels.get(skin, []):
			if is_instance_valid(under):
				under.visible = true
		_show_inside(skin)


## Bones and organs are only drawn once the part around them is open.
func _show_inside(skin: MeshInstance3D) -> void:
	for n in model.inside:
		if is_instance_valid(n) and not n.visible and model.skin_around(n) == skin:
			n.visible = true


## Every zombie arrives already damaged, with dried black wounds.
func _old_wounds() -> void:
	for i in 4:
		var joint: StringName = [&"Head", &"UpperChest", &"LeftUpperArm", &"RightUpperLeg",
			&"RightLowerArm", &"Chest"].pick_random()
		var p := BodyPlan.PARTS[joint]
		var a := model.rest[joint].lerp(model.rest[p[0]], randf_range(0.25, 0.75))
		var out: Vector3 = Vector3(randf_range(-0.6, 0.6), randf_range(-0.2, 0.2), 1.0).normalized() * p[1]
		_add_wound(joint, a + out, a + out + Vector3(randfn(0, 0.02), randfn(0, 0.03), 0), randf_range(0.008, 0.016), -0.3)
	var from := PackedVector4Array()
	var to := PackedVector4Array()
	for m in _marks.values():
		from.append_array(PackedVector4Array(m.a))
		to.append_array(PackedVector4Array(m.b))
	model.paint_old_wounds(from, to)


func _bleed(dt: float) -> void:
	_flush_marks()
	if wounds.mortal and mode != Mode.DEAD:
		for b in _bleeds:
			wounds.blood -= dt * (0.05 if b.get("stump", false) else 0.008)
		if missing.has(&"Organ_Heart") or (missing.has(&"Organ_LungL") and missing.has(&"Organ_LungR")):
			wounds.blood = 0.0
		if wounds.dead():
			_die()
	for i in range(_bleeds.size() - 1, -1, -1):
		var b := _bleeds[i]
		b.left -= dt
		b.next -= dt
		if b.left <= 0.0 or not sim.has(b.joint) or wounds.is_gone(b.joint) and not b.get("stump", false):
			_bleeds.remove_at(i)
			continue
		if b.next <= 0.0:
			var at: Vector3 = _part_transform(b.joint) * b.at
			# Arteries pulse hard, then fade to a drip.
			if b.get("stump", false) and b.left > 5.0:
				Gore.spray(at, (at - sim.pos[&"UpperChest"]).normalized(), 0.15 * (b.left - 4.0) / 5.0)
				b.next = 0.55
			else:
				Gore.drip(at)
				b.next = randf_range(0.3, 0.9)


# --- Fists and clubs ----------------------------------------------------------

## A round blunt thing moving from `was` to `now`. Returns hit speed, or 0.
func blunt(source: int, was: Vector3, now: Vector3, radius: float, heaviness: float, open_hand: bool, dt: float) -> float:
	var best: StringName = &""
	var best_gap := 0.0
	var point := now
	for joint in BodyPlan.PARTS:
		var end: StringName = BodyPlan.PARTS[joint][0]
		if not (sim.has(joint) and sim.has(end)) or wounds.is_gone(joint):
			continue
		var near := Geometry3D.get_closest_points_between_segments(was, now, sim.pos[joint], sim.pos[end])
		var gap: float = near[0].distance_to(near[1]) - radius - BodyPlan.PARTS[joint][1]
		if gap < best_gap:
			best_gap = gap
			best = joint
			point = near[0]
	var key := hash([source, &"blunt"])
	if best == &"":
		_touching.erase(key)
		return 0.0
	var swing := (now - was) / dt
	if _touching.has(key) or swing.length() < 1.4:
		return 0.0
	_touching[key] = true
	var speed := swing.length()
	var end: StringName = BodyPlan.PARTS[best][0]
	var punch := swing * (0.35 if open_hand else 0.6) * heaviness
	sim.push(best, punch * 0.7, _step())
	sim.push(end, punch, _step())
	if mode != Mode.DEAD:
		wake()
		sim.muscle = minf(sim.muscle, clampf(1.0 - speed * 0.13 * heaviness, 0.15, 0.9))
		_attack = minf(_attack, -0.2)
	if open_hand:
		Sfx.play(&"slap", point, linear_to_db(clampf(speed / 4.0, 0.3, 1.3)))
		if best == &"Head" and speed > 3.0:
			LimbItem.tooth(get_parent(), point, swing * 0.4 + Vector3.UP)
		return speed
	Sfx.play(&"punch", point, linear_to_db(clampf(speed / 4.0, 0.4, 1.4)))
	Gore.spray(point, swing.normalized(), clampf(speed * 0.05, 0.05, 0.4))
	if best == &"Head" and not wounds.dead():
		if wounds.bludgeon(speed, heaviness):
			var local := _part_transform(&"Head").affine_inverse() * point
			_add_wound(&"Head", local, local + Vector3(0, 0.02, 0), 0.034, 0.8)
			model.open_skull()
			Sfx.play(&"skull_crack", point)
			Gore.spray(point, swing.normalized(), 1.0)
			_die()
		elif wounds.skull > 0.35:
			var local := _part_transform(&"Head").affine_inverse() * point
			_add_wound(&"Head", local, local, 0.010, 0.2)
			Sfx.play(&"bone_break", point, -4.0)
	return speed


## A bullet drills a straight hole. Pistol and rifle rounds through the brain kill.
func shot(from: Vector3, to: Vector3, power: float) -> Vector3:
	var best: StringName = &""
	var near := INF
	var hit := Vector3.INF
	for joint in BodyPlan.PARTS:
		var end: StringName = BodyPlan.PARTS[joint][0]
		if not (sim.has(joint) and sim.has(end)) or wounds.is_gone(joint):
			continue
		var p := Geometry3D.get_closest_points_between_segments(from, to, sim.pos[joint], sim.pos[end])
		var r: float = BodyPlan.PARTS[joint][1]
		var miss := p[0].distance_to(p[1])
		if miss >= r:
			continue
		var at: Vector3 = p[0] - (to - from).normalized() * sqrt(r * r - miss * miss)
		if from.distance_to(at) < near:
			near = from.distance_to(at)
			best = joint
			hit = at
	if best == &"":
		return Vector3.INF
	wake()
	var dir := (to - from).normalized()
	var into := _part_transform(best).affine_inverse()
	var r: float = BodyPlan.PARTS[best][1]
	var a := into * hit
	var b := into * (hit + dir * r * 2.0)
	_add_wound(best, a, b, 0.007 + power * 0.011, 0.95)
	sim.push(best, dir * (1.0 + 4.0 * power), _step())
	sim.muscle = minf(sim.muscle, 1.0 - 0.6 * power)
	Gore.spray(hit, dir, 0.3 + power * 0.7)
	if best == &"Head":
		var brain := Geometry3D.get_closest_point_to_segment(model.brain_centre, a, b)
		if brain.distance_to(model.brain_centre) < BodyPlan.BRAIN_RADIUS:
			wounds.brain += 0.34 if power < 0.3 else 1.0
			Sfx.play(&"skull_crack", hit)
	elif BodyPlan.PARTS[best][2]:
		var end: StringName = BodyPlan.PARTS[best][0]
		var joint: StringName = best
		if BodyPlan.PARTS.has(end) and a.distance_to(model.rest[end]) < a.distance_to(model.rest[best]):
			joint = end
		if wounds.slice(joint, power * 0.7 * PI * r * r):
			sever(joint)
	if wounds.dead():
		_die()
	return hit


# --- Hands that hold and pull -------------------------------------------------

func grab(hand: Object, at: Vector3) -> bool:
	if _grab_bit(hand, at) or _grab_hole(hand, at):
		wake()
		return true
	return hold_part(hand, at)


## Takes hold of a whole part, never an organ or the edge of a wound. Hooks,
## nails and pitchforks use this.
func hold_part(hand: Object, at: Vector3) -> bool:
	var best: StringName = &""
	var best_gap := 0.075
	var t := 0.0
	for joint in BodyPlan.PARTS:
		var end: StringName = BodyPlan.PARTS[joint][0]
		if not (sim.has(joint) and sim.has(end)) or wounds.is_gone(joint):
			continue
		var on := Geometry3D.get_closest_point_to_segment(at, sim.pos[joint], sim.pos[end])
		var gap: float = on.distance_to(at) - BodyPlan.PARTS[joint][1]
		if gap < best_gap:
			best_gap = gap
			best = joint
			t = on.distance_to(sim.pos[joint]) / maxf(0.01, sim.pos[joint].distance_to(sim.pos[end]))
	if best == &"":
		return false
	grips[hand] = {"part": best, "a": best, "b": BodyPlan.PARTS[best][0], "t": clampf(t, 0.0, 1.0),
		"at": at, "off": at - sim.pos[best].lerp(sim.pos[BodyPlan.PARTS[best][0]], t), "turn": hand.global_basis.get_rotation_quaternion()}
	_restart_pull()
	wake()
	return true


func release(hand: Object) -> void:
	_picks.erase(hand)
	grips.erase(hand)
	_restart_pull()


func _restart_pull() -> void:
	for g in grips.values():
		g.start = g.at
		g.joint = _joint_to_tear(g)
		g.anchor = sim.pos[&"UpperChest"] if g.joint == &"" else sim.pos[BodyPlan.PARENT[g.joint]]
	# Hands on the same piece pull it the same way, along the line between them.
	for g in grips.values():
		var middle := Vector3.ZERO
		var n := 0
		for other in grips.values():
			if other.joint == g.joint:
				middle += other.start
				n += 1
		g.out = (middle / n - g.anchor).normalized()


## Nearest small piece in reach. Organs and ribs only through an open hole.
func _grab_bit(hand: Object, at: Vector3) -> bool:
	var best := {}
	var near := 0.05
	for b in model.bits:
		if missing.has(b.name) or wounds.is_gone(b.joint) or not is_instance_valid(b.mesh):
			continue
		if not sim.has(BodyPlan.PARTS[b.joint][0]):
			continue
		var centre := _part_transform(b.joint) * (b.centre as Vector3)
		var d := centre.distance_to(at)
		match b.kind:
			&"eye": d -= 0.012
			&"organ": d -= 0.055
			&"rib": d -= 0.02
			&"finger": d += 0.012
		if b.kind in [&"organ", &"rib"] and _hole_near(b.joint, at, 0.13, 0.03) < 0:
			continue
		if d < near:
			near = d
			best = b
	if best.is_empty():
		return false
	_picks[hand] = {"bit": best, "from": at, "hole": -1}
	Sfx.play(&"organ_squish", at, -3.0)
	return true


## Fingers pushed into a wound: pulling tears it wider.
func _grab_hole(hand: Object, at: Vector3) -> bool:
	for joint: StringName in [&"UpperChest", &"Chest", &"Spine"]:
		var slot := _hole_near(joint, at, 0.07, 0.004)
		if slot >= 0:
			_picks[hand] = {"bit": {}, "from": at, "hole": slot, "joint": joint,
				"radius": _marks[model.skins[joint]].a[slot].w}
			Sfx.play(&"organ_squish", at, -3.0)
			return true
	return false


## Index of a fresh wound of at least `wide` radius within `reach`, or -1.
func _hole_near(joint: StringName, at: Vector3, reach: float, wide: float) -> int:
	var skin := model.skins[joint]
	if not _marks.has(skin):
		return -1
	var p := _part_transform(joint).affine_inverse() * at
	var m := _marks[skin]
	for i in m.a.size():
		var a: Vector4 = m.a[i]
		var b: Vector4 = m.b[i]
		if b.w < 0.0 or a.w < wide:
			continue
		var on := Geometry3D.get_closest_point_to_segment(p, Vector3(a.x, a.y, a.z), Vector3(b.x, b.y, b.z))
		if on.distance_to(p) < reach:
			return i
	return -1


const PULL_OUT: Dictionary[StringName, float] = {
	&"eye": 0.10, &"finger": 0.10, &"jaw": 0.25, &"organ": 0.14, &"rib": 0.16}


func _update_picks() -> void:
	for hand: Node3D in _picks.keys():
		var p := _picks[hand]
		var pulled: float = hand.global_position.distance_to(p.from)
		if p.hole >= 0:
			var m := _marks[model.skins[p.joint]]
			m.a[p.hole].w = maxf(m.a[p.hole].w, minf(0.075, p.radius + pulled * 0.45))
			m.b[p.hole].w = 0.9
			m.dirty = true
			if pulled > 0.06 and not p.has("torn"):
				p.torn = true
				Sfx.play(&"flesh_tear", hand.global_position)
				Gore.spray(hand.global_position, Vector3.UP, 0.4)
			continue
		var bit: Dictionary = p.bit
		if missing.has(bit.name) or wounds.is_gone(bit.joint):
			_picks.erase(hand)
			continue
		var at := _part_transform(bit.joint) * (bit.centre as Vector3)
		sim.push(BodyPlan.PARTS[bit.joint][0], (hand.global_position - at) * 2.0, _step())
		if bit.kind == &"finger" and pulled > 0.04 and not broken.has(bit.name):
			broken[bit.name] = true
			Sfx.play(&"finger_snap", at)
		if hand.has_method("buzz"):
			hand.buzz(clampf(pulled / PULL_OUT[bit.kind], 0.1, 0.9), 0.03)
		if pulled < PULL_OUT[bit.kind]:
			continue
		_picks.erase(hand)
		take_out(bit, hand)


## Removes a small piece from the body. It ends up in `hand`, or on the floor.
func take_out(bit: Dictionary, hand: Object = null) -> BitItem:
	var at := _part_transform(bit.joint) * (bit.centre as Vector3)
	missing[bit.name] = true
	model.open()
	model.inside.erase(bit.mesh)
	model.eyes.erase(bit.mesh)
	if model.meat.has(bit.mesh):
		model.meat[bit.mesh].visible = false
	var title := String(bit.name)
	var with: Array[MeshInstance3D] = []
	match bit.kind:
		&"eye":
			_show_cap(&"LeftEye" if title == "Organ_EyeL" else &"RightEye")
		&"finger":
			var digit := StringName(title.trim_prefix("Part_"))
			_show_cap(digit)
			if model.cap_ends.has(digit):
				with.append(model.cap_ends[digit])
			var core: MeshInstance3D = model.skeleton.find_child("Bone_" + digit, true, false)
			if core:
				model.inside.erase(core)
				core.visible = false
		&"jaw":
			if title == "Bone_Jaw":
				# The skin has no separate jaw, so it tears away around the bone.
				var c: Vector3 = bit.centre
				_add_wound(&"Head", c + Vector3(-0.035, -0.015, 0.0), c + Vector3(0.035, -0.015, 0.0), 0.045, 0.9)
				for other: String in ["Bone_TeethLower", "Organ_Tongue"]:
					var part: MeshInstance3D = model.skeleton.find_child(other, true, false)
					if part:
						with.append(part)
	var item := BitItem.from_bit(self, bit, with)
	Sfx.play({&"eye": &"eye_pop", &"finger": &"finger_snap", &"rib": &"rib_pull", &"jaw": &"bone_break"}.get(bit.kind, &"flesh_tear"), at)
	Gore.spray(at, (at - sim.pos[bit.joint]).normalized(), 0.5)
	if bit.name == &"Organ_Heart":
		_bleeds.clear()
	sim.muscle = minf(sim.muscle, 0.5)
	if hand and hand.has_method("take"):
		hand.take(item)
	return item


## The limb a part belongs to, up to where it meets the torso.
static func _limb_root(part: StringName) -> StringName:
	while BodyPlan.PARTS.has(BodyPlan.PARENT.get(part, &"")) and BodyPlan.PARTS[BodyPlan.PARENT[part]][2]:
		part = BodyPlan.PARENT[part]
	return part


## A joint already cut deep gives first. Otherwise the limb goes at the top,
## or just below the other hand when that is holding the same limb higher up.
func _joint_to_tear(g: Dictionary) -> StringName:
	var part: StringName = g.part
	if not BodyPlan.PARTS[part][2]:
		return &""
	var brace: StringName = &""
	for other in grips.values():
		if other != g and other.part != part and BodyPlan.is_under(part, other.part):
			brace = other.part
	var pick: StringName = part
	var at := part
	while BodyPlan.PARTS.has(at) and BodyPlan.PARTS[at][2] and at != brace:
		if wounds.cut.get(at, 0.0) >= BodyPlan.PARTS[at][3] * 0.5:
			return at
		pick = at
		at = BodyPlan.PARENT[at]
	return pick


func _update_grips() -> void:
	sim.pins.clear()
	_update_picks()
	var torn: StringName = &""
	for hand in grips:
		var g := grips[hand]
		g.at = hand.global_position
		var held: Vector3 = g.at - g.off
		if mode != Mode.DEAD:
			# You can drag it around, but not hoist a struggling body into the air.
			held.y = minf(held.y, sim.target[g.a].lerp(sim.target[g.b], g.t).y + 0.10)
		sim.pins.append({"a": g.a, "b": g.b, "t": g.t, "at": held})
		if g.joint == &"":
			continue
		var out: Vector3 = g.out
		var pulled := maxf(0.0, (g.at - g.start).dot(out))
		# The other hand counts too when it drives the body the opposite way.
		for other in grips.values():
			if other != g and other.joint == &"":
				pulled += maxf(0.0, (other.start - other.at).dot(out))
		if g.joint == &"Head":
			pulled += g.turn.angle_to(hand.global_basis.get_rotation_quaternion()) * 0.12
		var before: float = wounds.tear.get(g.joint, 0.0)
		if target is Player:
			pulled *= target.power()
			target.tire(0.10 / 72.0)
		var off := wounds.pull(g.joint, pulled, grips.size())
		var after: float = wounds.tear.get(g.joint, 0.0)
		sim.set_gap(g.joint, 0.045 * clampf(after, 0.0, 1.0))
		if before < 0.3 and after >= 0.3:
			Sfx.play(&"flesh_tear", sim.pos[g.joint])
			Gore.spray(sim.pos[g.joint], out, 0.3)
		if before < 0.65 and after >= 0.65:
			Sfx.play(&"bone_break", sim.pos[g.joint])
			Gore.spray(sim.pos[g.joint], out, 0.5)
			_show_caps(g.joint, true)
		if after > before and hand.has_method("buzz"):
			hand.buzz(0.25 + 0.6 * after, 0.03)
		if off:
			torn = g.joint
	if torn != &"":
		Sfx.play(&"head_rip" if torn == &"Head" else &"flesh_tear", sim.pos[torn], 3.0)
		sever(torn)


# --- Coming apart -------------------------------------------------------------

func _show_cap(part: StringName) -> void:
	model.open()
	if model.caps.has(part):
		model.caps[part].visible = true


func _show_caps(part: StringName, both: bool) -> void:
	model.open()
	if model.caps.has(part):
		model.caps[part].visible = true
	if both and model.cap_ends.has(part):
		model.cap_ends[part].visible = true


func sever(part: StringName) -> LimbItem:
	if wounds.is_gone(part):
		return null
	_show_caps(part, true)
	var world := _part_transform(part)
	var at := sim.pos[part]
	var away := (sim.pos[BodyPlan.PARTS[part][0]] - at).normalized()
	_flush_marks()
	_pose()
	var limb := LimbItem.from_body(self, part, world)
	wounds.sever(part)
	sim.set_gap(part, 0.0)
	sim.remove(part)
	_bleeds.append({"joint": part, "at": model.rest[part], "left": 10.0, "next": 0.05, "stump": true})
	Gore.spray(at, away, 1.0)
	Sfx.play(&"bone_break", at)
	sim.muscle = minf(sim.muscle, 0.3)

	for hand in grips.keys():
		if BodyPlan.is_under(grips[hand].part, part):
			grips.erase(hand)
			if hand.has_method("take"):
				hand.take(limb)
	if limb.held_by == null:
		limb.linear_velocity = away * 1.2 + Vector3.UP * 0.6
		limb.angular_velocity = Vector3(randfn(0, 3), randfn(0, 3), randfn(0, 3))
	_restart_pull()
	debris.append(limb)
	while debris.size() > 10:
		var oldest: LimbItem = debris.pop_front()
		if is_instance_valid(oldest) and oldest.held_by == null and oldest.pack == null:
			oldest.queue_free()
	if wounds.dead():
		_die()
	return limb


func _die() -> void:
	if mode == Mode.DEAD:
		return
	mode = Mode.DEAD
	sim.muscle = 0.0
	_jaw = 0.25
	_death_sound()
	died.emit()
	get_tree().create_timer(2.5).timeout.connect(func() -> void:
		if is_instance_valid(self):
			Gore.pool(sim.pos[&"Chest"]))
