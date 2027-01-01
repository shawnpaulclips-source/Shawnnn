class_name Choir
extends Enemy
## Nine people melted into one heap in the chapel, singing. It speaks with every
## mouth at once. It does not want to fight you. It wants a tenth voice.

const INVITE := ["COME IN. COME CLOSER.", "THERE IS A PLACE BESIDE US.", "IT IS WARM. NOBODY IS EVER ALONE.", "GIVE US YOUR VOICE.", "KNEEL AND WE WILL MAKE ROOM."]

var speech := Speech.new()
var heads_left := 9
var angry := false
var skeleton: Skeleton3D

var _heads: Array[Dictionary] = []
var _skins: Dictionary[int, MeshInstance3D] = {}
var _t := randf() * 9.0
var _line := 0
var _pause := 1.5
var _grab := 0.0
var _kneel := 0.0
var _met := false
var _hum := 0.0
var _touch: Dictionary[int, bool] = {}
var _marks: Array[Dictionary] = []


func _ready() -> void:
	super._ready()
	add_to_group("monsters")
	var root: Node3D = load("res://creatures/models/choir.glb").instantiate()
	add_child(root)
	skeleton = root.find_children("*", "Skeleton3D", true, false)[0]
	GoreLook.dress(root, {"corrosion": 0.35, "noise_tex": ZombieModel.noise()})
	for n: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if n.name.begins_with("Cap"):
			n.visible = false
		elif n.name.begins_with("Part_Head"):
			_skins[String(n.name).trim_prefix("Part_Head").to_int()] = n
	var shapes: Array = CreatureShapes.ALL[&"choir"].heads
	for i in shapes.size():
		_heads.append({"at": shapes[i].head, "top": shapes[i].top, "mouth": shapes[i].mouth, "hurt": 0.0, "cut": 0.0,
			"dead": false, "gone": false, "trunk": skeleton.find_bone("Trunk%d" % i), "head": skeleton.find_bone("Head%d" % i),
			"jaw": skeleton.find_bone("Jaw%d" % i), "flinch": 0.0, "place": Transform3D.IDENTITY})
		_marks.append({"a": [], "b": []})
	add_child(speech)
	speech.position = Vector3(0, 1.85, 0)
	speech.font_size = 52
	_pose(0.0)


func is_dead() -> bool:
	return heads_left <= 0


func is_calm() -> bool:
	return is_dead() or not angry


func head_position() -> Vector3:
	return global_position + Vector3(0, 1.3, 0)


func _physics_process(dt: float) -> void:
	_t += dt
	if target == null:
		target = Game.player
	if not is_dead() and target is Player:
		_think(target, dt)
	if target == null or target.global_position.distance_to(global_position) < 20.0:
		_pose(dt)


func _think(p: Player, dt: float) -> void:
	var far := (p.global_position - global_position).length()
	_hum -= dt
	if _hum <= 0.0 and far < 18.0:
		_hum = 2.4
		for i in 2:
			Sfx.play(&"zombie_idle", global_position + Vector3(0, 1, 0), lerpf(-20.0, -6.0, heads_left / 9.0), 0.35)
	if far > 8.0:
		return
	if not _met:
		_met = true
		Game.flags[&"choir"] = &"met"
	_pause -= dt
	if _pause <= 0.0 and not speech.busy():
		_pause = 2.5
		if angry:
			speech.say(["YOU ARE HURTING ALL OF US.", "WE WERE SINGING.", "STAY. STAY. STAY."].pick_random())
		else:
			speech.say(INVITE[_line % INVITE.size()])
			_line += 1
	var eye := p.camera.global_position
	if far < 4.0:
		# Not hands, not wind. Your feet just want to go that way.
		var pull := lerpf(0.42, 0.10, far / 4.0) * heads_left / 9.0 * (1.6 if angry else 1.0)
		if far > 1.25:
			p.move_and_collide((global_position - p.global_position) * Vector3(1, 0, 1) / far * pull * dt)
	if far < 1.9 and Biscuit.is_kneeling(p) and not angry:
		_kneel += dt
		if _kneel > 1.0 and _kneel - dt <= 1.0:
			speech.hush()
			speech.say("YES. LIKE THAT. HOLD STILL.")
		if _kneel > 7.0:
			_kneel = 0.0
			Game.flags[&"choir"] = &"joined"
			speech.say("TEN.")
			p.hurt(999.0, head_position())
	else:
		_kneel = 0.0
	if far < 1.55 and _kneel <= 0.0:
		_grab += dt
		if _grab > 1.1:
			_grab = 0.0
			p.hurt(8.0 if angry else 3.0, eye.lerp(head_position(), 0.3))
			Sfx.play(&"zombie_attack", head_position(), -2.0, 0.3)
	else:
		_grab = 0.0


