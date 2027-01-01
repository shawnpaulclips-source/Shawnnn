class_name WLFurniture
## Things people left behind, built into the house meshes. Positions are the
## middle of each piece on the floor. Facing is local +Z, turned by yaw.

const WOOD := Color(0.95, 0.82, 0.7, 0.75)
const DARK := Color(0.55, 0.42, 0.34, 0.7)
const WHITE := Color(0.95, 0.95, 0.9, 0.4)


static func _in(b: WLBuild, at: Vector3, yaw: float) -> Transform3D:
	var was := b.xf
	b.xf = was * Transform3D(Basis(Vector3.UP, yaw), at)
	return was


## Runs a builder in the piece's own space, keeping whether it stands indoors.
static func place(b: WLBuild, at: Vector3, yaw: float, draw: Callable) -> void:
	var rooms := b.rooms
	b.rooms = [AABB(Vector3.ONE * -12, Vector3.ONE * 24)] if b.indoors(at + Vector3.UP * 0.4) else ([] as Array[AABB])
	var was := _in(b, at, yaw)
	draw.call()
	b.xf = was
	b.rooms = rooms


static func table(b: WLBuild, at: Vector3, yaw: float, w := 1.5, d := 0.85, h := 0.76, tint := WOOD) -> void:
	place(b, at, yaw, func() -> void:
		b.box(Vector3(0, h - 0.02, 0), Vector3(w, 0.04, d), &"floor", tint)
		b.collide(Vector3(0, h * 0.5, 0), Vector3(w * 0.9, h, d * 0.85))
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				b.box(Vector3(x * (w * 0.5 - 0.06), h * 0.5 - 0.02, z * (d * 0.5 - 0.06)), Vector3(0.055, h - 0.04, 0.055), &"floor", tint, Basis.IDENTITY, false))


static func chair(b: WLBuild, at: Vector3, yaw: float, fallen := false, tint := WOOD) -> void:
	place(b, at, yaw, func() -> void:
		var was := b.xf
		if fallen:
			b.xf = was * Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 0.22, 0))
		b.box(Vector3(0, 0.45, 0), Vector3(0.42, 0.035, 0.42), &"floor", tint, Basis.IDENTITY, false)
		for x: float in [-0.185, 0.185]:
			b.box(Vector3(x, 0.22, 0.185), Vector3(0.036, 0.44, 0.036), &"floor", tint, Basis.IDENTITY, false)
			b.box(Vector3(x, 0.45, -0.185), Vector3(0.036, 0.9, 0.036), &"floor", tint, Basis.IDENTITY, false)
		for y: float in [0.62, 0.74, 0.86]:
			b.box(Vector3(0, y, -0.185), Vector3(0.34, 0.05, 0.016), &"floor", tint, Basis.IDENTITY, false)
		b.xf = was)


static func sofa(b: WLBuild, at: Vector3, yaw: float, tint := Color(0.62, 0.45, 0.38, 0.95)) -> void:
	place(b, at, yaw, func() -> void:
		b.box(Vector3(0, 0.2, 0), Vector3(1.9, 0.3, 0.85), &"cloth", tint)
		for x: float in [-0.42, 0.42]:
			b.box(Vector3(x, 0.42, 0.06), Vector3(0.82, 0.16, 0.7), &"cloth", tint.lightened(0.06), Basis(Vector3.FORWARD, x * 0.05), false)
			b.box(Vector3(x, 0.66, -0.3), Vector3(0.82, 0.45, 0.18), &"cloth", tint, Basis(Vector3.RIGHT, -0.18), false)
		b.box(Vector3(0, 0.5, -0.38), Vector3(1.9, 0.66, 0.1), &"cloth", tint.darkened(0.15))
		for x: float in [-0.95, 0.95]:
			b.box(Vector3(x, 0.34, 0), Vector3(0.18, 0.6, 0.85), &"cloth", tint.darkened(0.1)))


