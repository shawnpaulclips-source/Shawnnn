class_name Weapon
extends Item
## An item with a modelled body. Handles the model, a second hand on it, where it
## hangs on you when you let go, and hitting with its own end.
##
## Marks are empty nodes in the .glb, here in item space: Grip, Grip2, Strike,
## EdgeA, EdgeB, Muzzle and so on. The item's origin is the middle of its box.

## The player pulled it out of an enemy's hand. `from` is the node that held it.
signal taken_from(from: Node3D)

const DIR := "res://models/weapons/%s.glb"
## Small things go to the left hip, long ones hang on the chest.
const SLOTS: Array[StringName] = [&"hip", &"chest"]

static var worn_in: Dictionary[StringName, Weapon] = {}

var model: Node3D
var parts: Dictionary[StringName, Node3D] = {}
var marks: Dictionary[StringName, Vector3] = {}
## 1 new, 0 worn out.
var condition := 1.0
var slot: StringName = &""
## The other hand, when it is helping to hold this.
var support: Hand
var support_mark := Vector3.ZERO
## Turn of the item in the fist before the grip point is lined up.
var turn := Basis.IDENTITY
## Ways to hold it, each {kind, a, b, turns, radius}: anywhere on the line a to b,
## at any of the turns. A closing hand gets whichever is nearest.
var grips: Array[Dictionary] = []
## The hold in use: handle, pistol, fore, pinch or palm. For posing fingers.
var grip_kind: StringName = &"handle"
var grip_radius := 0.016
var support_kind: StringName = &"fore"
var held_point := Vector3.ZERO
## For enemies who pick it up: harm per hit, reach past the fist, and if it bleeds.
var npc_damage := 14.0
var npc_reach := 0.3
var npc_cuts := false
## How loud a hit is, in metres.
var hit_noise := 4.0
var heaviness := 1.0

var _rest: Dictionary[StringName, Transform3D] = {}
var _before := Transform3D.IDENTITY
var _have_before := false
var _other_closed := false
var _knock := 0.0
var _hostile := 0.0
var _fists: Dictionary[Hand, bool] = {}


func build(file: String, name_shown: String, kilos: float, slot_kind: StringName = &"") -> void:
	title = name_shown
	mass = kilos
	slot = slot_kind
	heaviness = clampf(kilos * 0.9, 0.3, 4.0)
	var path := DIR % file
	if ResourceLoader.exists(path):
		model = (load(path) as PackedScene).instantiate()
	else:
		model = Node3D.new()
		Props._add(model, Props._box(0.04, 0.05, 0.3), Props._mat(Color(0.3, 0.3, 0.3)), Vector3(0, 0, -0.1)).name = "Body"
	var bounds := AABB()
	for n in model.get_children():
		if n is MeshInstance3D:
			var b: AABB = n.transform * n.get_aabb()
			bounds = b if not bounds.has_volume() else bounds.merge(b)
			parts[n.name] = n
			_rest[n.name] = n.transform
	var centre := bounds.get_center()
	model.position = -centre
	add_child(model)
	size = bounds.size
	for n: Node3D in model.get_children():
		if not n is MeshInstance3D:
			marks[n.name] = n.position - centre
	if not marks.has(&"Grip"):
		marks[&"Grip"] = -centre
	box(size.max(Vector3.ONE * 0.012))
	set_hold()


func set_hold() -> void:
	held_point = mark(&"Grip")
	hold = Transform3D(turn, -(turn * held_point))
	_grip = hold


func add_grip(kind: StringName, a: Vector3, b: Vector3, turns: Array[Basis], radius: float) -> void:
	grips.append({"kind": kind, "a": a, "b": b, "turns": turns, "radius": radius})


## Quarter or half turns about the length of the item, from a starting turn.
static func rolls(from: Basis, n: int) -> Array[Basis]:
	var out: Array[Basis] = []
	for i in n:
		out.append(from * Basis(Vector3.BACK, TAU * i / n))
	return out


## Settles the item into the hand the way it was reached for.
func _choose_grip(hand: Node3D) -> void:
	if grips.is_empty():
		set_hold()
		return
	var local := global_transform.affine_inverse() * hand.global_position
	var least := INF
	for g in grips:
		var p := Geometry3D.get_closest_point_to_segment(local, g.a, g.b)
		for t: Basis in g.turns:
			var palm := (global_basis.orthonormalized() * t.inverse()).get_rotation_quaternion()
			var cost := p.distance_to(local) * 9.0 + palm.angle_to(hand.global_basis.get_rotation_quaternion())
			if cost < least:
				least = cost
				held_point = p
				turn = t
				grip_kind = g.kind
				grip_radius = g.radius
	hold = Transform3D(turn, -(turn * held_point))


func mark(id: StringName) -> Vector3:
	return marks.get(id, Vector3.ZERO)


func at(id: StringName) -> Vector3:
	return global_transform * mark(id)


## Slides or turns a named part away from where it rests in the model.
func set_part(id: StringName, offset: Vector3, spin := Basis.IDENTITY) -> void:
	if parts.has(id):
		var r := _rest[id]
		parts[id].transform = Transform3D(r.basis * spin, r.origin + offset)


