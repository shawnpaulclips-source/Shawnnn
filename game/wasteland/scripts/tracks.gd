class_name WLTracks
extends Node3D
## Footprints in the ash, and marks drawn on walls with chalk or blood. Both are
## single meshes however many there are.

const PRINTS := 400
const MARKS := 500

var level: WLLevel
var _prints: MultiMesh
var _marks: MultiMesh
var _next := [0, 0]
var _walked := Vector3.INF
var _left := false
var _seen: Dictionary[int, int] = {}
var _last_mark: Dictionary[int, Vector3] = {}


func _ready() -> void:
	_prints = _ring(PRINTS, Vector2(0.1, 0.27), Color(0.05, 0.04, 0.035, 0.55), false)
	_marks = _ring(MARKS, Vector2(0.016, 0.016), Color.WHITE, true)


func _ring(n: int, size: Vector2, color: Color, tinted: bool) -> MultiMesh:
	var mesh := CylinderMesh.new()
	# A squashed disc makes a shoe shape or a chalk dot.
	mesh.top_radius = 0.5
	mesh.bottom_radius = 0.5
	mesh.height = 0.002
	mesh.radial_segments = 10
	mesh.rings = 0
	mesh.cap_bottom = false
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if color.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	m.vertex_color_use_as_albedo = tinted
	mesh.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = tinted
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0
	mm.set_meta("size", size)
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.custom_aabb = AABB(Vector3(-60, -3, -140), Vector3(120, 12, 160))
	add_child(node)
	return mm


func _put(mm: MultiMesh, which: int, at: Transform3D, color := Color.WHITE) -> void:
	var k: int = _next[which]
	mm.set_instance_transform(k, at)
	if mm.use_colors:
		mm.set_instance_color(k, color)
	_next[which] = (k + 1) % mm.instance_count
	mm.visible_instance_count = maxi(mm.visible_instance_count, k + 1)


## One print. A dragged foot leaves a long smear.
func step_print(at: Vector3, heading: Vector3, left: bool, drags := false) -> void:
	if level.is_inside(at + Vector3.UP):
		return
	heading.y = 0.0
	if heading.length() < 0.01:
		return
	heading = heading.normalized()
	var side := heading.cross(Vector3.UP)
	var long := 0.95 if drags else 0.27
	var spot := at + side * (-0.09 if left else 0.09)
	spot.y = at.y + 0.007 + 0.004 * randf()
	_put(_prints, 0, Transform3D(Basis(side * (0.07 if drags else 0.1), Vector3.UP, -heading * long), spot))


## A whole walk laid down before you got here.
func trail(points: Array[Vector3], drags := false) -> void:
	var left := false
	for k in points.size() - 1:
		var run := points[k + 1] - points[k]
		var n := int(run.length() / 0.55)
		for s in n:
			left = not left
			step_print(points[k] + run * s / n, run, left, drags and left)


func _physics_process(_dt: float) -> void:
	if Game.player == null:
		return
	var at := Game.player.global_position
	if _walked == Vector3.INF or _walked.distance_to(at) > 3.0:
		_walked = at
	elif _walked.distance_to(at) > 0.62:
		_left = not _left
		step_print(at, at - _walked, _left)
		_walked = at
	for e: Node in get_tree().get_nodes_in_group("enemies"):
		if e is Zombie and not e.is_dead():
			var id := e.get_instance_id()
			if _seen.get(id, e._steps) != e._steps:
				var foot := "Left" if e._steps % 2 else "Right"
				step_print(e.global_position, e.global_basis.z, e._steps % 2 == 1, not e.wounds.leg_works(foot))
			_seen[id] = e._steps
	_draw_marks()


func _draw_marks() -> void:
	var space := get_world_3d().direct_space_state
	for h in Game.player.hands:
		if h.item == null or not (h.item is WLChalk or h.item.get_meta("food_kind", "") == "meat"):
			_last_mark.erase(h.get_instance_id())
			continue
		var chalk := h.item is WLChalk
		var from := h.item.global_position
		var ways: Array[Vector3] = [-h.item.global_basis.z]
		if not chalk:
			ways = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]
		for w in ways:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + w * (0.085 if chalk else 0.16), 1))
			if hit.is_empty():
				continue
			var was: Vector3 = _last_mark.get(h.get_instance_id(), hit.position)
			var run: Vector3 = hit.position - was
			if run.length() > 0.25:
				run = Vector3.ZERO
			if run.length() < 0.008 and _last_mark.has(h.get_instance_id()):
				break
			var n: Vector3 = hit.normal
			var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
			var wide := 0.014 if chalk else 0.05
			for k in mini(10, 1 + int(run.length() / (wide * 0.6))):
				var p: Vector3 = hit.position - run * k * wide * 0.6 / maxf(run.length(), 0.001)
				_put(_marks, 1, Transform3D(Basis(side * wide, n, side.cross(n) * wide), p + n * 0.003),
					Color(0.85, 0.83, 0.75) if chalk else Color(0.2, 0.008, 0.008))
			_last_mark[h.get_instance_id()] = hit.position
			h.buzz(0.08, 0.02)
			break
