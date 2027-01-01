class_name Beast
extends Enemy
## Any four-legged animal. Walks, trots, gallops, sits, lies, eats and limps by
## placing its feet and solving the legs, so paws stay planted at every speed.
## Species scripts override _think() and set the wishes in `want`.

signal was_hit(by_blade: bool)

const LEGS := [&"LeftFront", &"RightFront", &"LeftHind", &"RightHind"]
const ROOT_OF := {&"LeftFront": &"LeftFrontUpper", &"RightFront": &"RightFrontUpper",
	&"LeftHind": &"LeftHindUpper", &"RightHind": &"RightHindUpper"}
## Where each leg is in the step cycle.
const WALK_BEAT := [0.25, 0.75, 0.0, 0.5]
const TROT_BEAT := [0.5, 0.0, 0.0, 0.5]
const GALLOP_BEAT := [0.55, 0.68, 0.0, 0.12]
const MAX_WOUNDS := 24

var shape: StringName = &"zombie_dog"
var health := 60.0
var armour := 1.0
var turn_speed := 5.0
var grain := 2.0
var hurt_sound := &"zombie_dog_hurt"

## Pose wishes, each eased toward: see _ready for the full list.
var want: Dictionary[StringName, float] = {}
var now: Dictionary[StringName, float] = {}
## World point the head turns to. INF looks ahead.
var look_at_point := Vector3.INF
var speed := 0.0
var dead := false
var limp_time := 0.0
## Flying through the air or stuck to something: feet are off the ground.
var airborne := false
var velocity := Vector3.ZERO
var gone: Dictionary[StringName, bool] = {}
var held_by: Node3D

var skeleton: Skeleton3D
var rest: Dictionary[StringName, Vector3] = {}
var skins: Dictionary[StringName, MeshInstance3D] = {}
var size := 1.0

var _caps: Dictionary[StringName, Array] = {}
var _turn: Dictionary[StringName, Basis] = {}
var _at: Dictionary[StringName, Vector3] = {}
var _place: Dictionary[StringName, Transform3D] = {}
var _was: Dictionary[StringName, Transform3D] = {}
var _index: Dictionary[StringName, int] = {}
var _cut: Dictionary[StringName, float] = {}
var _touching: Dictionary[int, bool] = {}
var _marks: Dictionary[MeshInstance3D, Dictionary] = {}
var _strips: Dictionary[int, Dictionary] = {}
var _cycle := 0.0
var _time := randf() * 50.0
var _look := Vector2.ZERO
var _heading := 0.0
var _owed := 0.0
var _tick := randi() % 8
var _brain := 0.0
var _last_step := 0
var _floor := 0.0
var _tumble := Basis.IDENTITY


func _ready() -> void:
	super._ready()
	_heading = global_rotation.y
	_floor = global_position.y
	for w: StringName in [&"sit", &"lie", &"crouch", &"eat", &"growl", &"wag", &"tail_up", &"ears_back", &"jaw",
			&"tilt", &"lean", &"scratch", &"paw", &"stretch", &"beg", &"roll", &"shake"]:
		want[w] = 0.0
		now[w] = 0.0
	var info: Dictionary = CreatureShapes.ALL[shape]
	for b: StringName in info.joints:
		rest[b] = info.joints[b]
	_caps.assign(info.capsules)
	size = rest[&"Hips"].y / 0.565
	_load()
	_pose(0.0)
	_was = _place.duplicate()


func _load() -> void:
	var path := "res://creatures/models/%s.glb" % shape
	var root: Node3D = load(path).instantiate()
	add_child(root)
	skeleton = root.find_children("*", "Skeleton3D", true, false)[0]
	for b in skeleton.get_bone_count():
		_index[StringName(skeleton.get_bone_name(b))] = b
	for n: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		var title := String(n.name)
		if not title.begins_with("Part_"):
			n.visible = false
			continue
		var old := n.get_active_material(0) as BaseMaterial3D
		n.mesh = ZombieModel.with_rest_positions(n.mesh)
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/flesh_intact.gdshader")
		mat.set_shader_parameter("noise_tex", ZombieModel.noise())
		mat.set_shader_parameter("has_albedo", true)
		mat.set_shader_parameter("albedo_tex", old.albedo_texture if old else null)
		mat.set_shader_parameter("grain_scale", grain)
		n.material_override = mat
		skins[StringName(title.trim_prefix("Part_"))] = n


