class_name WLBodies
## The people who did not get up. Built into the house meshes, so a room full of
## them costs nothing extra to draw.

## Each pose: hips, chest, neck, head, then elbow, hand, knee, foot, left then right.
const POSES: Dictionary[StringName, Array] = {
	&"chair": [Vector3(0, .55, 0), Vector3(0, .88, .02), Vector3(0, 1.1, .05), Vector3(.05, 1.22, .13),
		Vector3(.27, .8, .08), Vector3(.17, .64, .36), Vector3(-.27, .8, .08), Vector3(-.17, .64, .36),
		Vector3(.13, .54, .45), Vector3(.13, .07, .45), Vector3(-.13, .54, .45), Vector3(-.13, .07, .47)],
	&"wall": [Vector3(0, .13, 0), Vector3(0, .5, -.1), Vector3(0, .71, -.1), Vector3(.08, .84, .0),
		Vector3(.29, .34, .04), Vector3(.33, .07, .24), Vector3(-.29, .34, .04), Vector3(-.12, .2, .24),
		Vector3(.17, .4, .4), Vector3(.2, .07, .68), Vector3(-.19, .1, .46), Vector3(-.26, .07, .9)],
	&"curled": [Vector3(0, .15, 0), Vector3(0, .2, -.38), Vector3(0, .25, -.58), Vector3(.02, .33, -.73),
		Vector3(.31, .32, -.33), Vector3(.17, .6, -.4), Vector3(-.31, .34, -.3), Vector3(-.13, .56, -.28),
		Vector3(.19, .52, .26), Vector3(.17, .2, .55), Vector3(-.2, .46, .3), Vector3(-.22, .14, .62)],
	&"down": [Vector3(0, .13, 0), Vector3(0, .14, -.4), Vector3(0, .15, -.6), Vector3(.05, .13, -.77),
		Vector3(-.34, .06, -.62), Vector3(-.28, .04, -.95), Vector3(.33, .06, -.3), Vector3(.47, .04, -.02),
		Vector3(.17, .08, .42), Vector3(.28, .06, .84), Vector3(-.12, .08, .43), Vector3(-.16, .06, .87)],
	&"table": [Vector3(0, .55, 0), Vector3(0, .84, .2), Vector3(0, .93, .38), Vector3(.05, .9, .54),
		Vector3(.34, .82, .28), Vector3(.22, .82, .6), Vector3(-.34, .8, .3), Vector3(-.3, .82, .62),
		Vector3(.13, .54, .45), Vector3(.13, .07, .4), Vector3(-.13, .54, .45), Vector3(-.13, .07, .42)],
	&"kneel": [Vector3(0, .36, 0), Vector3(0, .72, .1), Vector3(0, .92, .2), Vector3(0, .98, .34),
		Vector3(.25, .56, .26), Vector3(.05, .86, .45), Vector3(-.25, .56, .26), Vector3(-.05, .86, .45),
		Vector3(.13, .09, .3), Vector3(.13, .08, -.18), Vector3(-.13, .09, .3), Vector3(-.13, .08, -.2)],
	&"stand": [Vector3(0, .93, 0), Vector3(0, 1.28, .04), Vector3(0, 1.5, .08), Vector3(.03, 1.61, .14),
		Vector3(.27, 1.15, .02), Vector3(.25, .86, .1), Vector3(-.27, 1.15, .02), Vector3(-.25, .86, .1),
		Vector3(.11, .5, .03), Vector3(.13, .07, -.02), Vector3(-.11, .5, .04), Vector3(-.14, .07, .05)],
	&"bed": [Vector3(0, .1, 0), Vector3(0, .12, -.42), Vector3(0, .13, -.63), Vector3(.03, .18, -.8),
		Vector3(.27, .1, -.28), Vector3(.1, .24, -.1), Vector3(-.27, .1, -.28), Vector3(-.1, .24, -.1),
		Vector3(.11, .1, .44), Vector3(.12, .08, .88), Vector3(-.11, .1, .44), Vector3(-.14, .08, .88)],
}


## kind: &"burnt", &"rotten" or &"bones". Facing local +Z.
static func add(b: WLBuild, at: Vector3, yaw: float, pose: StringName, kind: StringName = &"burnt", seed_by := 0) -> void:
	var was := b.xf
	var local := Transform3D(Basis(Vector3.UP, yaw), at)
	var rooms := b.rooms
	# Rooms are described in the house's space, so carry the answer over.
	b.rooms = [AABB(Vector3.ONE * -9, Vector3.ONE * 18)] if b.indoors(at + Vector3.UP * 0.5) else ([] as Array[AABB])
	b.xf = was * local
	_body(b, POSES[pose], kind, seed_by)
	b.xf = was
	b.rooms = rooms


