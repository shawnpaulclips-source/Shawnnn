class_name WLOpenable
extends Node3D
## Doors, cupboards, drawers, fridges, lids and mattresses. All open by hand, all
## creak when eased and bang when slammed.

signal opened
signal battered_down

enum Kind { HINGE, DRAWER, LID }

const LOUD := 22.0

var kind := Kind.HINGE
var size := Vector3(0.9, 2.02, 0.045)
## Radians for hinges and lids, metres for drawers.
var limit := 1.9
## +1 or -1: which way a hinge swings.
var swing := 1.0
var value := 0.0
## Anything but empty keeps it shut. "pry" gives to a crowbar or an axe.
var locked := ""
var is_door := false
var handles: Array[WLHandle] = []
var strength := 7
var contents: Array[Item] = []

var panel: AnimatableBody3D
var _shape: CollisionShape3D
var _speed := 0.0
var _offset := 0.0
var _creak := 0.0
var _was_open := false
var _pry := 0.0
var _windows: Array[Dictionary] = []


static func make(into: Node3D, xf: Transform3D, which: Kind, panel_size: Vector3, how_far: float,
		tex: StringName, tint := Color(1, 1, 1, 0.8), turn_way := 1.0, dark := true) -> WLOpenable:
	var o := WLOpenable.new()
	o.kind = which
	o.size = panel_size
	o.limit = how_far
	o.swing = turn_way
	o.transform = xf
	if into is WLLevel:
		var back := xf.affine_inverse()
		for w in (into as WLLevel).b.windows:
			if (w.at as Vector3).distance_to(xf.origin) < 7.0:
				o._windows.append({"at": back * (w.at as Vector3), "out": back.basis * (w.out as Vector3), "size": w.size})
	o._build(tex, tint, dark)
	into.add_child(o)
	return o


func _build(tex: StringName, tint: Color, dark: bool) -> void:
	panel = AnimatableBody3D.new()
	panel.sync_to_physics = false
	add_child(panel)
	var b := WLBuild.new()
	b.windows = _windows
	if dark:
		b.rooms = [AABB(Vector3.ONE * -9, Vector3.ONE * 18)]
	var mid := Vector3.ZERO
	match kind:
		Kind.HINGE:
			mid = Vector3(size.x * 0.5, size.y * 0.5, 0)
		Kind.LID:
			mid = Vector3(0, 0, size.z * 0.5)
	b.box(mid, size, tex, tint, Basis.IDENTITY, false, 1.1)
	var steel := Color(0.55, 0.5, 0.42, 0.35)
	match kind:
		Kind.HINGE:
			var big := size.y > 1.5
			var y := 1.0 if big else size.y * 0.5
			if big:
				# Raised panels, so a door reads as a door.
				for s: float in [-1.0, 1.0]:
					for r: Array in [[0.28, 0.62], [1.42, 0.9]]:
						b.box(Vector3(size.x * 0.5, r[0] + 0.12, s * (size.z * 0.5 + 0.004)),
							Vector3(size.x * 0.62, r[1] * 0.75, 0.01), tex, tint.darkened(0.22), Basis.IDENTITY, false)
			for s: float in [-1.0, 1.0] if big else [1.0]:
				b.tube([Vector3(size.x - 0.07, y - 0.05, s * (size.z * 0.5 + 0.045)),
					Vector3(size.x - 0.07, y + 0.05, s * (size.z * 0.5 + 0.045))], [0.011, 0.011], &"metal", steel, 6)
				for e: float in [-0.05, 0.05]:
					b.tube([Vector3(size.x - 0.07, y + e, s * size.z * 0.5), Vector3(size.x - 0.07, y + e, s * (size.z * 0.5 + 0.045))],
						[0.009, 0.009], &"metal", steel, 5)
				_handle(Vector3(size.x - 0.07, y, s * (size.z * 0.5 + 0.045)), Vector3(0.05, 0.16, 0.05))
		Kind.DRAWER:
			b.box(Vector3(0, 0, size.z * 0.5 + 0.03), Vector3(minf(0.14, size.x * 0.5), 0.016, 0.016), &"metal", steel, Basis.IDENTITY, false)
			# Tray behind the front.
			var deep := limit + 0.06
			b.box(Vector3(0, -size.y * 0.5 + 0.012, -deep * 0.5), Vector3(size.x - 0.05, 0.012, deep), &"floor", tint.darkened(0.3), Basis.IDENTITY, false)
			for s: float in [-1.0, 1.0]:
				b.box(Vector3(s * (size.x * 0.5 - 0.03), -0.02, -deep * 0.5), Vector3(0.012, size.y * 0.7, deep), &"floor", tint.darkened(0.3), Basis.IDENTITY, false)
			b.box(Vector3(0, -0.02, -deep), Vector3(size.x - 0.05, size.y * 0.7, 0.012), &"floor", tint.darkened(0.3), Basis.IDENTITY, false)
			_handle(Vector3(0, 0, size.z * 0.5 + 0.03), Vector3(size.x * 0.6, 0.06, 0.05))
		Kind.LID:
			_handle(Vector3(0, 0, size.z), Vector3(size.x * 0.8, size.y, 0.08))
	b.finish(panel)
	for m: MeshInstance3D in panel.find_children("*", "MeshInstance3D", false, false):
		m.visibility_range_end = 32.0 if kind == Kind.HINGE and size.y > 1.5 else 11.0
	if kind == Kind.HINGE and size.y > 1.5:
		is_door = true
		_shape = CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = size
		_shape.shape = s
		_shape.position = mid
		panel.add_child(_shape)