## Where loose things such as casings and dropped magazines belong.
static func world() -> Node:
	if is_instance_valid(Game.level):
		return Game.level
	return Game.get_tree().current_scene


static func enemies() -> Array[Node]:
	return Game.get_tree().get_nodes_in_group("enemies")


func other_hand() -> Hand:
	if held_by is Hand and held_by.player and held_by.player.hands.size() == 2:
		return held_by.player.hands[1 if held_by.left else 0]
	return null


func buzz(strength: float, seconds: float) -> void:
	if held_by is Hand:
		held_by.buzz(strength, seconds)
	if support:
		support.buzz(strength * 0.7, seconds)


# --- Held, hung up, dropped ---------------------------------------------------

func grabbed(hand: Node3D) -> void:
	for s in SLOTS:
		if worn_in.get(s) == self:
			worn_in.erase(s)
			collision_layer = 2
			collision_mask = 3
			reparent(world())
	_choose_grip(hand)
	super.grabbed(hand)
	support = null
	_have_before = false
	# The other hand may still be closed from holding this a moment ago.
	_other_closed = true


func released(velocity: Vector3, spin: Vector3) -> void:
	if support and support.item == null and support.is_fist():
		# The second hand still has it.
		var keeper := support
		support = null
		keeper.take(self)
		return
	support = null
	_have_before = false
	super.released(velocity, spin)
	if slot != &"" and velocity.length() < 1.6 and is_instance_valid(Game.player) and not is_instance_valid(worn_in.get(slot)):
		var near := 0.24 if slot == &"hip" else 0.42
		if at(&"Grip").distance_to(_slot_place().origin) < near:
			hang()


## Puts it in its place on the body.
func hang() -> void:
	worn_in[slot] = self
	freeze = true
	collision_layer = 0
	collision_mask = 0
	reparent(Game.player)
	_follow_slot()
	Sfx.play(&"item_stow", global_position)


func is_hung() -> bool:
	return worn_in.get(slot) == self


func _exit_tree() -> void:
	if is_queued_for_deletion() and is_hung():
		worn_in.erase(slot)


## Grip position and facing of this weapon's place on the body.
func _slot_place() -> Transform3D:
	var head := Game.player.camera.global_transform
	var ahead := -head.basis.z
	if absf(ahead.y) > 0.8:
		ahead = head.basis.y * -signf(ahead.y)
	var z := -Vector3(ahead.x, 0, ahead.z).normalized()
	var body := Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), head.origin)
	if slot == &"hip":
		var hip := body * Vector3(-0.21, 0, 0.0)
		hip.y = lerpf(Game.player.global_position.y, head.origin.y, 0.56)
		return Transform3D(body.basis * Basis(Vector3.RIGHT, -PI / 2), hip)
	# Across the chest, muzzle or head down to the left.
	return Transform3D(body.basis * Basis(Vector3.BACK, 0.9) * Basis(Vector3.UP, PI / 2), body * Vector3(0.10, -0.38, -0.20))


func _follow_slot() -> void:
	var t := _slot_place()
	global_transform = Transform3D(t.basis, t.origin - t.basis * mark(&"Grip"))


func follow() -> void:
	if not held_by:
		return
	var t := held_by.global_transform * _grip
	if support:
		var pivot := held_by.global_position
		var have := (t * support_mark - pivot).normalized()
		var want := (support.global_position - pivot).normalized()
		if have.dot(want) > -0.95:
			var q := Quaternion(have, want)
			t = Transform3D(Basis(q) * t.basis, pivot + q * (t.origin - pivot))
	global_transform = t


func _physics_process(dt: float) -> void:
	if is_hung():
		_follow_slot()
		return
	if held_by and not held_by is Hand:
		_watch_for_thief()
		return
	if held_by and not is_instance_valid(held_by):
		held_by = null
	_knock = maxf(0.0, _knock - dt)
	if _hostile > 0.0:
		_fly_at_player(dt)
	_update_support()


## The point on this weapon where a second hand may hold, nearest to `to`, or INF.
func support_point(_to: Vector3) -> Vector3:
	return mark(&"Grip2") if marks.has(&"Grip2") else Vector3.INF


func _update_support() -> void:
	var o := other_hand()
	if o == null:
		support = null
		return
	var closed := o.is_fist()
	if support and (not closed or o.item or o.gripping or o.global_position.distance_to(global_transform * support_mark) > 0.35):
		support = null
	if support == null and closed and not _other_closed and o.item == null and o.gripping == null:
		var p := support_point(global_transform.affine_inverse() * o.global_position)
		if p != Vector3.INF and o.global_position.distance_to(global_transform * p) < 0.13:
			support = o
			support_mark = p
			o.buzz(0.4, 0.04)
	_other_closed = closed


# --- In an enemy's hand --------------------------------------------------------

