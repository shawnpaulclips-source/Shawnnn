class_name Person
extends Node3D
## A living person in the opening. Walks, sits, looks, talks and reaches by
## posing the skeleton directly, so every figure shares one set of moves.

signal arrived

enum Pose { STAND, SIT, SLUMP, LEAN }

const WALK := 1.45

var kind := ""
var skeleton: Skeleton3D
var pose := Pose.STAND
## Look at this node, or at `look_point` when it is not INF.
var look_node: Node3D
var look_point := Vector3.INF
## 0..1. Set by whoever plays this person's lines.
var talking := 0.0
## Hand targets in world space, per side: {at, fingers, palm}. Empty means relaxed.
var hand_goal: Array[Dictionary] = [{}, {}]
var speed := WALK
var breath := 1.0
## Turns the head this much further, in radians, on top of looking.
var head_turn := Vector3.ZERO
var sway_at := 0.0

var _path: Array[Vector3] = []
var _face := INF
var _gait := 0.0
var _pace := 0.0
var _time := 0.0
var _rest: Dictionary[StringName, Transform3D] = {}
var _bone: Dictionary[StringName, int] = {}
var _turn: Dictionary[StringName, Basis] = {}
var _look := Vector2.ZERO
var _reach: Array[float] = [0.0, 0.0]
var _hand_at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _palm_frame: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var _hand_turn: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var _step := 0
var _blink := 2.0


static func make(who: String) -> Person:
	var p := Person.new()
	p.kind = who
	p.name = who.to_pascal_case()
	return p


func _ready() -> void:
	var body: Node3D = load("res://opening/models/%s.glb" % kind).instantiate()
	add_child(body)
	skeleton = body.find_children("*", "Skeleton3D", true, false)[0]
	for i in skeleton.get_bone_count():
		var title := StringName(skeleton.get_bone_name(i))
		_bone[title] = i
		_rest[title] = skeleton.get_bone_global_rest(i)
	for m: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		m.extra_cull_margin = 0.6
		for s in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(s) as StandardMaterial3D
			if mat and mat.resource_name == "Cloth":
				mat.vertex_color_use_as_albedo = true
				mat.albedo_texture = load("res://opening/textures/camo.png")
				mat.normal_enabled = true
				mat.normal_texture = load("res://opening/textures/camo_n.png")
				mat.albedo_color = Color(1.9, 1.9, 1.8)
			elif mat and mat.resource_name == "Skin":
				mat.metallic_specular = 0.35
	for side in 2:
		var l := _side(side)
		var fingers := (_rest[l + "MiddleProximal"].origin - _rest[l + "Hand"].origin).normalized()
		var across := _rest[l + "LittleProximal"].origin - _rest[l + "IndexProximal"].origin
		var palm := fingers.cross(across).normalized() * (-1.0 if side == 0 else 1.0)
		_palm_frame[side] = Basis(palm.cross(fingers).normalized(), fingers, palm)
		curl(side, 0.3)
	_time = randf() * 10.0
	_apply(1.0)


static func _side(side: int) -> String:
	return "Left" if side == 0 else "Right"


## Closes the fingers. 0 flat, 1 fist.
func curl(side: int, amount: float) -> void:
	var l := _side(side)
	var axis := _palm_frame[side].y.cross(_palm_frame[side].z)
	for f: String in ["Index", "Middle", "Ring", "Little"]:
		for j: String in ["Proximal", "Intermediate", "Distal"]:
			var b := StringName(l + f + j)
			var local := (_rest[b].basis.orthonormalized().inverse() * axis).normalized()
			skeleton.set_bone_pose_rotation(_bone[b],
				skeleton.get_bone_rest(_bone[b]).basis.get_rotation_quaternion() * Quaternion(local, amount * 1.35))


func walk(points: Array[Vector3], face := INF) -> void:
	_path = points.duplicate()
	_face = face


func is_walking() -> bool:
	return not _path.is_empty()


func stop() -> void:
	_path.clear()