## Every mouth on the same vowel, every neck on its own slow circle.
func _pose(dt: float) -> void:
	var eye: Vector3 = skeleton.global_transform.affine_inverse() * (target.camera.global_position if target is Player else global_position + global_basis.z * 3.0 + Vector3(0, 1.5, 0))
	var vowel := 0.18 + 0.16 * sin(_t * 1.3) + 0.08 * sin(_t * 3.1)
	if speech.speaking:
		vowel = 0.12 + 0.40 * absf(sin(_t * 8.0))
	if is_dead():
		vowel = 0.5
	for i in _heads.size():
		var h := _heads[i]
		h.flinch = maxf(0.0, h.flinch - dt * 1.5)
		var phase := i * 1.7
		var out := (h.at as Vector3) * Vector3(1, 0, 1)
		var life := 0.0 if h.dead else 1.0
		var axis := Vector3.UP.cross(out).normalized() if out.length() > 0.05 else Vector3.RIGHT
		h["slump"] = move_toward(h.get("slump", 0.0), 1.0 - life, dt * 1.2)
		var sway := Basis(Vector3.RIGHT, sin(_t * 0.9 + phase) * 0.07 * life) * Basis(Vector3.BACK, cos(_t * 0.7 + phase) * 0.07 * life)
		sway = sway * Basis(axis, h.slump * 0.45 - h.flinch * 0.3)
		skeleton.set_bone_pose_rotation(h.trunk, sway.get_rotation_quaternion())
		var turn := Basis.IDENTITY
		if not h.dead:
			# Each head faces out of the heap, then strains round to look at you.
			var front := ((h.mouth - h.at) as Vector3) * Vector3(1, 0, 1)
			var to: Vector3 = (eye - h.at) * Vector3(1, 0, 1)
			var yaw := clampf(front.signed_angle_to(to, Vector3.UP), -1.0, 1.0)
			turn = Basis(Vector3.UP, yaw * (0.7 + 0.3 * sin(_t * 0.6 + phase)))
		turn = turn * Basis(axis, h.slump * 0.5 + sin(_t * 1.3) * 0.06 * life)
		skeleton.set_bone_pose_rotation(h.head, turn.get_rotation_quaternion())
		var side := Vector3.UP.cross((h.mouth - h.at) as Vector3).normalized()
		skeleton.set_bone_pose_rotation(h.jaw, Quaternion(side, (vowel + 0.06 * sin(_t * 5.0 + phase)) if not h.dead else 0.5))
		h.place = skeleton.global_transform * skeleton.get_bone_global_pose(h.head) * skeleton.get_bone_global_rest(h.head).affine_inverse()


func _ends(i: int) -> Array[Vector3]:
	var h := _heads[i]
	return [h.place * h.at, h.place * h.top]


func blade(source: int, base_was: Vector3, tip_was: Vector3, base: Vector3, tip: Vector3, dt: float) -> float:
	var deepest := 0.0
	var moved := maxf(base.distance_to(base_was), tip.distance_to(tip_was))
	for i in _heads.size():
		if _heads[i].gone:
			continue
		var e := _ends(i)
		var c := Geometry3D.get_closest_points_between_segments(base, tip, e[0], e[1])
		var deep := (0.095 - c[0].distance_to(c[1])) / 0.095
		var key := hash([source, i])
		if deep <= 0.0:
			_touch.erase(key)
			continue
		deepest = maxf(deepest, deep)
		if not _touch.has(key):
			_touch[key] = true
			Sfx.play(&"knife_slice" if moved / dt > 1.2 else &"knife_stab", c[0])
			Gore.spray(c[0], (tip - tip_was).normalized(), 0.6)
			_mark(i, c[0], (tip - tip_was).normalized() * 0.07, 0.013)
			if deep > 0.55:
				_heads[i].hurt += 0.5
		# Across the throat it comes off, through the skull it goes quiet.
		_heads[i].cut += moved * deep * 2.6 * (1.0 if c[1].distance_to(e[0]) < 0.06 else 0.4)
		_heads[i].hurt += moved * deep * 1.1
		_check(i)
	return deepest