# --- Each step ----------------------------------------------------------------

func _physics_process(dt: float) -> void:
	_owed += dt
	_tick += 1
	if _tick % _rate() != 0:
		return
	dt = _owed
	_owed = 0.0
	_time += dt
	limp_time = maxf(0.0, limp_time - dt)
	if dead:
		speed = move_toward(speed, 0.0, dt * 4.0)
	elif held_by == null:
		_think(dt)
	if airborne:
		_fly(dt)
	_was = _place.duplicate()
	_pose(dt)
	_flush_marks()


func _rate() -> int:
	if held_by or airborne or Game.player == null:
		return 1
	var far := Game.player.global_position.distance_to(global_position)
	if dead and now[&"roll"] > 1.45:
		return 12
	return 1 if far < 7.0 else 2 if far < 14.0 else 4


func _think(_dt: float) -> void:
	pass


func is_dead() -> bool:
	return dead


func head_position() -> Vector3:
	return _place[&"Head"] * (rest[&"Head"].lerp(nose_rest(), 0.3)) if _place.has(&"Head") else global_position


func nose_rest() -> Vector3:
	return _caps[&"Head"][1]


func mouth_position() -> Vector3:
	return _place[&"Jaw"] * (rest[&"Jaw"].lerp(nose_rest(), 0.75))


func ground_speed(at_run: float) -> float:
	var legs := 0
	for l: StringName in LEGS:
		if gone.has(ROOT_OF[l]):
			legs += 1
	return at_run * [1.0, 0.55, 0.28, 0.16, 0.0][legs] * (0.5 if limp_time > 0.0 else 1.0)


## Heads for a point and stops `stop` metres short. Returns the distance left.
func travel(goal: Vector3, pace: float, stop: float, dt: float) -> float:
	var to := goal - global_position
	to.y = 0.0
	var far := to.length()
	var go := far > stop
	if far > 0.05 and (go or far > 0.3):
		face(goal, dt)
	var ahead := Vector3(sin(_heading), 0, cos(_heading))
	var facing := ahead.dot(to.normalized()) if far > 0.05 else 1.0
	var aim := ground_speed(pace) * clampf((far - stop) * 2.5, 0.0, 1.0) * clampf(facing + 0.35, 0.1, 1.0) if go else 0.0
	speed = move_toward(speed, aim, dt * (7.0 if aim > speed else 11.0))
	var move := ahead * speed * dt
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 0.22 * size + 0.05, 0)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + ahead * (0.45 * size + speed * dt), 1))
	if not hit.is_empty():
		move = move.slide(hit.normal)
		move.y = 0.0
		_heading = rotate_toward(_heading, atan2(move.x, move.z), dt * turn_speed)
	global_position += move
	_stand(dt)
	return far


func face(goal: Vector3, dt: float) -> void:
	var to := goal - global_position
	_heading = rotate_toward(_heading, atan2(to.x, to.z), dt * turn_speed)
	global_rotation = Vector3(0, _heading, 0)


func halt(dt: float) -> void:
	speed = move_toward(speed, 0.0, dt * 9.0)
	_stand(dt)


func _stand(dt: float) -> void:
	var from := global_position + Vector3(0, 0.45, 0)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -2.5, 0), 1))
	if not hit.is_empty():
		_floor = hit.position.y
	global_position.y = move_toward(global_position.y, _floor, dt * 3.0)


## Leaves the ground so that it lands on `at` after `seconds`.
func leap(at: Vector3, seconds: float) -> void:
	airborne = true
	velocity = (at - global_position) / seconds + Vector3(0, 4.9 * seconds, 0)
	_heading = atan2(velocity.x, velocity.z)
	global_rotation = Vector3(0, _heading, 0)


