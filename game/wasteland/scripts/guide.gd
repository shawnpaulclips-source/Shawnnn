class_name WLGuide
extends Node
## Leads the dead around walls and through doors. They walk straight at what they
## hunt, so when a wall is in the way this points them at the next corner instead.

const CELL := 0.35
const FAT := 0.2

var grid := AStarGrid2D.new()
var doors: Array[WLOpenable] = []
var _next := 0
var _wait := 0.0
var _goals: Dictionary[int, Vector3] = {}
var _given: Dictionary[int, Vector3] = {}
var _bang: Dictionary[int, float] = {}


func setup(area: Rect2, blocked: Array[Rect2]) -> void:
	grid.region = Rect2i(Vector2i((area.position / CELL).floor()), Vector2i((area.size / CELL).ceil()))
	grid.cell_size = Vector2.ONE * CELL
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for r in blocked:
		var fat := r.grow(FAT)
		var from := Vector2i((fat.position / CELL).ceil())
		var to := Vector2i((fat.end / CELL).floor())
		for x in range(from.x, to.x + 1):
			for y in range(from.y, to.y + 1):
				var c := Vector2i(x, y)
				if grid.region.has_point(c):
					grid.set_point_solid(c)


func cell(at: Vector3) -> Vector2i:
	var c := Vector2i(roundi(at.x / CELL), roundi(at.z / CELL))
	c = c.clamp(grid.region.position, grid.region.end - Vector2i.ONE)
	if not grid.is_point_solid(c):
		return c
	for ring in range(1, 5):
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1):
				var n := c + Vector2i(x, y)
				if grid.region.has_point(n) and not grid.is_point_solid(n):
					return n
	return c


func route(from: Vector3, to: Vector3) -> PackedVector2Array:
	return grid.get_point_path(cell(from), cell(to), true)


func _physics_process(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = 0.07
	var all := get_tree().get_nodes_in_group("enemies")
	if all.is_empty():
		return
	_next = (_next + 1) % all.size()
	var z := all[_next] as Zombie
	if z and z.target and z.mode in [Zombie.Mode.HUNTING, Zombie.Mode.CRAWLING]:
		lead(z, 0.07 * all.size())


func lead(z: Zombie, dt: float) -> void:
	var id := z.get_instance_id()
	# A spot we did not choose is a real noise: remember it as the goal.
	if z._heard != Vector3.INF and z._heard != _given.get(id, Vector3.INF):
		_goals[id] = z._heard
	if _goals.has(id) and z.global_position.distance_to(_goals[id]) < 1.5:
		_goals.erase(id)
	var goal: Vector3 = _goals.get(id, z.target.global_position)
	if _clear(z, goal):
		if _given.has(id):
			z._heard = _goals.get(id, Vector3.INF)
			_given.erase(id)
		return
	_batter(z, id, dt)
	var path := route(z.global_position, goal)
	if path.size() < 2:
		return
	# The furthest corner it can walk to in a straight line, but not too close.
	var pick := path[mini(4, path.size() - 1)]
	for k in range(4, mini(path.size(), 26)):
		var p := Vector3(path[k].x, 0, path[k].y)
		if p.distance_to(z.global_position) > 1.6 and not _clear(z, p):
			break
		pick = path[k]
	var way := Vector3(pick.x, 0, pick.y)
	if way.distance_to(z.global_position) < 1.3:
		way = z.global_position + (way - z.global_position).normalized() * 1.35
	_given[id] = way
	z._heard = way


func _clear(z: Zombie, to: Vector3) -> bool:
	var space := z.get_world_3d().direct_space_state
	var a := z.global_position + Vector3(0, 0.5, 0)
	var b := Vector3(to.x, 0.5, to.z)
	var side := (b - a).cross(Vector3.UP).normalized() * 0.18
	for s: float in [-1.0, 1.0]:
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(a + side * s, b + side * s, 1)).is_empty():
			return false
	return true


func _batter(z: Zombie, id: int, dt: float) -> void:
	_bang[id] = _bang.get(id, 0.0) - dt
	if _bang[id] > 0.0:
		return
	for d in doors:
		if is_instance_valid(d) and d.is_shut():
			var mid := d.global_transform * Vector3(d.size.x * 0.5, 0, 0)
			if Vector2(mid.x - z.global_position.x, mid.z - z.global_position.z).length() < 0.85:
				_bang[id] = randf_range(0.9, 1.6)
				d.batter()
				return