func blunt(source: int, was: Vector3, at: Vector3, radius: float, heaviness: float, open_hand: bool, dt: float) -> float:
	var speed := (at - was).length() / dt
	for i in _heads.size():
		if _heads[i].gone:
			continue
		var e := _ends(i)
		var gap := Geometry3D.get_closest_point_to_segment(at, e[0], e[1]).distance_to(at)
		var key := hash([source, i, &"blunt"])
		if gap > radius + 0.10:
			_touch.erase(key)
			continue
		if _touch.has(key) or speed < 1.4:
			continue
		_touch[key] = true
		Sfx.play(&"slap" if open_hand else &"punch", at)
		if not open_hand:
			_heads[i].hurt += clampf((speed - 1.5) * 0.1, 0.03, 0.4) * heaviness
			Gore.spray(at, (at - was).normalized(), 0.3)
		_heads[i].flinch = 1.0
		_check(i)
		return speed
	return 0.0


func shot(from: Vector3, to: Vector3, power: float) -> Vector3:
	var near := INF
	var best := -1
	var at := Vector3.INF
	for i in _heads.size():
		if _heads[i].gone:
			continue
		var e := _ends(i)
		var c := Geometry3D.get_closest_points_between_segments(from, to, e[0], e[1])
		if c[0].distance_to(c[1]) < 0.095 and from.distance_to(c[0]) < near:
			near = from.distance_to(c[0])
			best = i
			at = c[0]
	var dir := (to - from).normalized()
	if best < 0:
		var c := Geometry3D.get_closest_points_between_segments(from, to, global_position, global_position + Vector3(0, 0.8, 0))
		if c[0].distance_to(c[1]) < 0.7:
			Gore.spray(c[0], dir, 0.5)
			_provoke()
			return c[0]
		return at
	_heads[best].hurt += 1.0 if power > 0.3 else 0.34
	_mark(best, at, dir * 0.06, 0.008 + power * 0.011)
	Gore.spray(at, dir, 0.4 + power * 0.6)
	_check(best)
	return at


func _mark(i: int, at: Vector3, along: Vector3, radius: float) -> void:
	var m := _marks[i]
	if m.a.size() >= 24:
		return
	var inv: Transform3D = _heads[i].place.affine_inverse()
	var a := inv * at
	var b := inv * (at + along)
	m.a.append(Vector4(a.x, a.y, a.z, radius))
	m.b.append(Vector4(b.x, b.y, b.z, 0.8))
	var from := PackedVector4Array(m.a)
	var to := PackedVector4Array(m.b)
	from.resize(24)
	to.resize(24)
	var mat: ShaderMaterial = _skins[i].material_override
	mat.set_shader_parameter("wound_a", from)
	mat.set_shader_parameter("wound_b", to)
	mat.set_shader_parameter("wound_count", m.a.size())


func _check(i: int) -> void:
	var h := _heads[i]
	h.flinch = 1.0
	_provoke()
	if h.cut >= 1.0 and not h.gone:
		_behead(i)
	if (h.hurt >= 1.0 or h.gone) and not h.dead:
		h.dead = true
		heads_left -= 1
		Sfx.play(&"survivor_hurt" if i % 2 else &"zombie_hurt", h.place * h.at, 3.0, 0.3)
		# The rest scream, and everything outside hears.
		Game.noise(global_position, 30.0)
		if is_dead():
			speech.hush()
			speech.say("...oh. It is so quiet.")
			Game.flags[&"choir"] = &"dead"
			died.emit()


func _provoke() -> void:
	if not angry and not is_dead():
		angry = true
		_pause = 0.0
		speech.hush()


func _behead(i: int) -> void:
	var h := _heads[i]
	h.gone = true
	var item := Item.new()
	item.title = "Head"
	item.add_to_group("food")
	item.set_meta("food_kind", "meat")
	item.mass = 4.0
	item.size = Vector3(0.18, 0.24, 0.20)
	var middle: Vector3 = (h.at as Vector3).lerp(h.top, 0.5)
	for title in ["Part_Head%d" % i, "CapEnd_Head%d" % i]:
		var src: MeshInstance3D = skeleton.find_child(title, true, false)
		if src:
			var m := MeshInstance3D.new()
			m.mesh = src.mesh
			m.material_override = src.material_override
			m.position = -middle
			item.add_child(m)
			src.visible = false
	var cap: MeshInstance3D = skeleton.find_child("Cap_Head%d" % i, true, false)
	if cap:
		cap.visible = true
	item.box(Vector3(0.15, 0.20, 0.17))
	get_parent().add_child(item)
	item.global_transform = h.place * Transform3D(Basis.IDENTITY, middle)
	item.linear_velocity = (item.global_position - global_position).normalized() * 1.2 + Vector3.UP
	Sfx.play(&"head_rip", item.global_position)
	Gore.spray(item.global_position, Vector3.UP, 1.0)