## The mattress is separate when it can be lifted.
static func bed(b: WLBuild, at: Vector3, yaw: float, w := 1.4, mattress := true, tint := Color(0.75, 0.72, 0.66, 0.95)) -> void:
	place(b, at, yaw, func() -> void:
		b.box(Vector3(0, 0.2, 0), Vector3(w, 0.1, 2.0), &"floor", DARK)
		b.collide(Vector3(0, 0.25, 0), Vector3(w, 0.5, 2.0))
		b.box(Vector3(0, 0.5, -1.0), Vector3(w + 0.06, 1.0, 0.06), &"floor", DARK)
		b.box(Vector3(0, 0.28, 1.0), Vector3(w + 0.06, 0.5, 0.05), &"floor", DARK)
		if mattress:
			b.box(Vector3(0, 0.36, 0), Vector3(w - 0.05, 0.22, 1.9), &"cloth", tint, Basis.IDENTITY, false)
			b.box(Vector3(0.03, 0.48, 0.3), Vector3(w + 0.02, 0.05, 1.25), &"cloth", tint.darkened(0.35), Basis(Vector3.UP, 0.05), false)
			for x: float in ([-0.33, 0.33] if w > 1.2 else [0.0]):
				b.box(Vector3(x, 0.52, -0.72), Vector3(0.55, 0.12, 0.34), &"cloth", tint.lightened(0.1), Basis(Vector3.UP, x * 0.2), false))


static func counter(b: WLBuild, at: Vector3, yaw: float, w: float, sink := false) -> void:
	place(b, at, yaw, func() -> void:
		b.box(Vector3(0, 0.89, 0.01), Vector3(w, 0.04, 0.62), &"tile", Color(0.55, 0.5, 0.45, 0.4))
		b.box(Vector3(0, 0.44, -0.28), Vector3(w, 0.86, 0.02), &"floor", DARK, Basis.IDENTITY, false)
		b.collide(Vector3(0, 0.45, -0.05), Vector3(w, 0.9, 0.5))
		for x: float in [-1.0, 1.0]:
			b.box(Vector3(x * (w * 0.5 - 0.01), 0.44, 0), Vector3(0.02, 0.86, 0.58), &"siding", WOOD, Basis.IDENTITY, false)
		b.box(Vector3(0, 0.05, 0.22), Vector3(w, 0.1, 0.02), &"floor", DARK, Basis.IDENTITY, false)
		b.box(Vector3(0, 0.08, 0), Vector3(w - 0.03, 0.02, 0.56), &"floor", DARK, Basis.IDENTITY, false)
		if sink:
			b.box(Vector3(0, 0.915, 0.02), Vector3(0.56, 0.012, 0.42), &"metal", Color(1.2, 1.2, 1.15, 0.25), Basis.IDENTITY, false)
			b.box(Vector3(0, 0.922, 0.02), Vector3(0.46, 0.006, 0.32), &"rust", Color(0.3, 0.28, 0.25, 0.2), Basis.IDENTITY, false))


static func shelf(b: WLBuild, at: Vector3, yaw: float, w := 1.0, h := 1.9, levels := 5, tex: StringName = &"floor", tint := DARK, books := true) -> void:
	place(b, at, yaw, func() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(at)
		b.collide(Vector3(0, h * 0.5, 0), Vector3(w, h, 0.3))
		for x: float in [-1.0, 1.0]:
			b.box(Vector3(x * w * 0.5, h * 0.5, 0), Vector3(0.03, h, 0.3), tex, tint, Basis.IDENTITY, false)
		b.box(Vector3(0, h * 0.5, -0.145), Vector3(w, h, 0.01), tex, tint.darkened(0.3), Basis.IDENTITY, false)
		for k in levels:
			var y := 0.08 + (h - 0.1) * k / (levels - 1)
			b.box(Vector3(0, y, 0), Vector3(w, 0.025, 0.28), tex, tint, Basis.IDENTITY, false)
			if books and k < levels - 1:
				var x := -w * 0.5 + 0.05
				while x < w * 0.5 - 0.1:
					var t := rng.randf_range(0.02, 0.05)
					var tall := rng.randf_range(0.18, 0.27)
					if rng.randf() < 0.72:
						b.box(Vector3(x, y + 0.013 + tall * 0.5, -0.03), Vector3(t, tall, 0.17), &"cloth",
							Color(rng.randf_range(.25, .7), rng.randf_range(.2, .5), rng.randf_range(.18, .45), .9),
							Basis(Vector3.FORWARD, rng.randf_range(-0.05, 0.14)), false)
					x += t + 0.008)


