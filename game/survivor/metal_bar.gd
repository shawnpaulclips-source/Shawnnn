class_name MetalBar
extends Item
## A metre of steel you can swing, or bend around wrists, ankles or a chest.
## Press it against the spot, then either take the other end and bring your
## hands together, or hold the trigger. Works on any Zombie, people included.
## Make a fist on a wrapped bar and hold the trigger to pry it off.

const LENGTH := 1.0
const THICK := 0.008
const POINTS := 24
const SIDES := 6
const TRIGGER_SECONDS := 1.3
const PRY_SECONDS := 1.2
## A zombie with its arms or legs in one bar works it open after about this long.
const ZOMBIE_SECONDS := 180.0

## zone: [inside width, inside depth, how close the bar must come, climb per turn]
const ZONES: Dictionary[StringName, Array] = {
	&"wrists": [0.12, 0.07, 0.13, 0.021],
	&"ankles": [0.17, 0.10, 0.15, 0.021],
	&"torso": [0.46, 0.28, 0.25, 0.03],
}
## zone: pairs of joints and how far apart the bar holds them.
const TIES: Dictionary[StringName, Array] = {
	&"wrists": [[&"LeftHand", &"RightHand", 0.075]],
	&"ankles": [[&"LeftFoot", &"RightFoot", 0.11]],
	&"torso": [[&"LeftLowerArm", &"Chest", 0.235], [&"RightLowerArm", &"Chest", 0.235],
		[&"LeftHand", &"Hips", 0.22], [&"RightHand", &"Hips", 0.22]],
}

## 0 straight, 1 closed.
var bend := 0.0
## What it is wrapped around, or null.
var body: Zombie
var zone: StringName

var _mesh := MeshInstance3D.new()
var _drawn := Vector2(-1, 0)
var _spot := {}
var _gap := 0.0
var _creaked := 0.0
var _links: Array[Array] = []
var _pry := 0.0
## Holds the body to a pole, pipe or bed frame the bar also went around.
var _post: Post
var _strain := 0.0
var _ends: Array[Vector3] = []

static var _steel: StandardMaterial3D


func _init() -> void:
	super._init()
	title = "Metal bar"
	mass = 1.6
	size = Vector3(0.02, 0.02, LENGTH)
	box(Vector3(THICK * 2.0, THICK * 2.0, LENGTH))
	add_to_group("metal_bars")
	# Follow the body after it has moved this step.
	process_physics_priority = 10


func _ready() -> void:
	if _steel == null:
		_steel = StandardMaterial3D.new()
		_steel.albedo_color = Color(0.46, 0.33, 0.25)
		_steel.albedo_texture = ZombieModel.noise()
		_steel.uv1_triplanar = true
		_steel.uv1_scale = Vector3.ONE * 9.0
		_steel.metallic = 0.65
		_steel.roughness = 0.55
	_mesh.material_override = _steel
	add_child(_mesh)
	_draw()


func grabbed(hand: Node3D) -> void:
	super.grabbed(hand)
	_ends.clear()
	Sfx.play(&"metal_bar_grab", global_position)


func released(velocity: Vector3, turn: Vector3) -> void:
	_spot = {}
	super.released(velocity, turn)


func is_wrapped() -> bool:
	return zone != &""


# --- Swinging and bending -----------------------------------------------------

func strike(hand: Hand, dt: float) -> bool:
	var spot := _find_spot()
	if spot.is_empty() or (not _spot.is_empty() and (spot.body != _spot.body or spot.zone != _spot.zone)):
		_gap = 0.0
		_spot = {}
	if spot.is_empty():
		_relax(dt)
		_swing(hand, dt)
		return true
	if _spot.is_empty():
		hand.buzz(0.35, 0.05)
	_spot = spot
	var want := 0.0
	var second: Hand = Game.player.hands[0 if hand == Game.player.hands[1] else 1]
	if second.is_fist() and second.item == null:
		var apart := hand.global_position.distance_to(second.global_position)
		if _gap == 0.0 and apart > 0.2 and _nearest(second.global_position).distance_to(second.global_position) < 0.2:
			_gap = apart
		if _gap > 0.0:
			want = clampf((_gap - apart) / (_gap * 0.5), 0.0, 1.0)
	else:
		_gap = 0.0
	if hand.trigger > 0.6:
		want = maxf(want, bend + dt / TRIGGER_SECONDS)
	var before := bend
	if want > bend:
		bend = minf(1.0, want)
		hand.buzz(0.3 + bend * 0.6, 0.03)
		_creaked -= bend - before
		if _creaked <= 0.0:
			_creaked = 0.3
			Sfx.play(&"metal_bend", global_position)
	elif _gap == 0.0:
		_relax(dt)
	zone = &""
	global_transform = global_transform.interpolate_with(_seat(_spot.body, _spot.zone), smoothstep(0.0, 0.7, bend))
	_draw(_spot.zone)
	_ends.clear()
	if bend >= 1.0:
		_wrap(hand, _spot.body, _spot.zone)
	return true


