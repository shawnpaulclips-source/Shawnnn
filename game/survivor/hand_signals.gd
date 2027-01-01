class_name HandSignals
extends RefCounted
## Reads orders from the player's empty hands. Every signal needs an arm held
## away from the body, so ordinary movement does not give orders.
## Flat palm toward them: stay. Two scoops of an open hand toward you: follow.
## Point (fist, finger off the trigger) at an item: fetch. At the dead: bait.
## At the ground, a cupboard or a doorway: search there.

const HOLD := 0.7

var marker: MeshInstance3D
var _held: Dictionary[Hand, float] = {}
var _sign: Dictionary[Hand, StringName] = {}
var _scoops: Dictionary[Hand, Array] = {}
var _clock := 0.0
var _rest := 0.0


func read(player: Player, who: Survivor, dt: float) -> Dictionary:
	_clock += dt
	_rest = maxf(0.0, _rest - dt)
	marker.visible = false
	for h in player.hands:
		var got := _look(h, player, who)
		if got.is_empty() or got.order != _sign.get(h, &""):
			_held[h] = 0.0
		_sign[h] = got.get("order", &"")
		if got.is_empty() or _rest > 0.0:
			continue
		_held[h] += dt
		if got.has("at"):
			marker.visible = true
			marker.global_position = got.at + Vector3(0, 0.02, 0)
			marker.scale = Vector3.ONE * lerpf(2.2, 1.0, clampf(_held[h] / HOLD, 0.0, 1.0))
		if got.order == &"follow" or _held[h] >= HOLD:
			_rest = 1.2
			_held[h] = 0.0
			h.buzz(0.5, 0.08)
			return got
	return {}


func _look(h: Hand, player: Player, who: Survivor) -> Dictionary:
	if h.item or h.gripping:
		return {}
	var reach := (h.global_position - player.camera.global_position) * Vector3(1, 0, 1)
	if reach.length() < 0.3 or h.global_position.y < player.camera.global_position.y - 0.6:
		return {}
	var palm := h.global_basis.x * (1.0 if h.left else -1.0)
	var to_them := (who.sim.pos[&"UpperChest"] - h.global_position).normalized()
	var to_me := (player.camera.global_position - Vector3(0, 0.3, 0) - h.global_position).normalized()
	if h.grip < 0.2:
		if _scooped(h, palm, to_me):
			return {"order": &"follow"}
		# Fingers up, palm out. A hand resting open at your side is not an order.
		if palm.dot(to_them) > 0.75 and h.global_basis.y.y < -0.5 and h.velocity.length() < 0.5:
			return {"order": &"stay"}
		return {}
	if h.grip > 0.6 and h.trigger < 0.15 and h.velocity.length() < 0.45:
		return _pointed(h, who)
	return {}


func _scooped(h: Hand, palm: Vector3, to_me: Vector3) -> bool:
	var s: Array = _scoops.get_or_add(h, [])
	var toward := h.velocity.dot(to_me)
	if palm.dot(to_me) > 0.3 and toward > 0.6:
		if not h.has_meta("scoop"):
			h.set_meta("scoop", true)
			s.append(_clock)
	elif toward < 0.0 and h.has_meta("scoop"):
		h.remove_meta("scoop")
	while not s.is_empty() and _clock - s[0] > 1.6:
		s.pop_front()
	if s.size() >= 2:
		s.clear()
		return true
	return false


func _pointed(h: Hand, who: Survivor) -> Dictionary:
	var from := h.global_position
	var dir := -h.global_basis.y
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 25.0, 1)
	var hit := who.sim.space.intersect_ray(q)
	var reach := from.distance_to(hit.position) + 0.4 if not hit.is_empty() else 25.0
	var best := {}
	var near := 0.10
	for e: Enemy in who.get_tree().get_nodes_in_group("enemies"):
		if e is Zombie and e != who and not e.is_dead():
			var off := _off(from, dir, e.sim.pos[&"Chest"], reach)
			if off < near + 0.06:
				return {"order": &"bait", "at": e.global_position}
	for i: Item in who.get_tree().get_nodes_in_group("items"):
		if who._is_loose(i):
			var off := _off(from, dir, i.global_position, reach)
			if off < near:
				near = off
				best = {"order": &"fetch", "at": i.global_position, "item": i}
	if not best.is_empty():
		return best
	if hit.is_empty() or hit.position.distance_to(from) < 1.2:
		return {}
	return {"order": &"search", "at": hit.position}


## How far off the pointing line something is, as an angle.
static func _off(from: Vector3, dir: Vector3, at: Vector3, reach: float) -> float:
	var to := at - from
	return dir.angle_to(to) if to.length() < reach else INF