func _fly(dt: float) -> void:
	var from := global_position
	velocity.y -= 9.8 * dt
	var to := from + velocity * dt
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3(0, 0.1, 0), to, 1))
	if not hit.is_empty():
		if hit.normal.y > 0.5:
			global_position = hit.position
			_floor = hit.position.y
			airborne = false
			_tumble = Basis.IDENTITY
			landed(velocity.length())
			velocity = Vector3.ZERO
			return
		velocity = velocity.bounce(hit.normal) * 0.25
		to = from
	global_position = to


func landed(_hit_speed: float) -> void:
	pass


# --- Pose ---------------------------------------------------------------------

func _ease(dt: float) -> void:
	for w in want:
		now[w] = lerpf(now[w], want[w], 1.0 - exp(-dt * (4.0 if w in [&"sit", &"lie", &"stretch"] else 9.0)))


func _pose(dt: float) -> void:
	_ease(dt)
	var tall := rest[&"Hips"].y
	var pace := speed / maxf(0.05, size)
	var run := smoothstep(2.6, 4.2, pace)
	var trot := smoothstep(1.3, 2.0, pace) * (1.0 - run)
	var stride := lerpf(0.55, 1.75, clampf(pace / 5.5, 0.0, 1.0)) * size
	var planted := lerpf(0.64, 0.34, clampf(pace / 5.0, 0.0, 1.0))
	_cycle += dt * speed / maxf(0.01, stride)
	var moving := smoothstep(0.02, 0.35, pace)
	var beat := _cycle * TAU
	var step := int(_cycle * 2.0)
	if step != _last_step:
		_last_step = step
		footfall(pace)

	var breath := sin(_time * (2.2 + 5.0 * clampf(pace, 0.0, 1.0))) * 0.006 * size * (0.0 if dead else 1.0)
	var fold := maxf(now[&"lie"], 0.0)
	var drop_hind := tall * (now[&"crouch"] * 0.22 + now[&"sit"] * 0.63 + fold * 0.74) - breath
	var drop_front := tall * (now[&"crouch"] * 0.26 + fold * 0.72 + now[&"eat"] * 0.27 + now[&"stretch"] * 0.45) - breath
	drop_hind += tall * 0.10 * (float(_bad(&"LeftHind")) + float(_bad(&"RightHind"))) * (1.0 - now[&"sit"])
	drop_front += tall * 0.12 * (float(_bad(&"LeftFront")) + float(_bad(&"RightFront")))
	# Sitting up on the haunches with both front paws off the ground.
	drop_front -= tall * now[&"beg"] * 0.55
	drop_hind += tall * now[&"beg"] * 0.55
	var bounce := (absf(sin(beat)) * 0.022 * trot + absf(sin(beat * 2.0)) * 0.008 * (1.0 - run)) * moving * size
	var rock := sin(beat) * 0.06 * run * size
	var sway := sin(beat) * 0.016 * (1.0 - run) * moving * size
	var hips := rest[&"Hips"] + Vector3(sway + now[&"lean"] * 0.05 * size, -drop_hind + bounce + rock, now[&"sit"] * 0.03 * size)
	var chest := rest[&"Chest"] + Vector3(-sway + now[&"lean"] * 0.07 * size, -drop_front + bounce - rock, 0)
	var line := (chest - hips).normalized()
	var was := (rest[&"Chest"] - rest[&"Hips"]).normalized()
	var body := Basis(Quaternion(was, line)) * Basis(Vector3.BACK, now[&"lean"] * -0.22 + sin(beat) * 0.05 * moving * (1.0 - run))
	var flex := (sin(beat - 0.9) * 0.30 * run) + now[&"growl"] * 0.05
	var bend := clampf(_look.x * 0.16, -0.25, 0.25) + sin(beat) * 0.07 * moving * (1.0 - run)
	var shiver := sin(_time * 46.0) * 0.30 * now[&"shake"]
	_turn[&"Hips"] = body * Basis(Vector3.UP, -bend) * Basis(Vector3.RIGHT, -flex) * Basis(Vector3.BACK, shiver)
	_turn[&"Spine"] = body * Basis(Vector3.BACK, shiver * 0.5)
	_turn[&"Chest"] = body * Basis(Vector3.UP, bend) * Basis(Vector3.RIGHT, flex * 0.7) * Basis(Vector3.BACK, -shiver)
	_at[&"Hips"] = hips
	_hang(&"Spine", &"Hips")
	_hang(&"Chest", &"Spine")
	_hang(&"Neck", &"Chest")

	# Head: turned toward what it watches, whatever the body does.
	var aim := Vector2.ZERO
	if look_at_point != Vector3.INF and not dead:
		var to := (global_transform * Transform3D(_tumble, Vector3.ZERO)).affine_inverse() * look_at_point - (rest[&"Head"] + Vector3(0, -drop_front * 0.8, 0))
		aim = Vector2(clampf(atan2(to.x, to.z), -1.35, 1.35), clampf(-atan2(to.y, Vector2(to.x, to.z).length()), -1.0, 0.9))
	_look = _look.lerp(aim, 1.0 - exp(-dt * 7.0))
	var gulp := sin(_time * 11.0) * 0.10 * now[&"eat"]
	var low := now[&"growl"] * 0.55 + now[&"eat"] * 1.15 + now[&"crouch"] * 0.25 + run * 0.28 + fold * 0.18 + gulp
	var level := body.slerp(Basis.IDENTITY, 0.75)
	_turn[&"Neck"] = level * Basis(Vector3.UP, _look.x * 0.5) * Basis(Vector3.RIGHT, _look.y * 0.45 + low - now[&"beg"] * 0.25 + sin(beat * 2.0) * 0.04 * moving)
	_hang(&"Head", &"Neck")
	var nod := _look.y * 0.9 + now[&"eat"] * 1.0 - now[&"growl"] * 0.05 + gulp
	_turn[&"Head"] = Basis(Vector3.UP, _look.x + shiver * 1.2) * Basis(Vector3.RIGHT, nod) * Basis(Vector3.BACK, now[&"tilt"] * 0.42 + shiver)
	_hang(&"Jaw", &"Head")
	var chew := maxf(0.0, sin(_time * 12.0)) * 0.35 * now[&"eat"]
	_turn[&"Jaw"] = _turn[&"Head"] * Basis(Vector3.RIGHT, 0.03 + now[&"jaw"] * 0.62 + chew + now[&"growl"] * 0.10)
	for s in [["Left", 1.0], ["Right", -1.0]]:
		var ear := StringName(s[0] + "Ear")
		_hang(ear, &"Head")
		var flick := maxf(0.0, sin(_time * 1.7 + s[1] * 2.0) - 0.93) * 5.0
		_turn[ear] = _turn[&"Head"] * Basis(Vector3.RIGHT, -now[&"ears_back"] * 1.05) * Basis(Vector3.BACK, -s[1] * (now[&"ears_back"] * 0.35 + flick * 0.5))

	# Tail: a whip that lags behind its own root.
	var wag := now[&"wag"]
	for i in 3:
		var bone: StringName = [&"Tail1", &"Tail2", &"Tail3"][i]
		_hang(bone, [&"Hips", &"Tail1", &"Tail2"][i])
		var swing := sin(_time * (5.0 + 9.0 * wag) - i * 0.7) * (0.05 + 0.55 * wag) + sin(beat - i * 0.6) * 0.12 * moving
		var base: Basis = _turn[&"Hips"] if i == 0 else _turn[[&"", &"Tail1", &"Tail2"][i]]
		_turn[bone] = base * Basis(Vector3.UP, swing) * Basis(Vector3.RIGHT, (now[&"tail_up"] * 0.95 - now[&"ears_back"] * 0.3 - now[&"sit"] * 0.25 + run * 0.5) * (1.0 if i == 0 else 0.35))

	for i in 4:
		_leg(i, pace, stride, planted, trot, run, moving)

	if dead and not airborne:
		_tumble = Basis(Vector3.BACK, now[&"roll"])
	skeleton.transform = Transform3D(_tumble, _tumble_lift())
	for b in _index:
		if not _turn.has(b):
			continue
		var i := _index[b]
		var up := skeleton.get_bone_parent(i)
		var above: Basis = _turn[StringName(skeleton.get_bone_name(up))] if up >= 0 else Basis.IDENTITY
		skeleton.set_bone_pose_rotation(i, (above.transposed() * _turn[b]).get_rotation_quaternion())
	skeleton.set_bone_pose_position(_index[&"Hips"], hips)
	var world := skeleton.global_transform
	for b in _turn:
		_place[b] = world * Transform3D(_turn[b], _at[b] - _turn[b] * rest[b])