func face_to(at: Vector3) -> void:
	var d := at - global_position
	_face = atan2(d.x, d.z)


func reach(side: int, at: Vector3, fingers := Vector3.UP, palm := Vector3.INF) -> void:
	hand_goal[side] = {"at": at, "fingers": fingers, "palm": palm}


func relax(side := -1) -> void:
	for s in 2:
		if side < 0 or side == s:
			hand_goal[s] = {}


func head_position() -> Vector3:
	return joint(&"Head") + global_basis.y * 0.08


func joint(bone: StringName) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(_bone[bone]).origin


## Hangs something on a bone so it moves with it.
func attach(thing: Node3D, bone: StringName, at := Transform3D.IDENTITY) -> void:
	var a := BoneAttachment3D.new()
	a.bone_name = bone
	skeleton.add_child(a)
	a.add_child(thing)
	# `at` is measured from the joint in the person's own axes.
	thing.transform = Transform3D(_rest[bone].basis.orthonormalized().inverse(), Vector3.ZERO) * at


func _physics_process(dt: float) -> void:
	_time += dt
	_move(dt)
	# Far people move less often.
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_squared_to(global_position) > 900.0 and Engine.get_physics_frames() % 4 != 0:
		return
	_apply(minf(1.0, dt * 9.0))


func _move(dt: float) -> void:
	var want := 0.0
	if not _path.is_empty():
		var to := _path[0] - global_position
		to.y = 0.0
		if to.length() < 0.12:
			_path.pop_front()
			if _path.is_empty():
				arrived.emit()
		else:
			rotation.y = rotate_toward(rotation.y, atan2(to.x, to.z), dt * 5.0)
			var aligned := clampf(global_basis.z.dot(to.normalized()), 0.0, 1.0)
			want = speed * aligned * (clampf(to.length() / 0.5, 0.35, 1.0) if _path.size() == 1 else 1.0)
			global_position += to.normalized() * minf(_pace * dt, to.length())
	elif _face != INF:
		rotation.y = rotate_toward(rotation.y, _face, dt * 3.5)
	_pace = move_toward(_pace, want, dt * 4.0)
	_gait += dt * _pace * 0.72
	var step := int(_gait * 2.0)
	if step != _step:
		_step = step


func _aim(bone: StringName, to_bone: StringName, dir: Vector3) -> Basis:
	var was := (_rest[to_bone].origin - _rest[bone].origin).normalized()
	return Basis(Quaternion(was, dir.normalized()))


## Writes a bone's turn away from its rest angle, in skeleton space.
func _turn_bone(bone: StringName, turn: Basis) -> void:
	_turn[bone] = turn
	var i := _bone[bone]
	var up := skeleton.get_bone_parent(i)
	var above := Basis.IDENTITY
	if up >= 0:
		var title := StringName(skeleton.get_bone_name(up))
		above = _turn.get(title, Basis.IDENTITY) * _rest[title].basis
	skeleton.set_bone_pose_rotation(i, (above.inverse() * turn * _rest[bone].basis).orthonormalized().get_rotation_quaternion())


## Where the middle joint goes so two bones reach a point.
static func _bend(a: Vector3, l1: float, l2: float, goal: Vector3, pole: Vector3) -> Vector3:
	var d := goal - a
	var far := clampf(d.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.002)
	var dir := d.normalized()
	var x := (l1 * l1 - l2 * l2 + far * far) / (2.0 * far)
	var out := (pole - dir * pole.dot(dir)).normalized()
	return a + dir * x + out * sqrt(maxf(0.0, l1 * l1 - x * x))


