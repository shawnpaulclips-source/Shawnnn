class_name Hand
extends Node3D
## One hand. Something else sets its transform, grip and trigger each step: the
## headset controllers in play, a script in tests. Axes follow the OpenXR grip
## pose: -Z leaves the thumb side of the fist, the way a held stick points, the
## knuckles face -Y and the wrist is at +Y.

const GRAB_REACH := 0.11

var left := false
var grip := 0.0
var trigger := 0.0
var player: Player
var item: Item
var gripping: Enemy
var velocity := Vector3.ZERO
var spin := Vector3.ZERO
var controller: XRController3D

var _was := Transform3D.IDENTITY
var _blade_was: Array[Vector3] = []
var _closed := false
var _in_flesh := false
var _used := false
var _lid: Backpack
var _fingers: Array[Node3D] = []
var _thumb: Node3D
var _trail: Array[Vector3] = []


func _ready() -> void:
	add_to_group("player_hand")
	_build()
	_was = global_transform


func is_fist() -> bool:
	return grip > 0.5


func buzz(strength: float, seconds: float) -> void:
	if controller:
		controller.trigger_haptic_pulse("haptic", 0.0, clampf(strength, 0.0, 1.0), seconds, 0.0)


func step(world_dt: float) -> void:
	# Your hands move in real time even when the world is slowed.
	var dt := world_dt / Engine.time_scale
	_trail.append((global_position - _was.origin) / dt)
	if _trail.size() > 5:
		_trail.pop_front()
	velocity = Vector3.ZERO
	for v in _trail:
		velocity += v / _trail.size()
	var turn := (global_basis * _was.basis.inverse()).orthonormalized().get_rotation_quaternion()
	spin = turn.get_axis() * turn.get_angle() / dt if turn.get_angle() > 0.001 else Vector3.ZERO

	var closed := grip > (0.35 if _closed else 0.6)
	if closed and not _closed:
		_close()
	elif not closed and _closed:
		_let_go()
	_closed = closed
	var used := trigger > 0.6
	if used and not _used and item:
		item.use()
	_used = used
	if item and player and item.global_position.distance_to(player.mouth_position()) < 0.16:
		item.at_mouth(player, world_dt)

	if item:
		item.follow()
	_fight(dt)
	_was = global_transform
	_curl(dt)


func take(new_item: Item) -> void:
	gripping = null
	item = new_item
	item.grabbed(self)
	_blade_was.clear()
	visible = true
	buzz(0.7, 0.08)
	if item is LimbItem or item is BitItem:
		bloody(0.4)


## Blood on the hand itself. It dries brown until washed.
func bloody(amount: float) -> void:
	BloodCoat.on(self).add(amount)


func _close() -> void:
	if item:
		return
	var at := global_position
	if player and player.try_reach_back(self):
		return
	# Nearest thing wins: lid tab, loose item, then flesh.
	for b: Backpack in get_tree().get_nodes_in_group("items").filter(func(i: Node) -> bool: return i is Backpack):
		if not b.worn and b.tab_position().distance_to(at) < 0.08:
			_lid = b
			b.pull_lid(self)
			buzz(0.3, 0.04)
			return
	var best: Item = null
	var best_gap := GRAB_REACH
	for i: Item in get_tree().get_nodes_in_group("items"):
		if i.held_by or (i is Backpack and i.worn):
			continue
		if i.pack and (i.pack.worn or not i.pack.reached_into(at)):
			continue
		var g := i.gap(at) + (0.045 if i is Backpack else 0.0)
		if g < best_gap:
			best_gap = g
			best = i
	if best:
		take(best)
		Sfx.play(&"item_grab", at)
		return
	for z: Enemy in get_tree().get_nodes_in_group("enemies"):
		if z.grab(self, at):
			gripping = z
			buzz(0.5, 0.06)
			Sfx.play(&"organ_squish", at, -8.0)
			return


func _let_go() -> void:
	if _lid:
		_lid.let_go_lid(self)
		_lid = null
	if gripping:
		gripping.release(self)
		gripping = null
	if item == null:
		return
	var dropped := item
	item = null
	_blade_was.clear()
	if player and player.try_put_away(self, dropped):
		return
	for b: Node in get_tree().get_nodes_in_group("items"):
		if b is Backpack and b != dropped and not b.worn and b.accepts(dropped.global_position):
			if b.stow(dropped):
				buzz(0.4, 0.05)
				return
			buzz(1.0, 0.25)
	dropped.released(velocity * 1.1, spin)


