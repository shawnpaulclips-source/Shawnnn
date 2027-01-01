class_name BodySim
extends RefCounted
## The body as points joined by rigid lengths. Each step the points fall, get
## pulled toward where the animation wants them (muscle), and are held by any
## hands. One system covers walking, staggering, being dragged and going limp.

var pos: Dictionary[StringName, Vector3] = {}
var prev: Dictionary[StringName, Vector3] = {}
var rest: Dictionary[StringName, Vector3] = {}
var target: Dictionary[StringName, Vector3] = {}
## 0 limp, 1 fully driven.
var strength: Dictionary[StringName, float] = {}
var muscle := 1.0
## Height of the floor the body is over.
var floor_y := 0.0
var space: PhysicsDirectSpaceState3D
## Each pin: {a, b, t, at}: the point t of the way from a to b is held at `at`.
var pins: Array[Dictionary] = []

var _last_dt := 1.0 / 72.0
var _links: Array[Array] = []
var _inv_mass: Dictionary[StringName, float] = {}


func setup(rest_points: Dictionary[StringName, Vector3], xform: Transform3D) -> void:
	rest = rest_points
	for j in rest:
		pos[j] = xform * rest[j]
		prev[j] = pos[j]
		target[j] = pos[j]
		strength[j] = 1.0
		_inv_mass[j] = 1.0
	for j in [&"Hips", &"Spine", &"Chest", &"UpperChest", &"Neck"]:
		_inv_mass[j] = 0.12
	for j in [&"LeftUpperArm", &"RightUpperArm", &"LeftUpperLeg", &"RightUpperLeg"]:
		_inv_mass[j] = 0.18
	for j in BodyPlan.PARENT:
		_link(j, BodyPlan.PARENT[j], 1.0)
	# Braces that keep the torso a solid block.
	for side in ["Left", "Right"]:
		var arm := StringName(side + "UpperArm")
		var leg := StringName(side + "UpperLeg")
		_link(arm, &"Neck", 1.0)
		_link(arm, &"Chest", 1.0)
		_link(arm, &"Spine", 0.6)
		_link(leg, &"Spine", 1.0)
		_link(leg, &"Chest", 0.6)
	_link(&"LeftUpperArm", &"RightUpperArm", 1.0)
	_link(&"LeftUpperLeg", &"RightUpperLeg", 1.0)
	_link(&"LeftUpperArm", &"LeftUpperLeg", 0.25)
	_link(&"RightUpperArm", &"RightUpperLeg", 0.25)
	_link(&"Hips", &"Chest", 0.8)
	_link(&"Spine", &"UpperChest", 0.8)
	_link(&"Chest", &"Neck", 0.8)
	_link(&"UpperChest", &"Head", 0.5)
	_link(&"Neck", &"HeadTop", 0.5)


func _link(a: StringName, b: StringName, stiff: float) -> void:
	_links.append([a, b, rest[a].distance_to(rest[b]), stiff])


## Drops every joint from `part` down. The joint itself stays as the stump end.
func remove(part: StringName) -> void:
	for j in pos.keys():
		if BodyPlan.is_under(j, part) and j != part:
			pos.erase(j)
			prev.erase(j)
			target.erase(j)
	_links = _links.filter(func(l: Array) -> bool: return pos.has(l[0]) and pos.has(l[1]))


## Binds two joints together at a distance, such as wrists behind a metal bar.
func tie(a: StringName, b: StringName, apart: float) -> void:
	if has(a) and has(b):
		_links.append([a, b, apart, 1.0, &"tie"])


## Removes the tie between two joints, or every tie when given none.
func untie(a: StringName = &"", b: StringName = &"") -> void:
	_links = _links.filter(func(l: Array) -> bool:
		return l.size() < 5 or (a != &"" and not ((l[0] == a and l[1] == b) or (l[0] == b and l[1] == a))))


func is_tied() -> bool:
	return _links.any(func(l: Array) -> bool: return l.size() > 4)


## Lets a tearing joint pull apart before it gives.
func set_gap(part: StringName, metres: float) -> void:
	for l in _links:
		if l[0] == part and l[1] == BodyPlan.PARENT[part]:
			l[2] = rest[part].distance_to(rest[l[1]]) + metres


func push(joint: StringName, velocity: Vector3, dt: float) -> void:
	if prev.has(joint):
		prev[joint] -= velocity * dt