func _tumble_lift() -> Vector3:
	# A body on its side rests on its ribs instead of sinking through the floor.
	return Vector3(0, absf(sin(now[&"roll"])) * 0.085 * size, 0) if dead else Vector3.ZERO


func _hang(bone: StringName, from: StringName) -> void:
	_at[bone] = _at[from] + _turn[from] * (rest[bone] - rest[from])


func _bad(leg: StringName) -> bool:
	return gone.has(ROOT_OF[leg]) or _cut.get(ROOT_OF[leg], 0.0) > 0.55


func _leg(i: int, pace: float, stride: float, planted: float, trot: float, run: float, moving: float) -> void:
	var leg: StringName = LEGS[i]
	var front := i < 2
	var s := 1.0 if i % 2 == 0 else -1.0
	var upper := StringName(leg + "Upper")
	var lower := StringName(leg + "Lower")
	var third := StringName(leg + ("Paw" if front else "Hock"))
	var foot_bone: StringName = third if front else StringName(leg + "Paw")
	_hang(upper, &"Chest" if front else &"Hips")
	var toe: Vector3 = rest[foot_bone]
	var p := fposmod(_cycle + lerpf(lerpf(WALK_BEAT[i], TROT_BEAT[i], trot), GALLOP_BEAT[i], run), 1.0)
	var half := stride * planted * 0.5
	var z := 0.0
	var lift := 0.0
	if p < planted:
		z = lerpf(half, -half, p / planted)
	else:
		var q := (p - planted) / (1.0 - planted)
		z = lerpf(-half, half, smoothstep(0.0, 1.0, q))
		lift = sin(q * PI) * lerpf(0.07, 0.20, clampf(pace / 5.0, 0.0, 1.0)) * size
	var foot := toe + Vector3(0, lift * moving, z * moving)
	var droop := lift * moving / size * (3.2 if front else 2.2)
	# Folded and special poses move the foot itself.
	var fold := now[&"lie"]
	if front:
		foot += Vector3(0.02 * s, -0.05, 0.16) * size * fold
		droop -= 1.1 * fold
		foot.z += now[&"stretch"] * 0.16 * size
		foot = foot.lerp(Vector3(toe.x * 0.8, 0.50 * size, toe.z + 0.02 * size), now[&"beg"])
		droop += now[&"beg"] * 1.5
		if i == 1:
			# A raised paw, for a shake or a beg.
			foot = foot.lerp(Vector3(toe.x, 0.36 * size, toe.z + 0.24 * size), now[&"paw"])
	else:
		var tuck := maxf(maxf(now[&"sit"], fold), now[&"beg"])
		foot += Vector3(0.035 * s, 0.0, 0.15) * size * tuck
		droop -= 1.05 * tuck
		if i == 2 and now[&"scratch"] > 0.01:
			# Kicks at the air while you scratch its good ear.
			foot += Vector3(0.05, 0.13 + sin(_time * 30.0) * 0.05, 0.10) * size * now[&"scratch"]
	if _bad(leg):
		foot += Vector3(0, 0.10, -0.04 if front else 0.06) * size
		droop += 0.5
	elif limp_time > 0.0 and i == 1:
		foot.y += 0.07 * size
	if airborne:
		foot += Vector3(0, 0.10, 0.24 if front else -0.26) * size
	if dead:
		foot = toe + Vector3(0, 0.05, 0.10 if front else -0.06) * size
	# The foot segment keeps its rest angle, pitched by `droop`; the two bones above solve to meet it.
	var pitch := Basis(Vector3.RIGHT, droop if front else droop * 0.8)
	var joint := foot
	if not front:
		joint = foot + pitch * (rest[third] - rest[foot_bone])
	var a: Vector3 = _at[upper]
	var l1 := rest[upper].distance_to(rest[lower])
	var l2 := rest[lower].distance_to(rest[third])
	var bent := Zombie._two_bone(a, joint, l1, l2, Vector3(0.12 * s, 0.0, -1.0 if front else 1.0))
	_turn[upper] = Basis(Quaternion((rest[lower] - rest[upper]).normalized(), (bent[0] - a).normalized()))
	_at[lower] = bent[0]
	_turn[lower] = Basis(Quaternion((rest[third] - rest[lower]).normalized(), (bent[1] - bent[0]).normalized()))
	_at[third] = bent[1]
	_turn[third] = pitch
	if not front:
		_hang(foot_bone, third)
		_turn[foot_bone] = Basis(Vector3.RIGHT, maxf(0.0, droop) * 1.3)