static func toilet(b: WLBuild, at: Vector3, yaw: float) -> void:
	place(b, at, yaw, func() -> void:
		b.tube([Vector3(0, 0, 0), Vector3(0, 0.2, 0), Vector3(0, 0.38, 0.06)], [0.12, 0.11, 0.2], &"tile", WHITE, 12)
		b.collide(Vector3(0, 0.3, 0), Vector3(0.38, 0.6, 0.55))
		b.ball(Vector3(0, 0.385, 0.06), Vector3(0.15, 0.01, 0.17), &"gore", Color(0.3, 0.25, 0.2, 0.1))
		b.box(Vector3(0, 0.56, -0.22), Vector3(0.4, 0.36, 0.18), &"tile", WHITE, Basis.IDENTITY, false))


static func tub(b: WLBuild, at: Vector3, yaw: float, fill: StringName = &"gore") -> void:
	place(b, at, yaw, func() -> void:
		for s: float in [-1.0, 1.0]:
			b.box(Vector3(s * 0.34, 0.29, 0), Vector3(0.07, 0.58, 1.6), &"tile", WHITE)
			b.box(Vector3(0, 0.29, s * 0.77), Vector3(0.7, 0.58, 0.07), &"tile", WHITE)
		b.box(Vector3(0, 0.36, 0), Vector3(0.62, 0.02, 1.5), fill, Color(0.5, 0.4, 0.35, 0.08), Basis.IDENTITY, false))


static func stove(b: WLBuild, at: Vector3, yaw: float) -> void:
	place(b, at, yaw, func() -> void:
		b.box(Vector3(0, 0.45, 0), Vector3(0.62, 0.9, 0.6), &"metal", Color(0.9, 0.9, 0.85, 0.35))
		b.box(Vector3(0, 0.5, 0.305), Vector3(0.5, 0.42, 0.01), &"char", Color(0.7, 0.7, 0.75, 0.1), Basis.IDENTITY, false)
		b.box(Vector3(0, 1.0, -0.28), Vector3(0.62, 0.18, 0.05), &"metal", Color(0.8, 0.8, 0.75, 0.35), Basis.IDENTITY, false)
		for x: float in [-0.15, 0.15]:
			for z: float in [-0.13, 0.14]:
				b.can(Vector3(x, 0.9, z), 0.085, 0.015, &"char", Color(1.4, 1.3, 1.3, 0.6), false))


static func lamp(b: WLBuild, at: Vector3, tall := 1.5) -> void:
	place(b, at, 0.0, func() -> void:
		b.can(Vector3.ZERO, 0.13, 0.03, &"metal", DARK, false)
		b.can(Vector3.ZERO, 0.012, tall, &"metal", DARK, false, -1.0, 6)
		b.can(Vector3(0, tall - 0.05, 0), 0.18, 0.24, &"cloth", Color(0.9, 0.8, 0.6, 0.95), false, 0.11))