## Puts it in someone else's fist. `fist` uses the same axes as a player's hand.
func carry_by(fist: Node3D) -> void:
	if held_by is Hand:
		held_by.item = null
	support = null
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	held_by = fist
	if not grips.is_empty():
		turn = grips[0].turns[0]
		grip_kind = grips[0].kind
		grip_radius = grips[0].radius
	set_hold()
	npc_reach = maxf(0.1, size[size.max_axis_index()] * 0.5 + held_point.length())
	process_physics_priority = 10


func drop_from() -> void:
	if held_by and not held_by is Hand:
		held_by = null
		freeze = false
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO


## Throws it in an arc that reaches `target`, from wherever it is held.
func throw_at(target: Vector3, speed: float) -> void:
	drop_from()
	if get_parent() != world():
		reparent(world())
	var to := target - global_position
	var t := maxf(0.1, to.length() / maxf(speed, 1.0))
	linear_velocity = to / t + Vector3.UP * 4.9 * t
	angular_velocity = Vector3(randfn(0, 6), randfn(0, 6), randfn(0, 6))
	_hostile = 2.5


func _watch_for_thief() -> void:
	if not is_instance_valid(held_by):
		held_by = null
		freeze = false
		return
	follow()
	if not is_instance_valid(Game.player):
		return
	for h in Game.player.hands:
		var closed := h.is_fist()
		if closed and not _fists.get(h, true) and h.item == null and gap(h.global_position) < 0.09:
			if h.gripping:
				h.gripping.release(h)
			var from := held_by
			held_by = null
			h.take(self)
			taken_from.emit(from)
			_fists.clear()
			return
		_fists[h] = closed


func _fly_at_player(dt: float) -> void:
	_hostile -= dt
	var p := Game.player
	if not is_instance_valid(p) or linear_velocity.length() < 2.5:
		return
	var head := p.camera.global_position
	var near := Geometry3D.get_closest_point_to_segment(global_position, head, Vector3(head.x, p.global_position.y + 0.3, head.z))
	if near.distance_to(global_position) < 0.24:
		_hostile = 0.0
		p.hurt(npc_damage * 0.7, global_position)
		linear_velocity *= -0.2


# --- Hitting ------------------------------------------------------------------

## Replaces the ordinary handling in Hand. Subclasses say what hits.
func strike(_hand: Hand, dt: float) -> bool:
	# It is still sliding into the hand on the first step, so nothing counts yet.
	var was := _before if _have_before else global_transform
	_before = global_transform
	if _have_before and dt > 0.0:
		hit(was, global_transform, dt)
	_have_before = true
	return true


## Anything can be swung as a club. Guns hit with their middle.
func hit(was: Transform3D, now: Transform3D, dt: float) -> void:
	club(was, now, dt, Vector3.ZERO, 0.06)


func club(was: Transform3D, now: Transform3D, dt: float, head: Vector3, radius: float, weight := -1.0) -> float:
	var best := 0.0
	var heavy := (heaviness if weight < 0.0 else weight) * (1.25 if support else 1.0)
	for e: Enemy in enemies():
		var speed := e.blunt(get_instance_id(), was * head, now * head, radius, heavy, false, dt)
		if speed > 0.0:
			best = maxf(best, speed)
			landed(now * head, speed, e)
	if best == 0.0:
		knock_world(was * head, now * head, dt)
	return best


## Cuts with an edge. `passes` above 1 bites deeper for the same swing.
func cut(was: Transform3D, now: Transform3D, dt: float, a: Vector3, b: Vector3, passes: float, source := 0) -> float:
	var deepest := 0.0
	for e: Enemy in enemies():
		var left := passes
		while left > 0.01:
			# A dull edge counts for less travel. It still goes straight through.
			var share := minf(left, 1.0)
			var a0 := (now * a).lerp(was * a, share)
			var b0 := (now * b).lerp(was * b, share)
			var deep := e.blade(get_instance_id() + source, a0, b0, now * a, now * b, dt)
			deepest = maxf(deepest, deep)
			if deep <= 0.0:
				break
			left -= 1.0
	if deepest > 0.0:
		buzz(0.2 + deepest * 0.8, 0.03)
		BloodCoat.on(self).add(deepest * 0.04)
	return deepest


## A hit that connected.
func landed(where: Vector3, speed: float, _enemy: Enemy) -> void:
	buzz(1.0, 0.08)
	Game.noise(where, hit_noise)
	BloodCoat.on(self).add(clampf(speed * 0.03, 0.02, 0.2))


## Swinging into a wall or the floor: a clang that carries, and no cut.
func knock_world(from: Vector3, to: Vector3, dt: float) -> void:
	var speed := from.distance_to(to) / dt
	if _knock > 0.0 or speed < 2.0 or not is_inside_tree():
		return
	var hit_at := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to + (to - from).normalized() * 0.02, 1))
	if hit_at.is_empty():
		return
	_knock = 0.25
	buzz(0.8, 0.06)
	Game.noise(hit_at.position, hit_noise)
	on_world(hit_at.position, hit_at.normal, speed)


func on_world(where: Vector3, _normal: Vector3, speed: float) -> void:
	Sfx.play(&"metal_bar_hit", where, linear_to_db(clampf(speed / 6.0, 0.2, 1.0)))