## Spring steel: a half-finished bend opens again.
func _relax(dt: float) -> void:
	if bend > 0.0:
		bend = maxf(0.0, bend - dt * 1.5)
		_draw()


## Hits with whichever end is moving, not with the middle.
func _swing(hand: Hand, dt: float) -> void:
	var now: Array[Vector3] = [to_global(Vector3(0, 0, -LENGTH * 0.45)), to_global(Vector3(0, 0, LENGTH * 0.45))]
	if _ends.size() == 2:
		for i in 2:
			for e: Enemy in get_tree().get_nodes_in_group("enemies"):
				if e.blunt(hash([get_instance_id(), i]), _ends[i], now[i], 0.04, 1.2, false, dt) > 0.0:
					hand.buzz(0.9, 0.08)
					Sfx.play(&"metal_bar_hit", now[i])
	_ends = now


func _nearest(at: Vector3) -> Vector3:
	return Geometry3D.get_closest_point_to_segment(at,
		to_global(Vector3(0, 0, -LENGTH * 0.5)), to_global(Vector3(0, 0, LENGTH * 0.5)))


func _find_spot() -> Dictionary:
	# Once it starts to bend it stays on that spot until pulled well away.
	var slack := 1.0 + bend * 1.5
	var best := {}
	var near := 1.0
	for e in get_tree().get_nodes_in_group("enemies"):
		if not e is Zombie or e.global_position.distance_to(global_position) > 2.5:
			continue
		if e.has_method("resists_bar") and e.resists_bar():
			continue
		for name: StringName in ZONES:
			if e.bound.has(name):
				continue
			var line := line_of(e, name)
			if line.is_empty():
				continue
			var at := held_by.global_position if held_by else global_position
			var p := Geometry3D.get_closest_points_between_segments(line[0], line[1],
				at - global_basis.z * LENGTH, at + global_basis.z * LENGTH)
			var on := Geometry3D.get_closest_point_to_segment(p[0], _grip_end(-1), _grip_end(1))
			var d: float = on.distance_to(p[0]) / (ZONES[name][2] * slack)
			if name == &"torso":
				d += 0.15
			if d < near:
				near = d
				best = {"body": e, "zone": name}
	return best


## Where an end of the straight bar would be if only the hand moved it.
func _grip_end(way: int) -> Vector3:
	var local := Vector3(0, 0, LENGTH * 0.5 * way)
	return held_by.global_transform * (_grip * local) if held_by else to_global(local)


## The two ends of the line through a tying spot, or nothing if it is not there.
static func line_of(z: Zombie, name: StringName, near := true) -> Array[Vector3]:
	if name == &"torso":
		if z.sim.has(&"LeftHand") or z.sim.has(&"RightHand"):
			return [z.sim.pos[&"Chest"], z.sim.pos[&"UpperChest"]]
		return []
	var tail := "Hand" if name == &"wrists" else "Foot"
	if not (z.sim.has("Left" + tail) and z.sim.has("Right" + tail)):
		return []
	var a := z.sim.pos[StringName("Left" + tail)]
	var b := z.sim.pos[StringName("Right" + tail)]
	if near and a.distance_to(b) > 0.55:
		return []
	return [a, b]


