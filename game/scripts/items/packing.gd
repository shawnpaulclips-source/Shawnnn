class_name Packing
## Finds where a box settles inside a bag. Pure arithmetic in bag space: things
## rest on the bottom or on each other, never overlap, and may simply not fit.

const STEP := 0.02
const EPS := 0.0005


## The quarter-turn orientation closest to the one it was let go in.
static func snap(b: Basis) -> Basis:
	var out := Basis.IDENTITY
	var used := -1
	var x := b.x
	var ax := x.abs().max_axis_index()
	out.x = _unit(ax, x[ax])
	used = ax
	var y := b.y
	y[used] = 0.0
	var ay := y.abs().max_axis_index()
	if ay == used:
		ay = (used + 1) % 3
	out.y = _unit(ay, y[ay] if y[ay] != 0.0 else 1.0)
	out.z = out.x.cross(out.y)
	return out


static func _unit(axis: int, direction: float) -> Vector3:
	var v := Vector3.ZERO
	v[axis] = 1.0 if direction >= 0.0 else -1.0
	return v


static func turned(size: Vector3, b: Basis) -> Vector3:
	return (b.x.abs() * size.x + b.y.abs() * size.y + b.z.abs() * size.z)


## Returns the centre where a box of `size` comes to rest, or INF if it can't fit.
static func place(room: Vector3, size: Vector3, near: Vector3, others: Array[AABB]) -> Vector3:
	var free := (room - size) * 0.5
	if free.x < -EPS or free.y < -EPS or free.z < -EPS:
		return Vector3.INF
	free = free.max(Vector3.ZERO)
	var want := near.clamp(-free, free)
	var best := Vector3.INF
	var best_cost := INF
	for x in _stops(want.x, free.x, size.x, others, 0):
		for z in _stops(want.z, free.z, size.z, others, 2):
			# Dropped in from the top, it falls until something holds it up.
			var floor_y := -free.y
			for o in others:
				if absf(x - o.get_center().x) < (size.x + o.size.x) * 0.5 - EPS \
						and absf(z - o.get_center().z) < (size.z + o.size.z) * 0.5 - EPS:
					floor_y = maxf(floor_y, o.end.y + size.y * 0.5)
			if floor_y > free.y + EPS:
				continue
			var cost := Vector2(x - want.x, z - want.z).length() + (floor_y + free.y) * 0.6
			if cost < best_cost:
				best_cost = cost
				best = Vector3(x, floor_y, z)
	return best


## Places worth trying along one axis: where it was let go, against each wall,
## flush against everything already packed, and a coarse grid between.
static func _stops(want: float, free: float, size: float, others: Array[AABB], axis: int) -> Array[float]:
	var out: Array[float] = [want, -free, free]
	for o in others:
		for v: float in [o.end[axis] + size * 0.5, o.position[axis] - size * 0.5]:
			if absf(v) <= free:
				out.append(v)
	var g := -free + STEP
	while g < free:
		out.append(g)
		g += STEP
	return out