func _handle(at: Vector3, reach: Vector3) -> void:
	var h := WLHandle.new()
	h.position = at
	h.reach = reach
	h.moved = _follow_hand
	h.taken = _taken
	panel.add_child(h)
	handles.append(h)


func handle_position() -> Vector3:
	return handles[0].global_position


func is_shut() -> bool:
	return value < 0.2 * limit


func _angle(at: Vector3) -> float:
	var p := to_local(at)
	match kind:
		Kind.HINGE:
			return atan2(-p.z, p.x) * swing
		Kind.LID:
			return atan2(p.y, maxf(p.z, 0.02))
	return p.z


func _taken(hand: Node3D) -> void:
	_offset = value - _angle(hand.global_position)
	if locked != "":
		Sfx.play(&"door_rattle", global_position, -4.0)
		Game.noise(global_position, 5.0)


func _follow_hand(at: Vector3) -> void:
	if locked != "" or wedged():
		return
	var dt := get_physics_process_delta_time()
	var want := clampf(_angle(at) + _offset, 0.0, limit)
	_speed = clampf((want - value) / dt, -14.0, 14.0)


## Something heavy stands against it.
func wedged() -> bool:
	if not is_door or value > 0.1:
		return false
	var mid := global_transform * Vector3(size.x * 0.5, 0.4, 0)
	for i: Item in get_tree().get_nodes_in_group("items"):
		if i.mass >= 4.0 and not i.held_by and not i.pack and i.global_position.distance_to(mid) < 0.75:
			return true
	return false


func _physics_process(dt: float) -> void:
	_pry_check(dt)
	_mind_contents()
	var held := handles.any(func(h: WLHandle) -> bool: return h.held_by != null)
	if absf(_speed) < 0.01:
		if _shape:
			_shape.disabled = not is_shut()
		return
	var was := value
	value = clampf(value + _speed * dt, 0.0, limit)
	var moved := absf(value - was)
	_creak += moved
	if _creak > 0.45 * limit / 1.9 and absf(_speed) < 2.4:
		_creak = 0.0
		Sfx.play(&"door_creak" if kind != Kind.DRAWER else &"drawer", global_position, -6.0)
		Game.noise(global_position, 4.0)
	if moved > 0.0 and (value <= 0.0 or value >= limit) and absf(_speed) > (3.4 if kind != Kind.DRAWER else 1.5):
		Sfx.play(&"door_bang", global_position, 2.0 if is_door else -6.0)
		Game.noise(global_position, LOUD if is_door else 8.0)
		for h in handles:
			if h.held_by:
				h.held_by.buzz(0.8, 0.08)
	if value <= 0.0 or value >= limit:
		_speed = 0.0
	elif held:
		_speed = 0.0
	else:
		_speed = move_toward(_speed, 0.0, dt * 3.5)
	_apply()


func _apply() -> void:
	match kind:
		Kind.HINGE:
			panel.rotation.y = value * swing
		Kind.LID:
			panel.rotation.x = -value
		Kind.DRAWER:
			panel.position.z = value
	if _shape:
		_shape.disabled = not is_shut()
	var now := not is_shut()
	if now and not _was_open:
		opened.emit()
	_was_open = now


func set_value(v: float) -> void:
	value = clampf(v, 0.0, limit)
	_speed = 0.0
	_apply()


## Puts loot inside. It cannot be reached until this is open.
func put(item: Item, at: Vector3, rides := false) -> void:
	(panel if rides else self as Node3D).add_child(item)
	item.position = at
	item.freeze = true
	item.remove_from_group("items")
	contents.append(item)
	WLLevel.near_only(item, 7.0)


func _mind_contents() -> void:
	for i: Item in contents.duplicate():
		if not is_instance_valid(i):
			contents.erase(i)
			continue
		var reachable := not is_shut()
		if reachable != i.is_in_group("items"):
			if reachable:
				i.add_to_group("items")
			else:
				i.remove_from_group("items")
		if i.held_by:
			contents.erase(i)
			i.reparent.call_deferred(Game.level)


## Crowbars and axes open what hands cannot.
func _pry_check(dt: float) -> void:
	if locked != "pry" or Game.player == null:
		return
	for h in Game.player.hands:
		if h.item and not h.item is WLHandle and h.item.mass >= 0.9 \
				and h.global_position.distance_to(handle_position()) < 0.75 and h.velocity.length() > 0.6:
			var tool := h.item.title.to_lower()
			_pry += dt * (1.0 if tool.contains("crow") or tool.contains("axe") or tool.contains("hatchet") else 0.3)
			h.buzz(0.5, 0.03)
			if _pry > 1.2:
				locked = ""
				Sfx.play(&"wood_crack", global_position, 2.0)
				Game.noise(global_position, 20.0)
				_speed = 2.0


## One of the dead hits it. Gives way after enough of them.
func batter() -> void:
	if not is_shut():
		return
	strength -= 0 if wedged() and randf() < 0.6 else 1
	Sfx.play(&"door_bang", global_position + Vector3.UP, 0.0)
	panel.rotation.y = randf_range(-0.03, 0.03)
	if strength <= 0:
		locked = ""
		_speed = 9.0
		battered_down.emit()