static func tv(b: WLBuild, at: Vector3, yaw: float) -> void:
	place(b, at, yaw, func() -> void:
		b.box(Vector3(0, 0.25, 0), Vector3(1.1, 0.5, 0.42), &"floor", DARK)
		b.box(Vector3(0, 0.78, -0.02), Vector3(0.66, 0.52, 0.44), &"plain", Color(0.12, 0.11, 0.1, 0.5), Basis.IDENTITY, false)
		b.ball(Vector3(-0.05, 0.79, 0.19), Vector3(0.23, 0.19, 0.03), &"plain", Color(0.07, 0.09, 0.08, 0.05), Basis.IDENTITY, 6, 14))


static func locker(b: WLBuild, at: Vector3, yaw: float, n := 3, tint := Color(0.9, 1.0, 0.9, 0.5)) -> void:
	place(b, at, yaw, func() -> void:
		b.collide(Vector3(0, 0.95, 0), Vector3(0.42 * n, 1.9, 0.48))
		for k in n:
			var x := (k - (n - 1) * 0.5) * 0.42
			b.box(Vector3(x, 0.95, -0.01), Vector3(0.415, 1.9, 0.46), &"paint", tint, Basis.IDENTITY, false)
			b.box(Vector3(x, 0.95, 0.225), Vector3(0.38, 1.82, 0.015), &"paint", tint.lightened(0.1), Basis.IDENTITY, false)
			for s in 4:
				b.box(Vector3(x, 1.55 + s * 0.05, 0.235), Vector3(0.22, 0.012, 0.01), &"char", Color(0.5, 0.5, 0.5), Basis.IDENTITY, false))


static func hospital_bed(b: WLBuild, at: Vector3, yaw: float) -> void:
	place(b, at, yaw, func() -> void:
		b.collide(Vector3(0, 0.35, 0), Vector3(0.85, 0.7, 2.0))
		b.box(Vector3(0, 0.58, 0.1), Vector3(0.85, 0.13, 1.9), &"cloth", Color(1.1, 1.15, 1.05, 0.9), Basis.IDENTITY, false)
		b.box(Vector3(0, 0.5, 0), Vector3(0.88, 0.04, 2.0), &"metal", Color(1, 1, 1, 0.3), Basis.IDENTITY, false)
		b.stain(Vector3(0.05, 0.645, 0.1), Vector3.UP, 0.32, &"gore")
		for x: float in [-0.42, 0.42]:
			b.tube([Vector3(x, 0.62, -0.5), Vector3(x, 0.88, -0.5), Vector3(x, 0.88, 0.4), Vector3(x, 0.62, 0.4)], [0.014, 0.014, 0.014, 0.014], &"metal", Color(1.2, 1.2, 1.2, 0.25), 6)
			for z: float in [-0.9, 0.9]:
				b.can(Vector3(x, 0, z), 0.02, 0.5, &"metal", Color(1, 1, 1, 0.3), false, -1.0, 6))