func _apply(k: float) -> void:
	var still := 1.0 - clampf(_pace / 1.0, 0.0, 1.0)
	var swing := clampf(_pace / WALK, 0.0, 1.2)
	var phase := _gait * TAU
	var breathe := sin(_time * 1.6) * 0.012 * breath
	var hip_rest := _rest[&"Hips"].origin
	var hips := hip_rest + Vector3(sin(phase) * 0.018 * swing + sin(_time * 0.6) * 0.012 * still, -0.022 - absf(sin(phase)) * 0.022 * swing, 0.0)
	var lean := 0.035 * swing + breathe
	var twist := sin(phase) * 0.09 * swing
	match pose:
		Pose.SIT:
			hips = Vector3(0, 0.56, -0.02)
			lean = 0.06 + breathe
		Pose.SLUMP:
			hips = Vector3(0, 0.56, 0.0)
			lean = 0.62
		Pose.LEAN:
			lean = 0.28 + breathe
	lean += sway_at
	skeleton.set_bone_pose_position(_bone[&"Hips"], hips)
	_turn_bone(&"Hips", Basis(Vector3.UP, twist * 0.6) * Basis(Vector3.RIGHT, lean * 0.35))
	_turn_bone(&"Spine", Basis(Vector3.UP, 0.0) * Basis(Vector3.RIGHT, lean * 0.6))
	_turn_bone(&"Chest", Basis(Vector3.UP, -twist * 0.5) * Basis(Vector3.RIGHT, lean * 0.85))
	_turn_bone(&"UpperChest", Basis(Vector3.UP, -twist) * Basis(Vector3.RIGHT, lean))
	_head(k)
	for side in 2:
		_leg(side, hips, swing)
		_arm(side, k, swing, phase)


func _place_of(bone: StringName) -> Vector3:
	return skeleton.get_bone_global_pose(_bone[bone]).origin


func _head(k: float) -> void:
	var want := Vector2(sin(_time * 0.31) * 0.12, sin(_time * 0.23) * 0.05)
	var goal := look_point
	if look_node and is_instance_valid(look_node):
		goal = look_node.global_position
	if goal != Vector3.INF and pose != Pose.SLUMP:
		var d := skeleton.global_transform.affine_inverse() * goal - _place_of(&"Head") - Vector3(0, 0.08, 0)
		var yaw := atan2(d.x, d.z)
		if absf(yaw) < 2.1:
			want = Vector2(clampf(yaw, -1.15, 1.15), clampf(-atan2(d.y, Vector2(d.x, d.z).length()), -0.6, 0.6))
	var nod := Vector2(sin(_time * 5.3) * 0.03, sin(_time * 7.1) * 0.045) * talking
	_look = _look.lerp(want, k * 0.45)
	var l := _look + nod
	var bow := 0.35 if pose == Pose.SLUMP else 0.0
	_turn_bone(&"Neck", Basis(Vector3.UP, l.x * 0.4) * Basis(Vector3.RIGHT, l.y * 0.4 + bow * 2.0))
	_turn_bone(&"Head", Basis.from_euler(head_turn) * Basis(Vector3.UP, l.x) * Basis(Vector3.RIGHT, l.y + bow * 3.0))
	var open := talking * (0.10 + 0.10 * sin(_time * 17.0) + 0.07 * sin(_time * 29.0))
	if pose == Pose.SLUMP:
		open = 0.22
	_turn_bone(&"Jaw", _turn[&"Head"] * Basis(Vector3.RIGHT, maxf(0.0, open)))


func _leg(side: int, hips: Vector3, swing: float) -> void:
	var l := _side(side)
	var upper := StringName(l + "UpperLeg")
	var lower := StringName(l + "LowerLeg")
	var foot := StringName(l + "Foot")
	var s := 1.0 if side == 0 else -1.0
	var top := _place_of(upper)
	var ankle := Vector3(_rest[foot].origin.x * 0.62 + 0.03 * s, _rest[foot].origin.y, _rest[foot].origin.z)
	var roll := 0.0
	var pole := Vector3(0.08 * s, 0, 1)
	if pose == Pose.SIT or pose == Pose.SLUMP:
		ankle = Vector3(0.15 * s, _rest[foot].origin.y, hips.z + 0.48)
	else:
		var p := fposmod(_gait + (0.0 if side == 0 else 0.5), 1.0)
		var stride := 0.36 * swing
		if p < 0.58:
			ankle.z += lerpf(stride, -stride, p / 0.58)
			roll = -smoothstep(0.42, 0.58, p) * 0.5 * swing + (1.0 - smoothstep(0.0, 0.12, p)) * 0.25 * swing
		else:
			var q := (p - 0.58) / 0.42
			ankle.z += lerpf(-stride, stride, smoothstep(0.0, 1.0, q))
			ankle.y += sin(q * PI) * 0.11 * swing
			roll = lerpf(-0.5, 0.25, q) * swing
		ankle.y += maxf(0.0, -roll) * 0.1
	var a := _rest[upper].origin.distance_to(_rest[lower].origin)
	var b := _rest[lower].origin.distance_to(_rest[foot].origin)
	var knee := _bend(top, a, b, ankle, pole)
	_turn_bone(upper, _aim(upper, lower, knee - top))
	_turn_bone(lower, _aim(lower, foot, ankle - knee))
	_turn_bone(foot, Basis(Vector3.UP, 0.12 * s) * Basis(Vector3.RIGHT, -roll))