func footfall(pace: float) -> void:
	if size > 0.3 and pace > 0.3:
		Sfx.play(&"zombie_footstep", global_position, -20.0 + minf(pace, 4.0) * 2.0, 0.25)


# --- Being hurt ---------------------------------------------------------------

func part_of(bone: StringName) -> StringName:
	if skins.size() == 1:
		return skins.keys()[0]
	var b := String(bone)
	if b in ["Head", "Jaw"]:
		return &"Head"
	if b.begins_with("Tail"):
		return &"Tail1"
	for side in ["Left", "Right"]:
		for pair in [["Ear", "Ear"], ["Front", "FrontUpper"], ["Hind", "HindUpper"]]:
			if b.begins_with(side + pair[0]):
				return StringName(side + pair[1])
	return &"Torso"


func _solid(bone: StringName) -> bool:
	return _place.has(bone) and not gone.has(part_of(bone))


func blade(source: int, base_was: Vector3, tip_was: Vector3, base: Vector3, tip: Vector3, dt: float) -> float:
	var travel_by := maxf(base.distance_to(base_was), tip.distance_to(tip_was))
	if base.lerp(tip, 0.5).distance_to(global_position + Vector3(0, 0.3 * size, 0)) > 1.1 * size + 0.3 + travel_by:
		return 0.0
	var fastness := travel_by / dt
	var deepest := 0.0
	var steps := clampi(ceili(travel_by / (0.012 * maxf(0.3, size))), 1, 20)
	for bone in _caps:
		if not _solid(bone):
			continue
		var c := _caps[bone]
		var r: float = c[2]
		var inv := _place[bone].affine_inverse()
		var inv_was := _was[bone].affine_inverse() if _was.has(bone) else inv
		var b0 := inv_was * base_was
		var t0 := inv_was * tip_was
		var b1 := inv * base
		var t1 := inv * tip
		var deep := 0.0
		var area := 0.0
		var skin := Vector3.ZERO
		for s in range(1, steps + 1):
			var f := float(s) / steps
			var g := float(s - 1) / steps
			for k in 9:
				var h := k / 8.0
				var p := b0.lerp(b1, f).lerp(t0.lerp(t1, f), h)
				var axis := Geometry3D.get_closest_point_to_segment(p, c[0], c[1])
				var d := p.distance_to(axis)
				if d >= r:
					continue
				if deep == 0.0:
					skin = axis + (p - axis).normalized() * r
				deep = maxf(deep, (r - d) / r)
				area += p.distance_to(b0.lerp(b1, g).lerp(t0.lerp(t1, g), h)) * b1.distance_to(t1) / 8.0
		var key := hash([source, bone])
		if deep == 0.0:
			_strips.erase(key)
			_touching.erase(key)
			continue
		deepest = maxf(deepest, deep)
		if not _touching.has(key):
			_touching[key] = true
			Sfx.play(&"knife_slice" if fastness > 1.2 else &"knife_stab", _place[bone] * skin)
			Gore.spray(_place[bone] * skin, (tip - tip_was).normalized(), clampf(fastness * 0.1, 0.1, 0.7))
		_slash(key, bone, skin, r)
		var share := area / (PI * r * r)
		if bone == &"Head" and deep > 0.45:
			_brain += share * 1.1 + (0.5 if fastness > 0.8 else 0.0)
		_damage(share * 16.0, true)
		var part := part_of(bone)
		if part != &"Torso" and not gone.has(part):
			_cut[part] = _cut.get(part, 0.0) + share
			if _cut[part] >= (1.5 if part == &"Head" else 1.0):
				sever(part)
	if _brain >= 1.0:
		die()
	return deepest