static func car(b: WLBuild, at: Vector3, yaw: float, tint := Color(0.9, 0.5, 0.4, 0.5), burnt := false) -> void:
	place(b, at, yaw, func() -> void:
		var body: StringName = &"rust" if burnt else &"paint"
		b.collide(Vector3(0, 0.55, 0), Vector3(1.75, 1.1, 4.3))
		b.box(Vector3(0, 0.55, 0), Vector3(1.75, 0.5, 4.3), body, tint, Basis.IDENTITY, false)
		b.box(Vector3(0, 0.83, 1.45), Vector3(1.6, 0.1, 1.2), body, tint, Basis(Vector3.RIGHT, 0.05), false)
		b.box(Vector3(0, 0.84, -1.75), Vector3(1.6, 0.1, 0.7), body, tint, Basis.IDENTITY, false)
		b.box(Vector3(0, 1.42, -0.35), Vector3(1.38, 0.05, 1.6), body, tint, Basis.IDENTITY, false)
		for x: float in [-1.0, 1.0]:
			for p: Array in [[Vector3(.78, .82, .98), Vector3(.66, 1.42, .42)], [Vector3(.8, .8, -.35), Vector3(.68, 1.42, -.35)], [Vector3(.78, .82, -1.5), Vector3(.66, 1.42, -1.12)]]:
				b.tube([p[0] * Vector3(x, 1, 1), p[1] * Vector3(x, 1, 1)], [0.04, 0.035], body, tint, 5)
			for z: float in [-1.35, 1.35]:
				b.tube([Vector3(x * 0.68, 0.3, z), Vector3(x * 0.9, 0.3, z)], [0.31, 0.31], &"char", Color(0.9, 0.9, 0.9, 0.9), 12)
				b.tube([Vector3(x * 0.88, 0.3, z), Vector3(x * 0.915, 0.3, z)], [0.17, 0.17], &"rust", Color(1, 1, 1, 0.5), 10)
			b.ball(Vector3(x * 0.62, 0.62, 2.15), Vector3(0.13, 0.1, 0.04), &"plain", Color(0.35, 0.35, 0.3, 0.05))
			b.box(Vector3(x * 0.38, 0.72, -0.5), Vector3(0.6, 0.14, 0.55), &"cloth", DARK, Basis.IDENTITY, false)
			b.box(Vector3(x * 0.38, 1.02, -0.78), Vector3(0.55, 0.6, 0.12), &"cloth", DARK, Basis(Vector3.RIGHT, -0.15), false)
		b.box(Vector3(0, 0.42, 2.16), Vector3(1.7, 0.16, 0.1), &"metal", Color(1, 1, 1, 0.3), Basis.IDENTITY, false)
		b.box(Vector3(0, 0.42, -2.16), Vector3(1.7, 0.16, 0.1), &"metal", Color(1, 1, 1, 0.3), Basis.IDENTITY, false)
		b.stain(Vector3(0.3, 0.0, 1.7), Vector3.UP, 0.9, &"char", Color(0.8, 0.8, 0.8, 0.3)))


static func truck(b: WLBuild, at: Vector3, yaw: float, tint := Color(0.9, 1.0, 0.8, 0.7)) -> void:
	place(b, at, yaw, func() -> void:
		b.collide(Vector3(0, 1.3, 0), Vector3(2.4, 2.6, 6.4))
		b.box(Vector3(0, 0.85, 0), Vector3(1.0, 0.25, 6.2), &"rust", Color(0.7, 0.7, 0.7, 0.8), Basis.IDENTITY, false)
		b.box(Vector3(0, 1.3, 2.6), Vector3(2.1, 0.9, 1.1), &"paint", tint, Basis.IDENTITY, false)
		b.box(Vector3(0, 1.15, 1.35), Vector3(2.3, 1.0, 1.5), &"paint", tint, Basis.IDENTITY, false)
		b.box(Vector3(0, 2.42, 1.35), Vector3(2.2, 0.06, 1.5), &"paint", tint, Basis.IDENTITY, false)
		b.box(Vector3(0, 1.3, -1.3), Vector3(2.4, 0.7, 3.7), &"paint", tint, Basis.IDENTITY, false)
		# Canvas roof on hoops.
		var hoop: Array[Vector3] = []
		for k in 7:
			hoop.append(Vector3(cos(PI * k / 6.0) * 1.18, 1.62 + sin(PI * k / 6.0) * 1.05, 0))
		for k in 6:
			b.face(hoop[k] + Vector3(0, 0, -3.1), hoop[k] + Vector3(0, 0, 0.5), hoop[k + 1] + Vector3(0, 0, 0.5), hoop[k + 1] + Vector3(0, 0, -3.1), &"cloth", Color(0.5, 0.56, 0.38, 0.95))
			b.face(hoop[k + 1] + Vector3(0, 0, 0.5), hoop[k] + Vector3(0, 0, 0.5), Vector3(0, 1.62, 0.5), Vector3(0, 1.62, 0.5), &"cloth", Color(0.4, 0.45, 0.3, 0.95))
		for x: float in [-1.05, 1.05]:
			for z: float in [-2.4, -1.2, 2.3]:
				b.tube([Vector3(x - 0.15, 0.5, z), Vector3(x + 0.15, 0.5, z)], [0.5, 0.5], &"char", Color(0.9, 0.9, 0.9, 0.95), 14)
				b.tube([Vector3(x - 0.17, 0.5, z), Vector3(x + 0.17, 0.5, z)], [0.22, 0.22], &"paint", tint, 10)
			b.tube([Vector3(x * 0.98, 1.6, 2.05), Vector3(x * 0.98, 2.4, 1.95)], [0.045, 0.045], &"paint", tint, 5)
			b.tube([Vector3(x * 0.98, 1.6, 0.65), Vector3(x * 0.98, 2.4, 0.65)], [0.05, 0.05], &"paint", tint, 5)
			b.ball(Vector3(x * 0.78, 1.3, 3.15), Vector3(0.14, 0.14, 0.05), &"plain", Color(0.35, 0.35, 0.3, 0.05))
		b.box(Vector3(0, 0.7, 3.2), Vector3(2.3, 0.25, 0.14), &"rust", Color(0.8, 0.9, 0.7, 0.6), Basis.IDENTITY, false))


