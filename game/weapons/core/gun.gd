class_name Gun
extends Weapon
## Every firearm. You work it by hand: push a magazine or rounds in, pull the
## slide, bolt or pump, fire, and clear jams by racking it again.
##
## A or X drops the magazine, or lets a locked slide go forward. On a revolver or
## flare gun it swings the chamber open and shut.

enum Action { AUTO, PUMP, BOLT, REVOLVER, BREAK, TOOL }
enum { EMPTY, LIVE, SPENT }

var action := Action.AUTO
var caliber: StringName
## Magazine kind it takes, or &"" when rounds go straight in.
var magazine_kind: StringName = &""
var magazine: Magazine
## Rounds inside, for guns without a magazine.
var inside := 0
var inside_max := 0
var chamber := EMPTY
## Revolver chambers, and the one under the hammer.
var wheel: Array[int] = []
var wheel_at := 0
var open := false
var locked_back := false
var jammed := false

var power := 0.5
var pellets := 1
## Radians. Long guns held in one hand spray much wider.
var spread := 0.004
## Enemies one bullet can go through.
var pierce := 1
var reach := 60.0
var report := 80.0
var sound: StringName = &"gunshot_pistol"
## Seconds between shots while the trigger is held. 0 fires once per pull.
var automatic := 0.0
var kick := 0.10
## Share of jams when new. It grows as the gun wears.
var jam_chance := 0.004
## Parts that move when you rack it, and how far back they go.
var rack_part: StringName = &"Slide"
var rack_travel := 0.045
var rack_sound: StringName = &"gun_reload"

## The barrel tip and the way bullets leave it, in item space.
var muzzle := Vector3.ZERO
var muzzle_dir := Vector3.FORWARD

var _since := 10.0
var _rise := 0.0
var _push := 0.0
var _racker: Hand
var _rack_from := 0.0
var _rack := 0.0
var _racked := false
var _other_was_closed := false
var _trigger_shown := 0.0
var _swing := 0.0


func _init() -> void:
	super()
	add_to_group("guns")


## Call after build(). `tilt` is how far the grip leans from upright, in radians.
func set_gun(tilt: float) -> void:
	muzzle = mark(&"Muzzle")
	# The barrel leaves over the knuckles, which face -Y in the hand.
	var fist := Basis(Vector3.RIGHT, -PI / 2 + tilt)
	add_grip(&"pistol", mark(&"Grip"), mark(&"Grip"), [fist], 0.019)
	if mass > 2.0:
		# Carried by the fore-end: the fist goes round the barrel, any way up.
		var f := mark(&"Grip2")
		add_grip(&"fore", f + Vector3(0, 0, 0.07), f - Vector3(0, 0, 0.09), rolls(Basis.IDENTITY, 4), 0.025)
		add_grip(&"fore", f + Vector3(0, 0, 0.07), f - Vector3(0, 0, 0.09), rolls(Basis(Vector3.UP, PI), 4), 0.025)
	else:
		# Turned round to hit with the butt.
		var m := mark(&"Grip2").lerp(muzzle, 0.6)
		add_grip(&"handle", m, m, rolls(Basis(Vector3.UP, PI), 2), 0.016)
	turn = fist
	grip_kind = &"pistol"
	set_hold()
	npc_damage = 15.0


func feed(mag_file: String) -> void:
	var m := Game.make("weapons/" + mag_file) as Magazine
	if m:
		insert(m)


# --- Firing -------------------------------------------------------------------

func use() -> void:
	if grip_kind == &"pistol":
		pull_trigger()


## Held by the barrel, and the free hand closes on the pistol grip: it changes
## hands, and the first one stays as support.
func _update_support() -> void:
	var o := other_hand()
	if grip_kind != &"pistol" and o and o.is_fist() and not _other_closed and o.item == null and o.gripping == null \
			and o.global_position.distance_to(at(&"Grip")) < 0.1:
		var first: Hand = held_by
		first.item = null
		o.take(self)
		support = first
		support_mark = mark(&"Grip2")
		return
	super._update_support()


func pull_trigger() -> bool:
	if open or (_racker and _rack > 0.3):
		return false
	if not ready_to_fire():
		_click()
		return false
	if _since < 0.07:
		return false
	_shoot(global_transform * muzzle, global_basis * muzzle_dir, null)
	return true