func _fight(dt: float) -> void:
	if item and item.strike(self, dt):
		return
	var zombies := get_tree().get_nodes_in_group("enemies")
	if item and item.has_blade():
		var base := item.to_global(item.blade_base)
		var tip := item.to_global(item.blade_tip)
		var cut_now := false
		if _blade_was.size() == 2:
			for z: Enemy in zombies:
				var deep := z.blade(get_instance_id(), _blade_was[0], _blade_was[1], base, tip, dt)
				if deep > 0.0:
					if not _in_flesh and item is BitItem:
						item.wear_out()
					cut_now = true
					BloodCoat.on(item).add(deep * 0.05)
					# Bone answers with a heavier buzz. The blade itself never stops.
					buzz(0.2 + deep * 0.8, 0.03)
		_blade_was = [base, tip]
		_in_flesh = cut_now
	elif item and not item is Backpack:
		var head := item.global_position
		var motion := (global_transform * _was.affine_inverse() * head)
		for z: Enemy in zombies:
			if z.blunt(get_instance_id(), head - (motion - head), head, 0.07, clampf(item.mass * 0.7, 0.4, 2.0), false, dt) > 0.0:
				buzz(0.9, 0.08)
	elif item == null and gripping == null:
		for z: Enemy in zombies:
			if z.blunt(get_instance_id(), _was.origin, global_position, 0.05, 1.0, not is_fist(), dt) > 0.0:
				buzz(1.0, 0.09)
				bloody(0.06)


# --- Looks --------------------------------------------------------------------

func _build() -> void:
	var s := -1.0 if left else 1.0
	var skin := Props._mat(Color(0.52, 0.34, 0.25), 0.65)
	var glove := Props._mat(Color(0.12, 0.125, 0.09), 0.95)
	var cuff := Props._mat(Color(0.23, 0.25, 0.16), 0.95)
	_pill(self, glove, 0.021, 0.085, Vector3(0.022 * s, -0.004, -0.018), Vector3(0, 0, 0))
	_pill(self, glove, 0.021, 0.085, Vector3(0.022 * s, -0.004, 0.018), Vector3(0, 0, 0))
	_pill(self, glove, 0.020, 0.080, Vector3(0.022 * s, -0.004, 0.0), Vector3(0, 0, 0))
	for k in 4:
		var root := Node3D.new()
		root.position = Vector3(0.022 * s, -0.034 + absf(k - 1.3) * 0.002, -0.030 + k * 0.0195)
		add_child(root)
		_fingers.append(root)
		var at: Node3D = root
		for j in 3:
			var n: float = [0.040, 0.027, 0.021][j] * (1.0 - absf(k - 1.2) * 0.07)
			_pill(at, glove if j == 0 else skin, 0.0098 - j * 0.0009, n + 0.018, Vector3(0, -n * 0.5, 0), Vector3.ZERO)
			if j < 2:
				var next := Node3D.new()
				next.position.y = -n
				at.add_child(next)
				at = next
	_thumb = Node3D.new()
	_thumb.position = Vector3(0.010 * s, 0.022, -0.036)
	add_child(_thumb)
	_pill(_thumb, glove, 0.0125, 0.05, Vector3(0, -0.018, 0), Vector3.ZERO)
	_pill(_thumb, skin, 0.0108, 0.044, Vector3(-0.004 * s, -0.05, 0.002), Vector3(0, 0, -0.25 * s))
	var arm := CylinderMesh.new()
	arm.top_radius = 0.045
	arm.bottom_radius = 0.029
	arm.height = 0.22
	Props._add(self, arm, cuff, Vector3(0.022 * s, 0.155, 0.0))
	Props._add(self, Props._can(0.033, 0.03), glove, Vector3(0.022 * s, 0.052, 0.0))


static func _pill(to: Node3D, mat: Material, r: float, h: float, at: Vector3, turn: Vector3) -> void:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = maxf(h, r * 2.0)
	c.radial_segments = 12
	c.rings = 4
	Props._add(to, c, mat, at, turn)


func _curl(dt: float) -> void:
	var s := -1.0 if left else 1.0
	for k in 4:
		var c := maxf(grip, trigger) if k == 0 else grip
		if item:
			c = 0.82
		var node: Node3D = _fingers[k]
		for j in 3:
			var want: float = (0.12 + c * [1.35, 1.75, 1.1][j]) * -s
			node.rotation.z = lerp_angle(node.rotation.z, want, minf(1.0, dt * 22.0))
			if j < 2:
				node = node.get_child(node.get_child_count() - 1)
	var fold := 1.0 if item else grip
	_thumb.rotation = _thumb.rotation.lerp(Vector3(0.9 - fold * 0.75, 0, -(0.1 + fold * 0.55) * s), minf(1.0, dt * 18.0))