static func barrel(b: WLBuild, at: Vector3, tint := Color(0.9, 0.75, 0.25, 0.5), toxic := false) -> void:
	place(b, at, at.x, func() -> void:
		b.can(Vector3.ZERO, 0.29, 0.88, &"paint", tint, true)
		for y: float in [0.02, 0.3, 0.58, 0.85]:
			b.can(Vector3(0, y, 0), 0.302, 0.025, &"rust", Color(0.9, 0.9, 0.9, 0.5), false)
		if toxic:
			b.stain(Vector3(0.3, 0, 0.3), Vector3.UP, 0.7, &"plain", Color(0.35, 0.5, 0.06, 0.05)))


static func crate(b: WLBuild, at: Vector3, yaw: float, size := 0.8, tint := Color(0.75, 0.8, 0.55, 0.8)) -> void:
	place(b, at, yaw, func() -> void:
		b.box(Vector3(0, size * 0.5, 0), Vector3.ONE * size * 0.96, &"siding", tint, Basis.IDENTITY, true, 0.9)
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				b.box(Vector3(x, 0, z) * (size * 0.5 - 0.035) + Vector3(0, size * 0.5, 0), Vector3(0.08, size, 0.08), &"floor", tint, Basis.IDENTITY, false))


static func sandbags(b: WLBuild, at: Vector3, yaw: float, w := 3.0, rows := 4) -> void:
	place(b, at, yaw, func() -> void:
		b.collide(Vector3(0, rows * 0.085, 0), Vector3(w, rows * 0.17, 0.5))
		for r in rows:
			var n := int(w / 0.5)
			for k in n - (r % 2):
				b.ball(Vector3((k - (n - 1 - r % 2) * 0.5) * 0.5, 0.09 + r * 0.155, sin(k * 3.1 + r) * 0.03), Vector3(0.27, 0.1, 0.2),
					&"cloth", Color(0.85, 0.74, 0.52, 1.0).darkened(fmod(k * 0.37 + r * 0.21, 0.25)), Basis.IDENTITY, 4, 8))