func ready_to_fire() -> bool:
	if action == Action.REVOLVER:
		return wheel[(wheel_at + 1) % wheel.size()] == LIVE
	if action == Action.TOOL:
		return inside > 0
	return chamber == LIVE and not jammed and not locked_back


func rounds_left() -> int:
	if action == Action.REVOLVER:
		return wheel.count(LIVE)
	return inside + (magazine.rounds if magazine else 0) + (1 if chamber == LIVE else 0)


## For someone who is not the player. Works the action by itself. `shooter` is
## never hit. Returns false when it is empty.
func fire_from(from: Vector3, direction: Vector3, shooter: Enemy = null) -> bool:
	if not ready_to_fire():
		rack_back()
		rack_forward()
		if not ready_to_fire():
			_click()
			return false
	_shoot(from, direction.normalized(), shooter, true)
	if action in [Action.PUMP, Action.BOLT]:
		rack_back()
		rack_forward()
	return true


func _click() -> void:
	if action == Action.REVOLVER and not wheel.is_empty():
		_turn_wheel()
	Sfx.play(&"gun_empty", global_position)
	buzz(0.25, 0.02)
	if jammed:
		buzz(0.6, 0.1)


func _shoot(from: Vector3, dir: Vector3, shooter: Enemy, at_player := false) -> void:
	_since = 0.0
	var wide := spread
	if not at_player and marks.has(&"Grip2") and mass > 2.0 and not support:
		wide = spread * 3.0 + 0.035
	_launch(from, dir, wide, shooter, at_player)
	Sfx.play(sound, from, 6.0, 0.04)
	GunFx.flash(from, dir, kick)
	GunFx.ring_ears(from, report)
	Game.noise(from, report)
	_recoil()
	condition = maxf(0.0, condition - 0.0012)
	_after_shot()


## Sends out the bullets. The flare gun and nail gun replace this.
func _launch(from: Vector3, dir: Vector3, wide: float, shooter: Enemy, at_player: bool) -> void:
	for i in pellets:
		var side := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		var around := side.rotated(dir, randf() * TAU)
		bullet(from, (dir + around * wide * sqrt(randf())).normalized(), shooter, at_player)


## One bullet. Stops at walls, and goes through up to `pierce` bodies in order.
## Returns where it ended.
func bullet(from: Vector3, dir: Vector3, shooter: Enemy, at_player := false) -> Vector3:
	# Start inside the barrel, so a muzzle pressed into a body still hits it.
	var start := from - dir * 0.12
	var end := from + dir * reach
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from - dir * 0.05, end, 1))
	if not wall.is_empty():
		end = wall.position
	if at_player and is_instance_valid(Game.player):
		var p := Game.player
		var chest := p.camera.global_position
		var near := Geometry3D.get_closest_points_between_segments(start, end, chest, Vector3(chest.x, p.global_position.y + 0.3, chest.z))
		if near[0].distance_to(near[1]) < 0.2:
			p.hurt(40.0 * power, start)
			return near[0]
	# shot() wounds whoever it is asked about, so ask the nearest first.
	var line := enemies().filter(func(e: Enemy) -> bool: return e != shooter)
	line.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return (a.head_position() - start).dot(dir) < (b.head_position() - start).dot(dir))
	var through := 0
	for e: Enemy in line:
		if (e.head_position() - start).dot(dir) < -1.5:
			continue
		var hit_at := e.shot(start, end, power)
		if hit_at == Vector3.INF:
			continue
		through += 1
		struck(e, hit_at, dir)
		if through >= pierce:
			return hit_at
	if not wall.is_empty():
		GunFx.hole(wall.position, wall.normal)
	return end


func struck(_enemy: Enemy, where: Vector3, _dir: Vector3) -> void:
	if where.distance_to(global_position) < 1.0:
		BloodCoat.on(self).add(0.06)


func _recoil() -> void:
	var steady := 0.5 if support else 1.0
	_rise += kick * steady
	_push += kick * 0.18 * steady
	buzz(clampf(0.5 + kick * 3.0, 0.0, 1.0), 0.07 + kick * 0.5)