## Where the bar sits once it is around the spot. Its middle rests on the front
## and both ends curl toward its own -X.
static func _seat(z: Zombie, name: StringName) -> Transform3D:
	var line := line_of(z, name, false)
	if line.is_empty():
		return z.global_transform
	var middle := line[0].lerp(line[1], 0.5)
	var across: Vector3
	var along: Vector3
	if name == &"torso":
		var turn: Basis = z._turns[&"UpperChest"]
		across = -turn.x
		along = turn.y
		middle = line[0].lerp(line[1], 0.35) + turn.z * 0.01
	else:
		across = line[0] - line[1]
		var up := "LowerArm" if name == &"wrists" else "LowerLeg"
		var root := z.sim.pos[StringName("Left" + up)].lerp(z.sim.pos[StringName("Right" + up)], 0.5)
		along = (middle - root).normalized()
		middle -= along * 0.02
	if across.length() < 0.01:
		across = z.global_basis.x
	across = (across - along * across.dot(along)).normalized()
	if across.is_zero_approx():
		across = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	var front := along.cross(across)
	return Transform3D(Basis(front, along, across), middle + front * (ZONES[name][1] * 0.5 + THICK))


# --- On a body ----------------------------------------------------------------

func _wrap(hand: Hand, z: Zombie, name: StringName) -> void:
	hand.item = null
	wrap_on(z, name)
	hand.buzz(1.0, 0.15)


## Puts the bar on a body at once. Levels can use this for someone already tied.
func wrap_on(z: Zombie, name: StringName) -> void:
	held_by = null
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0
	remove_from_group("items")
	body = z
	zone = name
	bend = 1.0
	_spot = {}
	_gap = 0.0
	_pry = 0.0
	# It goes where the body goes, including to another level.
	if get_parent():
		reparent(z)
	else:
		z.add_child(self)
	top_level = true
	z.bound[name] = true
	_links.clear()
	for t: Array in TIES[name]:
		if z.sim.has(t[0]) and z.sim.has(t[1]):
			z.sim.tie(t[0], t[1], z.sim.pos[t[0]].distance_to(z.sim.pos[t[1]]))
			_links.append([z.sim._links.back(), t[2]])
	_follow_body()
	_find_post()
	_strain = 0.0
	_draw()
	Sfx.play(&"bar_wrap", global_position)
	Game.noise(global_position, 6.0)
	if z.has_method("tied"):
		z.tied(name)


func unwrap() -> void:
	if not is_wrapped():
		return
	var z := body
	var name := zone
	body = null
	zone = &""
	for t: Array in TIES[name]:
		z.sim.untie(t[0], t[1])
	_links.clear()
	if _post:
		z.release(_post)
		_post.queue_free()
		_post = null
	z.bound.erase(name)
	top_level = false
	reparent(z.get_parent())
	add_to_group("items")
	collision_layer = 2
	collision_mask = 3
	freeze = false
	linear_velocity = global_basis.x * 0.8
	Sfx.play(&"metal_clank", global_position)
	if z.has_method("untied"):
		z.untied(name)


func _physics_process(dt: float) -> void:
	if not is_wrapped():
		if held_by == null:
			_relax(dt)
		return
	for t: Array in TIES[zone]:
		if zone != &"torso" and not (body.sim.has(t[0]) and body.sim.has(t[1])):
			unwrap()
			return
	if zone == &"torso" and line_of(body, zone).is_empty():
		unwrap()
		return
	# The joints are drawn together over a moment instead of snapping.
	for l in _links:
		l[0][2] = move_toward(l[0][2], l[1], dt * 1.2)
	_follow_body()
	if not body.has_method("resists_bar") and not body.is_dead():
		var before := _strain
		_strain += dt
		if int(before / 9.0) != int(_strain / 9.0):
			Sfx.play(&"metal_clank", global_position, -6.0)
		if _strain > ZOMBIE_SECONDS:
			unwrap()
			return
	_check_pry(dt / Engine.time_scale)


## Looks for something thin and fixed beside the body to be tied to.
func _find_post() -> void:
	var space := get_world_3d().direct_space_state
	var line := line_of(body, zone, false)
	if line.is_empty():
		return
	var from := line[0].lerp(line[1], 0.5)
	for i in 24:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24)
		var near := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 0.38, 1))
		if near.is_empty():
			continue
		var back := space.intersect_ray(PhysicsRayQueryParameters3D.create(near.position + dir * 0.22, from, 1))
		if back.is_empty() or back.collider != near.collider or back.position.distance_to(near.position) > 0.18:
			continue
		_post = Post.new()
		body.get_parent().add_child(_post)
		_post.global_position = from
		_pin(body, _post, TIES[zone][0][0] if zone != &"torso" else &"Chest")
		return