static func _body(b: WLBuild, j: Array, kind: StringName, seed_by: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_by * 77 + 5
	var burnt := kind == &"burnt"
	var skin: StringName = &"char" if burnt else &"gore"
	var skin_tint := Color(1.1, 1.0, 1.0, 0.7) if burnt else Color(0.85, 1.25, 0.95, 0.35)
	var cloth: StringName = &"char" if burnt else &"cloth"
	var cloth_tint := Color(0.85, 0.8, 0.8, 0.95) if burnt else Color(rng.randf_range(.35, .8), rng.randf_range(.4, .7), rng.randf_range(.35, .7), 0.95)
	var bone := Color(0.72, 0.64, 0.5, 0.7)
	var lump := 0.16 if burnt else 0.06
	var thin := 0.82 if burnt else 1.0
	var hips: Vector3 = j[0]
	var chest: Vector3 = j[1]
	var neck: Vector3 = j[2]
	var head: Vector3 = j[3]
	var side := ((j[8] as Vector3) - (j[10] as Vector3)).normalized()
	side = (side - (neck - hips).normalized() * side.dot((neck - hips).normalized())).normalized()
	var front := side.cross((neck - hips).normalized()).normalized()

	# Two overlapping tubes side by side give the trunk a flat, human width.
	for s: float in [-1.0, 1.0]:
		var o := side * 0.055 * s
		b.tube([hips + o * 1.1, hips.lerp(chest, 0.45) + o * 0.8, chest + o * 1.3, chest.lerp(neck, 0.7) + o * 1.5, neck + o * 0.5],
			[0.115 * thin, 0.098 * thin, 0.118 * thin, 0.088 * thin, 0.05], cloth, cloth_tint, 9, lump)
	b.tube([neck - (head - neck) * 0.3, neck.lerp(head, 0.7)], [0.052, 0.047], skin, skin_tint, 7, lump, false)
	if burnt or kind == &"bones":
		# Ribs show where the front burned away.
		for k in 5:
			var mid := hips.lerp(chest, 0.62 + k * 0.13)
			var arc: Array[Vector3] = []
			for a in 6:
				var th := lerpf(-1.25, 1.25, a / 5.0)
				arc.append(mid + side * sin(th) * 0.158 * thin + front * cos(th) * 0.125 * thin + (neck - hips).normalized() * absf(th) * 0.03)
			b.tube(arc, [0.006, 0.0085, 0.009, 0.009, 0.0085, 0.006], &"cloth", bone, 5, 0.0, false)
	else:
		b.stain(chest + front * 0.118, front, rng.randf_range(0.06, 0.11), &"gore", Color(1, 0.8, 0.8, 0.15))

	_head(b, head, (head - neck).normalized(), front, skin, skin_tint, bone, burnt, rng)

	for s in 2:
		var sign := 1.0 if s == 0 else -1.0
		var elbow: Vector3 = j[4 + s * 2]
		var hand: Vector3 = j[5 + s * 2]
		var knee: Vector3 = j[8 + s * 2]
		var foot: Vector3 = j[9 + s * 2]
		var shoulder := chest.lerp(neck, 0.62) + side * 0.16 * sign
		var hip := hips + side * 0.09 * sign
		b.tube([shoulder - side * 0.03 * sign, shoulder, shoulder.lerp(elbow, 0.5), elbow], [0.05, 0.058 * thin, 0.05 * thin, 0.041 * thin], cloth, cloth_tint, 7, lump)
		b.tube([elbow, elbow.lerp(hand, 0.35), hand], [0.042 * thin, 0.042 * thin, 0.027], skin, skin_tint, 7, lump)
		_hand(b, hand, (hand - elbow).normalized(), front, skin, skin_tint, rng)
		b.tube([hip, hip.lerp(knee, 0.5), knee], [0.083 * thin, 0.074 * thin, 0.055 * thin], cloth, cloth_tint, 8, lump)
		b.tube([knee, knee.lerp(foot, 0.35), foot], [0.056 * thin, 0.054 * thin, 0.036], cloth, cloth_tint, 7, lump)
		if burnt and rng.randf() < 0.5:
			b.tube([knee.lerp(foot, 0.3) + front * 0.03, knee.lerp(foot, 0.75) + front * 0.026], [0.016, 0.014], &"cloth", bone, 6)
		var toe := front if absf((foot - knee).normalized().dot(front)) < 0.8 else (neck - hips).normalized() * -0.4 + front
		b.tube([foot - toe * 0.05, foot + toe * 0.05, foot + toe * 0.16], [0.044, 0.046, 0.03], &"char", Color(0.9, 0.8, 0.7, 0.6), 7)


static func _head(b: WLBuild, at: Vector3, up: Vector3, front: Vector3, tex: StringName, tint: Color, bone: Color, burnt: bool, rng: RandomNumberGenerator) -> void:
	var z := (front - up * front.dot(up)).normalized()
	var t := Basis(up.cross(z), up, z)
	b.ball(at + t * Vector3(0, 0.035, -0.012), Vector3(0.076, 0.093, 0.094), tex, tint, t, 8, 11, 0.02)
	b.ball(at + t * Vector3(0, -0.055, 0.032), Vector3(0.05, 0.045, 0.058), tex, tint, t, 5, 9)
	# Sockets, nose hole and a mouth stretched open.
	var hole := Color(0.1, 0.05, 0.05, 0.4)
	for s: float in [-1.0, 1.0]:
		b.ball(at + t * Vector3(0.03 * s, 0.022, 0.068), Vector3(0.018, 0.016, 0.014), &"gore", hole, t, 4, 7)
		if not burnt:
			b.ball(at + t * Vector3(0.03 * s, 0.021, 0.074), Vector3.ONE * 0.011, &"plain", Color(0.85, 0.8, 0.62, 0.1), t, 4, 6)
	b.ball(at + t * Vector3(0, -0.01, 0.083), Vector3(0.009, 0.014, 0.008), &"gore", hole, t, 3, 6)
	b.ball(at + t * Vector3(0, -0.052, 0.074), Vector3(0.027, 0.024, 0.02), &"gore", hole, t, 4, 8)
	for row: float in [-1.0, 1.0]:
		for k in 6:
			if rng.randf() < 0.14:
				continue
			var a := (k - 2.5) * 0.3
			b.box(at + t * Vector3(sin(a) * 0.028, -0.052 - row * 0.0185, 0.064 + cos(a) * 0.027), Vector3(0.0068, 0.0105, 0.005),
				&"plain", bone, t * Basis(Vector3.UP, a), false)


static func _hand(b: WLBuild, at: Vector3, along: Vector3, front: Vector3, tex: StringName, tint: Color, rng: RandomNumberGenerator) -> void:
	var side := along.cross(front).normalized()
	if side.length() < 0.5:
		side = along.cross(Vector3.UP).normalized()
	var palm := side.cross(along)
	b.tube([at, at + along * 0.075], [0.03, 0.033], tex, tint, 6)
	for k in 4:
		var root := at + along * 0.07 + side * (k - 1.5) * 0.019
		var curl := rng.randf_range(0.25, 1.0)
		var mid := root + (along + palm * curl * 0.5).normalized() * 0.042
		b.tube([root, mid, mid + (along * (1.0 - curl * 0.5) + palm * curl).normalized() * 0.036], [0.0095, 0.0085, 0.005], tex, tint, 5, 0.0, false)
	var thumb := at + along * 0.03 + side * 0.03
	b.tube([thumb, thumb + (side + along).normalized() * 0.04, thumb + (side * 0.5 + along).normalized() * 0.065], [0.011, 0.01, 0.006], tex, tint, 5, 0.0, false)


## The flash printed people onto walls. A darker, flat figure against a surface.
static func shadow(b: WLBuild, at: Vector3, normal: Vector3, reach_up := false) -> void:
	var side := Vector3.UP.cross(normal).normalized()
	var tint := Color(0.16, 0.14, 0.13, 1.0)
	var flat := func(points: Array[Vector2], radii: Array[float]) -> void:
		for k in points.size() - 1:
			var p := at + side * points[k].x + Vector3.UP * points[k].y + normal * 0.008
			var q := at + side * points[k + 1].x + Vector3.UP * points[k + 1].y + normal * 0.008
			var w := normal.cross(q - p).normalized()
			b.face(p - w * radii[k], q - w * radii[k + 1], q + w * radii[k + 1], p + w * radii[k], &"char", tint)
	flat.call([Vector2(0, .8), Vector2(0, 1.1), Vector2(0, 1.4), Vector2(0, 1.5)] as Array[Vector2], [.15, .14, .19, .06] as Array[float])
	flat.call([Vector2(0, 1.5), Vector2(0, 1.58), Vector2(0, 1.7), Vector2(0, 1.78)] as Array[Vector2], [.05, .09, .1, .03] as Array[float])
	flat.call([Vector2(.09, .85), Vector2(.13, .45), Vector2(.16, 0)] as Array[Vector2], [.08, .065, .06] as Array[float])
	flat.call([Vector2(-.09, .85), Vector2(-.15, .45), Vector2(-.22, 0)] as Array[Vector2], [.08, .065, .06] as Array[float])
	if reach_up:
		flat.call([Vector2(.17, 1.4), Vector2(.36, 1.6), Vector2(.3, 1.9)] as Array[Vector2], [.05, .045, .04] as Array[float])
		flat.call([Vector2(-.17, 1.4), Vector2(-.38, 1.55), Vector2(-.34, 1.85)] as Array[Vector2], [.05, .045, .04] as Array[float])
	else:
		flat.call([Vector2(.17, 1.4), Vector2(.25, 1.1), Vector2(.22, .8)] as Array[Vector2], [.05, .045, .04] as Array[float])
		flat.call([Vector2(-.17, 1.4), Vector2(-.27, 1.1), Vector2(-.18, .85)] as Array[Vector2], [.05, .045, .04] as Array[float])