func _after_shot() -> void:
	match action:
		Action.AUTO:
			if randf() < jam_chance + (1.0 - condition) * 0.05:
				# The empty case caught in the slide. Rack it to clear it.
				jammed = true
				chamber = SPENT
				_rack = 0.35
			else:
				GunFx.casing(self, at(&"Eject"), caliber)
				chamber = EMPTY
				_rack = 1.0
				if not _chamber_next():
					locked_back = magazine != null
		Action.REVOLVER:
			_turn_wheel()
			wheel[wheel_at] = SPENT
		Action.TOOL:
			inside -= 1
		_:
			chamber = SPENT


func _chamber_next() -> bool:
	if magazine:
		if not magazine.take_round():
			return false
	elif inside > 0:
		inside -= 1
	else:
		return false
	chamber = LIVE
	return true


func _turn_wheel() -> void:
	wheel_at = (wheel_at + 1) % wheel.size()


# --- Working the action -------------------------------------------------------

## The slide, bolt or pump reaches the back: whatever was in the chamber comes out.
func rack_back() -> void:
	if chamber == LIVE:
		var r := Ammo.one(caliber)
		world().add_child(r)
		r.global_position = at(&"Eject")
		r.released(global_basis * Vector3(1.2, 1.0, 0.3), Vector3(5, 3, 8))
	elif chamber == SPENT:
		GunFx.casing(self, at(&"Eject"), caliber)
	chamber = EMPTY
	jammed = false
	locked_back = false
	Sfx.play(rack_sound, global_position)
	buzz(0.5, 0.04)


## It goes forward again and picks up the next round.
func rack_forward() -> void:
	if chamber == EMPTY:
		_chamber_next()
	locked_back = false


func flip() -> void:
	match action:
		Action.REVOLVER, Action.BREAK:
			_swing_open(not open)
		Action.AUTO:
			if locked_back and magazine and magazine.rounds > 0:
				rack_forward()
				Sfx.play(&"gun_empty", global_position)
			elif magazine:
				drop_magazine()


func _swing_open(to: bool) -> void:
	open = to
	Sfx.play(&"gun_empty", global_position)
	buzz(0.3, 0.03)
	if not open:
		return
	if action == Action.REVOLVER:
		for i in wheel.size():
			if wheel[i] == SPENT:
				GunFx.casing(self, at(&"Eject"), caliber)
				wheel[i] = EMPTY
	elif chamber == SPENT:
		GunFx.casing(self, at(&"Eject"), caliber)
		chamber = EMPTY


func drop_magazine() -> void:
	var m := magazine
	magazine = null
	m.in_gun = null
	m.reparent(world())
	m.add_to_group("items")
	m.collision_layer = 2
	m.collision_mask = 3
	m.released(global_basis * Vector3(0, -0.6, 0), Vector3.ZERO)
	m.refresh()
	Sfx.play(&"gun_reload", global_position, -4.0)
	buzz(0.3, 0.03)


func insert(m: Magazine) -> void:
	if m.held_by is Hand:
		m.held_by.item = null
	m.held_by = null
	m.support = null
	m.freeze = true
	m.collision_layer = 0
	m.collision_mask = 0
	# While it is in the gun it cannot be picked up by itself.
	m.remove_from_group("items")
	m.in_gun = self
	if m.get_parent():
		m.reparent(self, false)
	else:
		add_child(m)
	m.transform = Transform3D(Basis.IDENTITY, mark(&"MagWell") - m.mark(&"Grip"))
	magazine = m
	m.refresh()
	Sfx.play(&"gun_reload", global_position)
	buzz(0.6, 0.05)


## Pushes one round in by hand. False when it is full.
func load_one() -> bool:
	match action:
		Action.REVOLVER:
			if not open or not wheel.has(EMPTY):
				return false
			wheel[wheel.find(EMPTY)] = LIVE
		Action.BREAK:
			if not open or chamber != EMPTY:
				return false
			chamber = LIVE
		_:
			if inside >= inside_max:
				return false
			inside += 1
	Sfx.play(&"round_in", global_position, -6.0)
	buzz(0.4, 0.03)
	return true


func takes_loose() -> bool:
	return magazine_kind == &"" and marks.has(&"Load")


