class_name ZombieRat
extends Beast
## One rat of a swarm. Goes for dropped food first, then bodies, then you. Stand
## still and it climbs your legs. Pick it off, throw it, or step on it.

enum Mode { ROAM, EAT, GNAW, CHASE, CLIMB, FLEE }

var mode := Mode.ROAM
## Old Maggie's rats leave you alone until one of them is hurt.
var tame := false
var home := Vector3.ZERO
var meal: Node3D
var _clock := randf() * 2.0
var _spot := Vector3.ZERO
var _height := 0.0
var _angle := randf() * TAU
var _nip := 0.0

static var _still := 0.0
static var _still_frame := -1


func _init() -> void:
	shape = &"zombie_rat"
	health = 5.0
	turn_speed = 11.0
	grain = 3.0
	hurt_sound = &"zombie_rat_squeal"


func _ready() -> void:
	super._ready()
	add_to_group("rats")
	home = global_position
	_spot = home


func _rate() -> int:
	return super._rate() if held_by or airborne else maxi(2, super._rate())


func is_calm() -> bool:
	return dead or tame or mode in [Mode.ROAM, Mode.EAT, Mode.GNAW]


func _set_mode(m: Mode) -> void:
	mode = m
	_clock = 0.0


func hear(at: Vector3) -> void:
	if at.distance_to(global_position) < 3.0 and mode != Mode.CLIMB:
		_spot = global_position + (global_position - at).normalized() * 3.0
		_set_mode(Mode.FLEE)


## Seconds the player has stood still, shared by the whole swarm.
static func still_time(p: Player) -> float:
	if _still_frame != Engine.get_physics_frames():
		var steps := clampi(Engine.get_physics_frames() - _still_frame, 1, 8)
		_still_frame = Engine.get_physics_frames()
		_still = _still + steps / 72.0 if Vector2(p.velocity.x, p.velocity.z).length() < 0.25 else 0.0
	return _still


func _think(dt: float) -> void:
	_clock += dt
	if target == null:
		target = Game.player
	want[&"eat"] = 0.0
	want[&"jaw"] = 0.0
	var p := target as Player
	if mode in [Mode.ROAM, Mode.CHASE] and _clock > 0.4:
		_look_for_work(p)
	match mode:
		Mode.ROAM:
			if travel(_spot, 0.9, 0.05, dt) < 0.1 and _clock > 1.2:
				_clock = 0.0
				_spot = home + Vector3(randf_range(-1.6, 1.6), 0, randf_range(-1.6, 1.6))
			want[&"beg"] = 1.0 if speed < 0.05 and fposmod(_time, 4.0) > 2.8 else 0.0
		Mode.EAT, Mode.GNAW:
			if not is_instance_valid(meal) or (meal is Item and meal.held_by):
				meal = null
				_set_mode(Mode.ROAM)
				return
			var at := _meal_point()
			var round := Vector3(sin(_angle), 0, cos(_angle)) * 0.13
			if travel(at + round, 1.7, 0.04, dt) < 0.12:
				face(at, dt)
				want[&"eat"] = 1.0
				_nibble(dt)
		Mode.CHASE:
			want[&"beg"] = 0.0
			if p == null or tame:
				_set_mode(Mode.ROAM)
				return
			var side := Vector3(sin(_angle + _time * 0.4), 0, cos(_angle + _time * 0.4))
			var far := travel(p.global_position + side * 0.22, 2.1, 0.03, dt)
			if far < 0.14:
				if still_time(p) > 1.2:
					_height = 0.05
					_set_mode(Mode.CLIMB)
					Sfx.play(&"zombie_rat_squeal", global_position, -6.0)
				else:
					_bite(p, dt, 1.0)
		Mode.CLIMB:
			_climb(p, dt)
		Mode.FLEE:
			travel(_spot, 2.3, 0.1, dt)
			if _clock > 2.0:
				_set_mode(Mode.ROAM)