func blunt(source: int, was: Vector3, at: Vector3, radius: float, heaviness: float, open_hand: bool, dt: float) -> float:
	var bone := nearest_bone(at, radius)
	var key := hash([source, &"blunt"])
	if bone == &"":
		_touching.erase(key)
		return 0.0
	var swing := (at - was) / dt
	if open_hand and touched(bone, source, at, swing, dt):
		return 0.0
	if _touching.has(key) or swing.length() < 1.6:
		return 0.0
	_touching[key] = true
	var power := swing.length()
	Sfx.play(&"slap" if open_hand else &"punch", at, linear_to_db(clampf(power / 4.0, 0.3, 1.3)))
	Gore.spray(at, swing.normalized(), 0.15)
	if bone == &"Head" and not open_hand:
		_brain += power * 0.055 * heaviness
	_damage(power * 2.6 * heaviness * (0.3 if open_hand else 1.0), false)
	knocked(swing * heaviness)
	if _brain >= 1.0:
		Sfx.play(&"skull_crack", at)
		die()
	return power


## A calm open palm on the body. Return true to treat it as a touch, not a hit.
func touched(_bone: StringName, _source: int, _at_point: Vector3, _swing: Vector3, _dt: float) -> bool:
	return false


func knocked(swing: Vector3) -> void:
	if held_by == null and not airborne and size < 0.6 and swing.length() > 2.5:
		airborne = true
		velocity = swing * 0.5 + Vector3.UP * 1.6


