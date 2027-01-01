class_name Backpack
extends Item
## Worn on the back, or taken off, set down and opened. Things let go inside
## settle where they fit. Turn it over while it is open and it all drops out.

const ROOM := Vector3(0.27, 0.38, 0.17)
const LID_OPEN := 2.1

var contents: Array[Item] = []
var worn := false
var open := 0.0

## Set when it is about to be taken by its top loop rather than gripped.
var hang_next := false

var _hanging := false
var _lid: Node3D
var _tab: Node3D
var _puller: Node3D
var _clicked := false


func _ready() -> void:
	title = "Backpack"
	mass = 2.0
	size = Vector3(0.32, 0.46, 0.24)
	var canvas := Props._mat(Color(0.34, 0.35, 0.22), 0.95)
	canvas.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dark := Props._mat(Color(0.19, 0.19, 0.12), 0.95)
	var lining := Props._mat(Color(0.30, 0.26, 0.18), 1.0)
	var buckle := Props._mat(Color(0.3, 0.29, 0.25), 0.35, 0.8)
	var w := ROOM.x
	var h := ROOM.y
	var d := ROOM.z
	# Lies on its back (+Z up) when packed on the floor; stands on -Y otherwise.
	_wall(Vector3(w + 0.03, 0.015, d + 0.03), Vector3(0, -h / 2 - 0.0075, 0), canvas)
	_wall(Vector3(0.015, h, d + 0.03), Vector3(-w / 2 - 0.0075, 0, 0), canvas)
	_wall(Vector3(0.015, h, d + 0.03), Vector3(w / 2 + 0.0075, 0, 0), canvas)
	_wall(Vector3(w, h, 0.015), Vector3(0, 0, -d / 2 - 0.0075), canvas)
	_wall(Vector3(w, h, 0.015), Vector3(0, 0, d / 2 + 0.0075), canvas)
	Props._add(self, Props._box(w - 0.004, 0.002, d - 0.004), lining, Vector3(0, -h / 2 + 0.001, 0))
	Props._add(self, Props._box(0.21, 0.17, 0.05), canvas, Vector3(0, -0.08, d / 2 + 0.035))
	Props._add(self, Props._box(0.22, 0.05, 0.056), dark, Vector3(0, 0.0, d / 2 + 0.036))
	for s in [-1.0, 1.0]:
		Props._add(self, Props._box(0.045, 0.17, 0.10), canvas, Vector3(s * (w / 2 + 0.03), -0.09, 0))
		Props._add(self, Props._box(0.022, 0.40, 0.006), dark, Vector3(s * 0.085, 0, d / 2 + 0.019))
		Props._add(self, Props._box(0.032, 0.02, 0.012), buckle, Vector3(s * 0.085, 0.08, d / 2 + 0.024))
		for k in 7:
			var t := k / 6.0
			Props._add(self, Props._box(0.05, 0.075, 0.012), dark,
				Vector3(s * 0.085, lerpf(0.17, -0.17, t), -d / 2 - 0.02 - sin(t * PI) * 0.06),
				Vector3(cos(t * PI) * -0.8, 0, 0))
	Props._add(self, Props._box(0.10, 0.012, 0.02), dark, Vector3(0, h / 2 + 0.028, -d / 2 - 0.006))

	_lid = Node3D.new()
	_lid.position = Vector3(0, h / 2 + 0.004, -d / 2 - 0.008)
	add_child(_lid)
	Props._add(_lid, Props._box(w + 0.045, 0.018, d + 0.045), canvas, Vector3(0, 0.009, d / 2 + 0.01))
	Props._add(_lid, Props._box(w + 0.045, 0.06, 0.012), canvas, Vector3(0, -0.024, d + 0.027))
	_tab = Node3D.new()
	_tab.position = Vector3(0, -0.045, d + 0.035)
	_lid.add_child(_tab)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.009
	ring.outer_radius = 0.016
	Props._add(_tab, ring, Props._mat(Color(0.75, 0.5, 0.08), 0.4, 0.5), Vector3.ZERO, Vector3(PI / 2, 0, 0))

	box(Vector3(w + 0.03, h + 0.04, d + 0.03))


func loop_position() -> Vector3:
	return to_global(Vector3(0, ROOM.y / 2 + 0.03, -ROOM.z / 2 - 0.006))


## Held by the loop it hangs straight down with the opening toward you. Gripped
## anywhere else it turns with your hand, which is how you tip it out.
func grabbed(hand: Node3D) -> void:
	_hanging = hang_next or hand.global_position.distance_to(loop_position()) < 0.07
	hang_next = false
	super.grabbed(hand)


func follow() -> void:
	if not (held_by and _hanging and Game.player):
		super.follow()
		return
	var z := (Game.player.camera.global_position - held_by.global_position) * Vector3(1, 0, 1)
	z = z.normalized() if z.length() > 0.05 else Vector3.BACK
	var b := Basis(Vector3.UP.cross(z), Vector3.UP, z)
	global_transform = Transform3D(b, held_by.global_position - b * Vector3(0, ROOM.y / 2 + 0.03, -ROOM.z / 2 - 0.006))