func _look_for_work(p: Player) -> void:
	var food := find_food(["meat", "ration", "treat"], 6.0)
	if food:
		meal = food
		_set_mode(Mode.EAT)
		return
	for z: Enemy in get_tree().get_nodes_in_group("enemies"):
		if z is Zombie and z.is_dead() and z.global_position.distance_to(global_position) < 7.0:
			meal = z
			_set_mode(Mode.GNAW)
			return
	if p and not tame and p.health > 0.0 and mode == Mode.ROAM and p.global_position.distance_to(global_position) < 5.0:
		_set_mode(Mode.CHASE)


func _meal_point() -> Vector3:
	if meal is Zombie:
		var z := meal as Zombie
		return z.sim.pos[[&"Hips", &"Chest", &"UpperChest", &"Head"][int(_angle * 2.0) % 3]]
	return meal.global_position


## Food goes in seconds. A whole body takes the swarm a couple of minutes.
func _nibble(dt: float) -> void:
	var bites: float = meal.get_meta("eaten", 0.0) + dt
	meal.set_meta("eaten", bites)
	if randf() < dt * 0.5:
		Gore.drip(_meal_point() + Vector3(0, 0.1, 0))
		Sfx.play(&"zombie_dog_eat", global_position, -20.0, 0.3)
	if bites < (12.0 if meal is Item else 140.0):
		return
	if meal is Zombie:
		for d in meal.debris:
			if is_instance_valid(d) and d.held_by == null and d.pack == null:
				d.queue_free()
	meal.queue_free()
	meal = null


func _climb(p: Player, dt: float) -> void:
	if p == null or p.health <= 0.0:
		_shaken(Vector3.ZERO)
		return
	# Stamping or running throws them off.
	if Vector2(p.velocity.x, p.velocity.z).length() > 1.2 and randf() < dt * 2.2:
		_shaken(p.velocity * 0.5)
		return
	_height = move_toward(_height, p.camera.global_position.y - p.global_position.y - 0.45, dt * 0.35)
	_angle += dt * 0.5
	var out := Vector3(sin(_angle), 0, cos(_angle))
	global_position = p.global_position + out * 0.17 + Vector3(0, _height, 0)
	# Nose up, belly against you.
	global_basis = Basis(Vector3.UP.cross(-out) * -1.0, out, Vector3.UP).orthonormalized()
	speed = 0.25
	want[&"crouch"] = 0.4
	_bite(p, dt, 1.4)


func _bite(p: Player, dt: float, rate: float) -> void:
	_nip += dt * rate
	want[&"jaw"] = 0.8
	if _nip > 1.3:
		_nip = 0.0
		p.hurt(1.5, global_position)


func _shaken(push: Vector3) -> void:
	airborne = true
	velocity = push + Vector3(randfn(0, 0.8), 1.4, randfn(0, 0.8))
	global_rotation = Vector3(0, _heading, 0)
	want[&"crouch"] = 0.0
	_spot = global_position + Vector3(randfn(0, 1.5), 0, randfn(0, 1.5))
	_set_mode(Mode.FLEE)


func grab(hand: Object, at: Vector3) -> bool:
	if nearest_bone(at, 0.07) == &"" or hand is not Node3D:
		return false
	held_by = hand
	airborne = false
	global_rotation = Vector3(0, _heading, 0)
	Sfx.play(&"zombie_rat_squeal", global_position)
	_set_mode(Mode.FLEE)
	return true


func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if held_by:
		global_position = held_by.global_position - global_basis * rest[&"Chest"]
		want[&"shake"] = 0.0 if dead else 0.7
		speed = 0.0 if dead else 0.9
		# A hard squeeze of the trigger ends it.
		if not dead and held_by is Hand and held_by.trigger > 0.85:
			Sfx.play(&"organ_squish", global_position)
			Gore.spray(global_position, Vector3.UP, 0.4)
			die()
	elif not dead:
		want[&"shake"] = 0.0
		_underfoot()


func _underfoot() -> void:
	if mode == Mode.CLIMB or airborne or target is not Player:
		return
	var p := target as Player
	if p.velocity.length() > 1.0 and Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length() < 0.09:
		Sfx.play(&"organ_squish", global_position)
		Gore.spray(global_position, Vector3.UP, 0.35)
		die()


func release(hand: Object) -> void:
	if held_by == hand:
		throw_from(hand)


func landed(hit_speed: float) -> void:
	if hit_speed > 5.0:
		_damage(hit_speed * 1.5, false)