func shot(from: Vector3, to: Vector3, power: float) -> Vector3:
	var best := &""
	var hit := Vector3.INF
	for bone in _caps:
		if not _solid(bone):
			continue
		var c := _caps[bone]
		var p := Geometry3D.get_closest_points_between_segments(from, to, _place[bone] * c[0], _place[bone] * c[1])
		if p[0].distance_to(p[1]) < c[2] and from.distance_to(p[0]) < from.distance_to(hit):
			hit = p[0]
			best = bone
	if best == &"":
		return hit
	var dir := (to - from).normalized()
	var local := _place[best].affine_inverse() * hit
	_mark(best, local - dir * 0.02, local + dir * 0.02, 0.010 * size + power * 0.012, 0.9)
	Gore.spray(hit, dir, 0.3 + 0.6 * power)
	_damage(70.0 * power, false)
	if best == &"Head":
		_brain += 1.0 if power > 0.3 else 0.4
	var part := part_of(best)
	if part != &"Torso" and part != &"Head" and not gone.has(part):
		_cut[part] = _cut.get(part, 0.0) + power
		if _cut[part] >= 1.0:
			sever(part)
	if _brain >= 1.0:
		die()
	return hit


func burn(amount: float) -> void:
	_damage(amount * 10.0, false)


func _damage(amount: float, by_blade: bool) -> void:
	if dead or amount <= 0.0:
		return
	health -= amount * armour
	was_hit.emit(by_blade)
	if health <= 0.0:
		die()
	elif amount > 0.6 and not _touching.has(-1):
		_touching[-1] = true
		Sfx.play(hurt_sound, global_position)
		get_tree().create_timer(0.8).timeout.connect(func() -> void: _touching.erase(-1))


func die() -> void:
	if dead:
		return
	dead = true
	let_go_of_hand()
	look_at_point = Vector3.INF
	for w in want:
		want[w] = 0.0
	want[&"roll"] = 1.5 if randf() < 0.5 else -1.5
	want[&"lie"] = 1.0
	want[&"jaw"] = 0.6
	want[&"stretch"] = 0.3
	Sfx.play(hurt_sound, global_position, 2.0)
	died.emit()