func _arm(side: int, k: float, swing: float, phase: float) -> void:
	var l := _side(side)
	var s := 1.0 if side == 0 else -1.0
	var upper := StringName(l + "UpperArm")
	var lower := StringName(l + "LowerArm")
	var hand := StringName(l + "Hand")
	_turn_bone(StringName(l + "Shoulder"), _turn[&"UpperChest"])
	var top := _place_of(upper)
	var a := _rest[upper].origin.distance_to(_rest[lower].origin)
	var b := _rest[lower].origin.distance_to(_rest[hand].origin)
	var goal := top + Vector3(0.13 * s, -(a + b) * 0.95, 0.07 - sin(phase) * s * 0.20 * swing)
	var fingers := Vector3(0.05 * s, -1, 0.15)
	var palm := Vector3(-s, 0, 0)
	var pole := Vector3(0.45 * s, -0.1, -1)
	if pose == Pose.SIT:
		goal = top + Vector3(-0.03 * s, -0.36, 0.36)
		fingers = Vector3(-0.3 * s, -0.25, 1)
		palm = Vector3(0, -1, 0)
	elif pose == Pose.SLUMP:
		goal = top + Vector3(0.02 * s, -0.48, 0.16)
	elif talking > 0.3 and hand_goal[side].is_empty() and side == 1 and swing < 0.2:
		goal += Vector3(0.02, 0.24 + sin(_time * 2.3) * 0.05, 0.22 + sin(_time * 3.1) * 0.04)
		fingers = Vector3(0.2, 0.3 + sin(_time * 2.9) * 0.3, 1)
		palm = Vector3(0.7, 0.6, 0)
	var g := hand_goal[side]
	_reach[side] = move_toward(_reach[side], 0.0 if g.is_empty() else 1.0, k * 0.35)
	if not g.is_empty():
		var into := skeleton.global_transform.affine_inverse()
		var local: Vector3 = into * (g.at as Vector3)
		goal = goal.lerp(local, smoothstep(0.0, 1.0, _reach[side]))
		fingers = into.basis * (g.fingers as Vector3)
		if (g.palm as Vector3) != Vector3.INF:
			palm = into.basis * (g.palm as Vector3)
		pole = Vector3(0.9 * s, -0.8, -0.3)
	_hand_at[side] = goal if _hand_at[side] == Vector3.ZERO else _hand_at[side].lerp(goal, k)
	var at := _hand_at[side]
	var elbow := _bend(top, a, b, at, pole)
	_turn_bone(upper, _aim(upper, lower, elbow - top))
	_turn_bone(lower, _aim(lower, hand, at - elbow))
	fingers = fingers.normalized()
	palm = (palm - fingers * palm.dot(fingers)).normalized()
	var turn := Basis(palm.cross(fingers), fingers, palm) * _palm_frame[side].inverse()
	_hand_turn[side] = Basis(_hand_turn[side].orthonormalized().get_rotation_quaternion().slerp(turn.orthonormalized().get_rotation_quaternion(), k))
	_turn_bone(hand, _hand_turn[side])