static func dead_tree(b: WLBuild, at: Vector3, tall: float, seed_by: int, fallen := false) -> void:
	place(b, at, seed_by, func() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_by
		var was := b.xf
		if fallen:
			b.xf = was * Transform3D(Basis(Vector3.RIGHT, PI / 2 - 0.06), Vector3(0, 0.15, 0))
		else:
			b.collide(Vector3(0, 1, 0), Vector3(0.3, 2, 0.3))
		var trunk: Array[Vector3] = [Vector3.ZERO]
		for k in range(1, 5):
			trunk.append(Vector3(rng.randf_range(-.12, .12) * k, tall * k / 4.0, rng.randf_range(-.12, .12) * k))
		b.tube(trunk, [0.19, 0.14, 0.11, 0.07, 0.02], &"char", Color(1.3, 1.2, 1.1, 0.95), 6, 0.1)
		for k in 7:
			var t := rng.randf_range(0.35, 0.95)
			var from := trunk[int(t * 4.0)].lerp(trunk[mini(4, int(t * 4.0) + 1)], fmod(t * 4.0, 1.0))
			var out := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.1, 0.8), rng.randf_range(-1, 1)).normalized()
			var long := rng.randf_range(0.5, 1.5) * (1.3 - t)
			b.tube([from, from + out * long * 0.5, from + (out + Vector3(0, 0.25, 0)) * long], [0.045, 0.03, 0.008], &"char", Color(1.3, 1.2, 1.1, 0.95), 4, 0.0, false)
		b.xf = was)


static func pole(b: WLBuild, at: Vector3, yaw: float, tilt := 0.0) -> void:
	place(b, at, yaw, func() -> void:
		var t := Basis(Vector3.FORWARD, tilt)
		b.tube([Vector3.ZERO, t * Vector3(0, 7, 0)], [0.13, 0.09], &"floor", Color(0.7, 0.6, 0.5, 0.95), 7)
		b.collide(Vector3(0, 1, 0), Vector3(0.28, 2, 0.28))
		b.box(t * Vector3(0, 6.5, 0), Vector3(1.9, 0.1, 0.1), &"floor", Color(0.7, 0.6, 0.5, 0.95), t, false)
		for x: float in [-0.8, 0.8]:
			b.tube([t * Vector3(x, 6.55, 0), t * Vector3(x * 1.02, 4.6, 0.1), t * Vector3(x * 1.3, 2.2, 0.3)], [0.01, 0.01, 0.01], &"char", Color(0.5, 0.5, 0.5), 4, 0.0, false))


static func fence(b: WLBuild, a: Vector3, c: Vector3, h := 1.1, broken := 0.15, tint := Color(0.9, 0.85, 0.78, 0.95)) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(a)
	var run := a.distance_to(c)
	var along := (c - a) / run
	var turn := Basis(along, Vector3.UP, along.cross(Vector3.UP))
	b.collide((a + c) * 0.5 + Vector3(0, h * 0.5, 0), Vector3(run, h, 0.08), turn)
	for y: float in [0.3, h - 0.25]:
		b.box((a + c) * 0.5 + Vector3(0, y, 0), Vector3(run, 0.07, 0.03), &"siding", tint, turn, false)
	for k in int(run / 0.17):
		if rng.randf() > broken:
			b.box(a + along * (k * 0.17 + 0.08) + Vector3(0, h * 0.5 - rng.randf() * 0.04, 0) + turn.z * 0.03, Vector3(0.11, h, 0.018),
				&"siding", tint.darkened(rng.randf() * 0.3), turn * Basis(Vector3.BACK, rng.randf_range(-0.04, 0.04)), false)


static func rubble(b: WLBuild, at: Vector3, radius: float, n: int, tex: StringName = &"brick", seed_by := 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_by
	for k in n:
		var r := sqrt(rng.randf()) * radius
		var a := rng.randf() * TAU
		var s := Vector3(rng.randf_range(.1, .4), rng.randf_range(.06, .22), rng.randf_range(.1, .35)) * lerpf(1.3, 0.6, r / radius)
		b.box(at + Vector3(cos(a) * r, s.y * 0.35 + (radius - r) * 0.16 * rng.randf(), sin(a) * r), s, tex, Color.WHITE.darkened(rng.randf() * 0.4),
			Basis.from_euler(Vector3(rng.randf_range(-.5, .5), rng.randf() * TAU, rng.randf_range(-.5, .5))), false)