## The closest body part whose surface is within `reach` of a point.
func nearest_bone(at: Vector3, reach: float) -> StringName:
	var best := &""
	var gap := reach
	for bone in _caps:
		if not _solid(bone):
			continue
		var c := _caps[bone]
		var a := _place[bone] * (c[0] as Vector3)
		var b := _place[bone] * (c[1] as Vector3)
		var d: float = Geometry3D.get_closest_point_to_segment(at, a, b).distance_to(at) - c[2]
		if d < gap:
			gap = d
			best = bone
	return best


## Takes a part off and returns it as something you can pick up.
func sever(part: StringName) -> Item:
	if gone.has(part) or not skins.has(part):
		return null
	var scrap := Scrap.from_part(self, part)
	gone[part] = true
	skins[part].visible = false
	var cap: MeshInstance3D = skeleton.find_child("Cap_" + part, true, false)
	if cap:
		cap.visible = true
	var at: Vector3 = _place[part] * rest[part]
	Gore.spray(at, Vector3.UP, 0.8 * minf(1.0, size + 0.3))
	Sfx.play(&"bone_break", at, -4.0)
	scrap.linear_velocity = Vector3(randfn(0, 0.7), 1.4, randfn(0, 0.7))
	if part == &"Head":
		die()
	else:
		_damage(8.0, true)
	return scrap


# --- Wound marks --------------------------------------------------------------

func _slash(key: int, bone: StringName, at: Vector3, r: float) -> void:
	var strip: Dictionary = _strips.get(key, {})
	if strip.is_empty() or strip.from.distance_to(at) > 0.06 * size:
		var from: Vector3 = strip.to if not strip.is_empty() and strip.to.distance_to(at) < 0.1 * size else at
		_strips[key] = {"from": from, "to": at, "slot": _mark(bone, from, at, clampf(r * 0.16, 0.003, 0.014), 0.7)}
	else:
		strip.to = at
		var m := _marks[skins[part_of(bone)]]
		m.b[strip.slot] = Vector4(at.x, at.y, at.z, 0.7)
		m.dirty = true


func _mark(bone: StringName, a: Vector3, b: Vector3, radius: float, depth: float) -> int:
	var skin := skins[part_of(bone)]
	if not _marks.has(skin):
		_marks[skin] = {"a": [], "b": [], "next": 0, "dirty": false}
		(skin.material_override as ShaderMaterial).shader = load("res://shaders/flesh.gdshader")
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
	for skin in _marks:
		var m := _marks[skin]
		if not m.dirty:
			continue
		m.dirty = false
		var a := PackedVector4Array(m.a)
		var b := PackedVector4Array(m.b)
		a.resize(MAX_WOUNDS)
		b.resize(MAX_WOUNDS)
		var mat: ShaderMaterial = skin.material_override
		mat.set_shader_parameter("wound_a", a)
		mat.set_shader_parameter("wound_b", b)
		mat.set_shader_parameter("wound_count", m.a.size())


# --- In your hand -------------------------------------------------------------

func let_go_of_hand() -> void:
	if held_by:
		if held_by is Hand and held_by.gripping == self:
			held_by.gripping = null
		held_by = null


## Drops out of the hand with the hand's own speed.
func throw_from(hand: Object) -> void:
	held_by = null
	airborne = true
	velocity = hand.velocity if hand is Hand else Vector3.ZERO


# --- Seeing the world ---------------------------------------------------------

## The nearest loose food of these kinds that the animal could reach.
func find_food(kinds: Array, reach: float) -> Item:
	var best: Item = null
	for i: Node in get_tree().get_nodes_in_group("food"):
		if i is Item and i.held_by == null and i.pack == null and i.is_inside_tree() and i.get_meta("food_kind", "") in kinds:
			var d: float = i.global_position.distance_to(global_position)
			if d < reach and absf(i.global_position.y - global_position.y) < 1.0:
				reach = d
				best = i
	return best