func _reload_from_other_hand() -> void:
	var o := other_hand()
	if o == null or o.item == null:
		return
	if magazine_kind != &"" and magazine == null and o.item is Magazine:
		var m: Magazine = o.item
		if m.kind == magazine_kind and (m.global_transform * m.mark(&"Grip")).distance_to(at(&"MagWell")) < 0.075:
			insert(m)
	elif takes_loose():
		var a := Ammo.offered(self, caliber, at(&"Load"))
		if a and load_one():
			if action == Action.TOOL:
				inside = mini(inside_max, inside + a.take_out(15) - 1)
			else:
				a.take_out(1)


## Which way, along the barrel, the other hand has moved since it took hold.
func _rack_hand() -> void:
	if action in [Action.REVOLVER, Action.BREAK, Action.TOOL]:
		return
	var o := other_hand()
	var closed := o != null and o.is_fist() and o.item == null and o.gripping == null
	if _racker and not closed:
		_racker = null
		if _racked:
			_racked = false
			rack_forward()
	if _racker == null and closed:
		if action == Action.PUMP:
			if support == o:
				_take_rack(o)
		elif not _other_was_closed and support != o and o.global_position.distance_to(at(&"Rack")) < 0.085:
			_take_rack(o)
	_other_was_closed = closed
	if _racker == null:
		return
	var back := _along(o) - _rack_from
	if action == Action.PUMP:
		# The support hand lines the gun up, so only its distance to the grip matters.
		back = _rack_from - o.global_position.distance_to(held_by.global_position)
		if back < 0.0:
			_rack_from -= back
			back = 0.0
	_rack = clampf(back / rack_travel, 0.0, 1.0)
	if not _racked and _rack > 0.85:
		_racked = true
		rack_back()
	elif _racked and _rack < 0.25:
		_racked = false
		rack_forward()


func _take_rack(o: Hand) -> void:
	_racker = o
	_racked = false
	o.buzz(0.3, 0.03)
	_rack_from = o.global_position.distance_to(held_by.global_position) if action == Action.PUMP else _along(o)


func _along(o: Hand) -> float:
	return (o.global_position - held_by.global_position).dot(global_basis.z)


# --- Every step ---------------------------------------------------------------

func support_point(to: Vector3) -> Vector3:
	# Close to the slide or bolt, a closing hand wants to rack it.
	if action in [Action.AUTO, Action.BOLT] and to.distance_to(mark(&"Rack")) < 0.085 \
			and to.distance_to(mark(&"Rack")) < to.distance_to(mark(&"Grip2")):
		return Vector3.INF
	return super.support_point(to)


func grabbed(hand: Node3D) -> void:
	super.grabbed(hand)
	# The hand that was working the slide may be this one.
	_racker = null


func released(velocity: Vector3, spin: Vector3) -> void:
	if _racked:
		rack_forward()
	_racker = null
	_racked = false
	super.released(velocity, spin)


func follow() -> void:
	super.follow()
	if not held_by:
		return
	# Muzzle climbs about the grip and settles back.
	var pivot := held_by.global_position
	var q := Basis(global_basis.x.normalized(), _rise)
	global_transform = Transform3D(q * global_basis, pivot + q * (global_position - pivot) + global_basis.z * _push)


func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	_since += dt
	_rise = lerpf(_rise, 0.0, minf(1.0, dt * 11.0))
	_push = lerpf(_push, 0.0, minf(1.0, dt * 16.0))
	if held_by is Hand and grip_kind == &"pistol":
		_rack_hand()
		_reload_from_other_hand()
		if automatic > 0.0 and held_by.trigger > 0.6 and _since >= automatic and _since < 1.0 and ready_to_fire():
			pull_trigger()
	if _racker == null:
		_rack = move_toward(_rack, 1.0 if locked_back else (0.35 if jammed else 0.0), dt * 14.0)
	_show_parts(dt)


func _show_parts(dt: float) -> void:
	set_part(rack_part, Vector3(0, 0, _rack * rack_travel))
	var pulled: float = held_by.trigger if held_by is Hand else 0.0
	_trigger_shown = lerpf(_trigger_shown, pulled, minf(1.0, dt * 30.0))
	set_part(&"Trigger", Vector3.ZERO, Basis(Vector3.RIGHT, -0.3 * _trigger_shown))
	if action in [Action.REVOLVER, Action.BREAK]:
		_swing = move_toward(_swing, 1.0 if open else 0.0, dt * 6.0)