static func _pin(z: Zombie, post: Post, joint: StringName) -> void:
	var up: StringName = BodyPlan.PARENT[joint]
	z.grips[post] = {"part": up, "a": up, "b": joint, "t": 1.0, "at": post.global_position,
		"off": post.global_position - z.sim.pos[joint], "turn": Quaternion.IDENTITY}
	z._restart_pull()


func _follow_body() -> void:
	global_transform = _seat(body, zone)


func _check_pry(dt: float) -> void:
	var reach := 0.32 if zone == &"torso" else 0.17
	var middle := global_position - global_basis.x * (ZONES[zone][1] as float) * 0.5
	var prying := false
	if Game.player:
		for h in Game.player.hands:
			if h.item == null and h.is_fist() and h.trigger > 0.6 and h.global_position.distance_to(middle) < reach:
				prying = true
				h.buzz(0.5, 0.03)
	if prying and _pry == 0.0:
		Sfx.play(&"metal_bend", global_position)
	_pry = _pry + dt if prying else 0.0
	var open := 1.0 - 0.4 * clampf(_pry / PRY_SECONDS, 0.0, 1.0)
	if not is_equal_approx(open, bend):
		bend = open
		_draw()
	if _pry >= PRY_SECONDS:
		unwrap()


# --- Shape --------------------------------------------------------------------

## The line down the middle of the bar. Bending scales how sharply it curves, so
## the length never changes.
static func curve(amount: float, name: StringName) -> PackedVector3Array:
	var half := PackedVector3Array([Vector3.ZERO])
	var loop: Array = ZONES.get(name, ZONES[&"wrists"])
	var a: float = loop[0] * 0.5 + THICK
	var b: float = loop[1] * 0.5 + THICK
	var round_trip := PI * (3.0 * (a + b) - sqrt((3.0 * a + b) * (a + 3.0 * b)))
	var climb: float = loop[3] / round_trip * amount
	var ds := LENGTH * 0.5 / POINTS
	var t := 0.0
	var heading := 0.0
	var at := Vector3.ZERO
	const FINE := 6
	for i in POINTS:
		for k in FINE:
			var along := sqrt(pow(a * cos(t), 2) + pow(b * sin(t), 2))
			t += ds / FINE / along
			heading += a * b / pow(along, 3) * amount * ds / FINE
			at += Vector3(-sin(heading), climb, cos(heading)) * ds / FINE
		half.append(at)
	var out := PackedVector3Array()
	for i in range(POINTS, 0, -1):
		out.append(half[i] * Vector3(1, -1, -1))
	out.append_array(half)
	return out


func _draw(name: StringName = zone) -> void:
	var key := Vector2(snappedf(bend, 0.01), ZONES.keys().find(name))
	if key == _drawn or (key.x == 0.0 and _drawn.x == 0.0):
		return
	_drawn = key
	# A straight bar needs only its ends.
	var line := curve(bend, name) if key.x > 0.0 else PackedVector3Array([
		Vector3(0, 0, -LENGTH * 0.5), Vector3(0, 0, LENGTH * 0.5)])
	var n := line.size()
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var index := PackedInt32Array()
	for i in n:
		var way := (line[mini(i + 1, n - 1)] - line[maxi(i - 1, 0)]).normalized()
		var side := Vector3.UP.cross(way).normalized()
		var up := way.cross(side)
		for s in SIDES:
			var out := side * cos(TAU * s / SIDES) + up * sin(TAU * s / SIDES)
			normals.append(out)
			verts.append(line[i] + out * THICK)
	for i in n - 1:
		for s in SIDES:
			var p := i * SIDES + s
			var q := i * SIDES + (s + 1) % SIDES
			index.append_array([p, p + SIDES, q, q, p + SIDES, q + SIDES])
	for s in range(1, SIDES - 1):
		index.append_array([0, s, s + 1])
		var e := (n - 1) * SIDES
		index.append_array([e, e + s + 1, e + s])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh.mesh = m


## Stands in for a hand that never lets go.
class Post extends Node3D:
	var gripping: Enemy