func step(dt: float, grip_floor: float) -> void:
	# Slow motion changes the step size. Speed is stored as distance per step, so
	# rescale it, and make drag and muscle depend on time instead of step count.
	var beat := dt * 72.0
	if not is_equal_approx(dt, _last_dt):
		for j in pos:
			prev[j] = pos[j] - (pos[j] - prev[j]) * (dt / _last_dt)
		_last_dt = dt
	for j in pos:
		var p := pos[j]
		var k := clampf(strength[j] * muscle, 0.0, 1.0)
		var vel := (p - prev[j]) * pow(0.985 if k < 0.05 else 0.90, beat)
		prev[j] = p
		p += vel + Vector3(0, -9.8 * (1.0 - k), 0) * dt * dt
		pos[j] = p.lerp(target[j], 1.0 - pow(1.0 - k * k * 0.35, beat))
	for i in 10:
		for l in _links:
			var a: StringName = l[0]
			var b: StringName = l[1]
			var d := pos[b] - pos[a]
			var length := d.length()
			if length < 1e-5:
				continue
			var wa := _inv_mass[a]
			var wb := _inv_mass[b]
			var fix: Vector3 = d * ((length - l[2]) / length * l[3] / (wa + wb))
			pos[a] += fix * wa
			pos[b] -= fix * wb
		for pin in pins:
			_hold(pin)
	var limp := muscle < 0.6
	for j in pos:
		var p := pos[j]
		# Points that are limp or moving fast are checked against the walls.
		if space and (limp or strength[j] < 0.6) and p.distance_squared_to(prev[j]) > 1e-6:
			var q := PhysicsRayQueryParameters3D.create(prev[j] + Vector3(0, 0.02, 0), p, 1)
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and hit.normal.y < 0.7:
				p += hit.normal * maxf(0.0, (hit.position - p).dot(hit.normal) + 0.05)
		if p.y < floor_y + 0.05:
			p.y = floor_y + 0.05
			var slide := p - prev[j]
			slide.y = 0.0
			p -= slide * grip_floor
		pos[j] = p


func _hold(pin: Dictionary) -> void:
	var a: StringName = pin.a
	var b: StringName = pin.b
	if not (pos.has(a) and pos.has(b)):
		return
	var t: float = pin.t
	var off: Vector3 = pin.at - pos[a].lerp(pos[b], t)
	var wa := (1.0 - t) * _inv_mass[a]
	var wb := t * _inv_mass[b]
	var s := (1.0 - t) * wa + t * wb
	if s > 1e-6:
		pos[a] += off * (wa / s) * 0.8
		pos[b] += off * (wb / s) * 0.8


func has(joint: StringName) -> bool:
	return pos.has(joint)


## Rotation that carries the rest pose onto the simulated pose for each part.
func orientations() -> Dictionary[StringName, Basis]:
	var out: Dictionary[StringName, Basis] = {}
	var low := _frame(&"Hips", &"Spine", &"LeftUpperLeg", &"RightUpperLeg")
	var high := _frame(&"UpperChest", &"Neck", &"LeftUpperArm", &"RightUpperArm")
	out[&"Hips"] = low
	out[&"Spine"] = Basis(low.get_rotation_quaternion().slerp(high.get_rotation_quaternion(), 0.35))
	out[&"Chest"] = Basis(low.get_rotation_quaternion().slerp(high.get_rotation_quaternion(), 0.75))
	out[&"UpperChest"] = high
	_swing(out, &"Neck", &"Head", high)
	_swing(out, &"Head", &"HeadTop", high)
	for side in ["Left", "Right"]:
		var base := high
		for pair in [["UpperArm", "LowerArm"], ["LowerArm", "Hand"], ["Hand", "HandEnd"]]:
			_swing(out, StringName(side + pair[0]), StringName(side + pair[1]), base)
			base = out.get(StringName(side + pair[0]), base)
		base = low
		for pair in [["UpperLeg", "LowerLeg"], ["LowerLeg", "Foot"], ["Foot", "Toes"]]:
			_swing(out, StringName(side + pair[0]), StringName(side + pair[1]), base)
			base = out.get(StringName(side + pair[0]), base)
	return out


func _swing(out: Dictionary[StringName, Basis], a: StringName, b: StringName, base: Basis) -> void:
	if not (pos.has(a) and pos.has(b)):
		return
	var from := (base * (rest[b] - rest[a])).normalized()
	var to := (pos[b] - pos[a]).normalized()
	if from.dot(to) < -0.9995 or to.is_zero_approx():
		out[a] = base
		return
	out[a] = Basis(Quaternion(from, to)) * base


func _frame(a: StringName, b: StringName, left: StringName, right: StringName) -> Basis:
	var now := _axes(pos[b] - pos[a], pos[left] - pos[right])
	var was := _axes(rest[b] - rest[a], rest[left] - rest[right])
	return now * was.transposed()


static func _axes(up: Vector3, side: Vector3) -> Basis:
	var y := up.normalized()
	var z := side.cross(y).normalized()
	return Basis(y.cross(z), y, z)