func _wall(s: Vector3, at: Vector3, mat: Material) -> void:
	Props._add(self, Props._box(s.x, s.y, s.z), mat, at)


func tab_position() -> Vector3:
	return _tab.global_position


func pull_lid(hand: Node3D) -> void:
	_puller = hand


func let_go_lid(hand: Node3D) -> void:
	if _puller == hand:
		_puller = null


func is_open() -> bool:
	return open > 0.9


func _physics_process(dt: float) -> void:
	if _puller:
		var at := to_local(_puller.global_position) - _lid.position
		var want := clampf(atan2(at.y + 0.045, at.z), 0.0, LID_OPEN)
		if at.z < 0.0 and at.y < 0.0:
			want = LID_OPEN
		open = move_toward(open, want, dt * 9.0)
	elif open > 0.05:
		# Past halfway it falls open. Before that it drops shut.
		open = move_toward(open, LID_OPEN if open > 0.9 else 0.0, dt * 4.0)
	if is_open() != _clicked:
		_clicked = is_open()
		Sfx.play(&"backpack_unzip" if _clicked else &"backpack_zip", global_position)
	_lid.rotation.x = -open
	if is_open() and not worn and global_basis.y.y < -0.45 and not contents.is_empty():
		_dump()


func _dump() -> void:
	for i in contents.duplicate():
		remove(i)
		i.released(Vector3(randfn(0, 0.15), -0.5, randfn(0, 0.15)), Vector3(randfn(0, 2), 0, randfn(0, 2)))
	Sfx.play(&"item_stow", global_position)


## True when a point is in the mouth or body of an open pack.
func accepts(at: Vector3) -> bool:
	var p := to_local(at)
	return is_open() and absf(p.x) < ROOM.x * 0.6 and absf(p.z) < ROOM.z * 0.75 \
		and p.y > -ROOM.y * 0.5 and p.y < ROOM.y * 0.5 + 0.14


## True when a hand has actually gone in through the top, not through the cloth.
func reached_into(at: Vector3) -> bool:
	var p := to_local(at).abs()
	return is_open() and p.x < ROOM.x * 0.5 and p.z < ROOM.z * 0.5 + 0.01 and p.y < ROOM.y * 0.5 + 0.06


## Lets an item settle inside. False when there is no room for it.
func stow(item: Item) -> bool:
	if item == self:
		return false
	var turn := Packing.snap((global_basis.orthonormalized().inverse() * item.global_basis).orthonormalized())
	var size_in := Packing.turned(item.size, turn)
	var at := Packing.place(ROOM, size_in, to_local(item.global_position), _boxes())
	if at == Vector3.INF:
		# Try standing it up before giving up, the way you would.
		for other in [turn * Basis(Vector3.RIGHT, PI / 2), turn * Basis(Vector3.BACK, PI / 2), turn * Basis(Vector3.UP, PI / 2)]:
			other = Packing.snap(other)
			size_in = Packing.turned(item.size, other)
			at = Packing.place(ROOM, size_in, to_local(item.global_position), _boxes())
			if at != Vector3.INF:
				turn = other
				break
	if at == Vector3.INF:
		return false
	item.held_by = null
	item.freeze = true
	item.pack = self
	item.collision_layer = 0
	item.collision_mask = 0
	item.reparent(self)
	contents.append(item)
	var tween := item.create_tween().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(item, "transform", Transform3D(turn, at), 0.14)
	item.set_meta("rest", AABB(at - size_in * 0.5, size_in))
	item.set_meta("settle", tween)
	Sfx.play(&"item_stow", global_position)
	return true


func _boxes() -> Array[AABB]:
	var out: Array[AABB] = []
	for c in contents:
		out.append(c.get_meta("rest"))
	return out


func remove(item: Item) -> void:
	if not contents.has(item):
		return
	contents.erase(item)
	(item.get_meta("settle") as Tween).kill()
	item.pack = null
	item.collision_layer = 2
	item.collision_mask = 3
	item.reparent(get_parent_node_3d() if not worn else get_tree().current_scene)
	_settle()


## Things above a gap drop into it.
func _settle() -> void:
	var order := contents.duplicate()
	order.sort_custom(func(a: Item, b: Item) -> bool: return a.get_meta("rest").position.y < b.get_meta("rest").position.y)
	var done: Array[AABB] = []
	for c: Item in order:
		var b: AABB = c.get_meta("rest")
		var low := -ROOM.y * 0.5
		for o in done:
			if b.position.x < o.end.x - 0.001 and b.end.x > o.position.x + 0.001 \
					and b.position.z < o.end.z - 0.001 and b.end.z > o.position.z + 0.001:
				low = maxf(low, o.end.y)
		b.position.y = low
		done.append(b)
		c.set_meta("rest", b)
		# Two tweens on one item fight, and the loser keeps running after it leaves the pack.
		(c.get_meta("settle") as Tween).kill()
		var t := c.create_tween().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		t.tween_property(c, "position", b.get_center(), 0.16)
		c.set_meta("settle", t)
