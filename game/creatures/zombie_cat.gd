class_name ZombieCat
extends Beast
## Sits somewhere high and only watches. When you look away it drops onto your
## shoulders and claws until you pull it off. It lands on its feet.

enum Mode { WATCH, STALK, JUMP, CLING, FLEE }

var mode := Mode.WATCH
## Set true on a roof to have it follow along for a while before it attacks.
var patience := 6.0
var _clock := 0.0
var _claw := 0.0
var _side := 1.0


func _init() -> void:
	shape = &"zombie_cat"
	health = 18.0
	turn_speed = 9.0
	hurt_sound = &"zombie_cat_hiss"


func _ready() -> void:
	super._ready()
	want[&"sit"] = 1.0
	_side = 1.0 if randf() < 0.5 else -1.0


func is_calm() -> bool:
	return dead or mode == Mode.WATCH


func _set_mode(m: Mode) -> void:
	mode = m
	_clock = 0.0


func hear(_at_point: Vector3) -> void:
	want[&"ears_back"] = 1.0


func _think(dt: float) -> void:
	_clock += dt
	if target == null:
		target = Game.player
	if target is not Player:
		halt(dt)
		return
	var p := target as Player
	var eye := p.camera.global_position
	var far := global_position.distance_to(p.global_position)
	look_at_point = eye
	want[&"ears_back"] = move_toward(want[&"ears_back"], 1.0 if mode in [Mode.STALK, Mode.CLING] else 0.0, dt)
	match mode:
		Mode.WATCH:
			if far > 4.5 and _roof_ahead(p.global_position):
				# Keeps pace with you along the rooftops.
				want[&"sit"] = 0.0
				travel(p.global_position, 2.2, 3.5, dt)
				return
			halt(dt)
			face(eye, dt * 0.4)
			want[&"sit"] = 1.0
			want[&"tail_up"] = 0.0
			want[&"wag"] = 0.12
			var stared := (-p.camera.global_basis.z).dot((head_position() - eye).normalized()) > 0.92
			if far < 5.0 and not stared:
				patience -= dt
			if patience <= 0.0 and far < 4.5 and not stared:
				_set_mode(Mode.STALK)
		Mode.STALK:
			want[&"sit"] = 0.0
			want[&"crouch"] = 1.0
			want[&"wag"] = 0.35
			travel(p.global_position, 1.1, 1.7, dt)
			if _clock > 0.9 and far < 3.4:
				want[&"crouch"] = 0.0
				Sfx.play(&"zombie_cat_hiss", head_position(), 2.0)
				leap(_perch(p), clampf(far * 0.16, 0.3, 0.6))
				_set_mode(Mode.JUMP)
		Mode.JUMP:
			want[&"jaw"] = 0.8
			if global_position.distance_to(_perch(p)) < 0.34:
				airborne = false
				velocity = Vector3.ZERO
				_set_mode(Mode.CLING)
				p.hurt(4.0, head_position())
			elif not airborne:
				_set_mode(Mode.FLEE)
		Mode.CLING:
			global_position = _perch(p)
			speed = 0.0
			var ahead := -p.camera.global_basis.z
			_heading = atan2(ahead.x, ahead.z) - 1.1 * _side
			global_rotation = Vector3(0, _heading, 0)
			want[&"crouch"] = 1.0
			want[&"jaw"] = 0.5 + 0.5 * sin(_time * 9.0)
			want[&"shake"] = 0.25
			look_at_point = p.mouth_position()
			_claw += dt
			if _claw > 0.7:
				_claw = 0.0
				p.hurt(2.5, head_position())
				Sfx.play(&"flesh_tear", head_position(), -8.0)
		Mode.FLEE:
			want[&"shake"] = 0.0
			want[&"crouch"] = 0.3
			want[&"sit"] = 0.0
			want[&"jaw"] = 0.1
			var away := (global_position - p.global_position).normalized().rotated(Vector3.UP, 0.5 * _side)
			travel(global_position + away * 3.0, 4.5, 0.1, dt)
			if _clock > 3.0:
				patience = randf_range(2.0, 5.0)
				_set_mode(Mode.WATCH)


## Something to stand on one step further toward you, at this height.
func _roof_ahead(goal: Vector3) -> bool:
	var step := ((goal - global_position) * Vector3(1, 0, 1)).normalized() * 0.35
	var from := global_position + step + Vector3(0, 0.3, 0)
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -0.6, 0), 1)).is_empty()


func _perch(p: Player) -> Vector3:
	var b := p.camera.global_basis
	return p.camera.global_position + Vector3(b.x.x, 0, b.x.z).normalized() * 0.17 * _side + Vector3(0, -0.20, 0) - Vector3(b.z.x, 0, b.z.z) * 0.10


func grab(hand: Object, at: Vector3) -> bool:
	if nearest_bone(at, 0.10) == &"" or hand is not Node3D:
		return false
	held_by = hand
	airborne = false
	want[&"crouch"] = 0.0
	want[&"sit"] = 0.0
	Sfx.play(&"zombie_cat_hiss", head_position())
	_set_mode(Mode.FLEE)
	return true


## Held by the scruff: it hangs, kicks and twists.
func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if held_by:
		global_position = held_by.global_position - global_basis * (rest[&"Neck"] + Vector3(0, 0.03, 0))
		want[&"shake"] = 0.6 if not dead else 0.0
		want[&"jaw"] = 0.9 if not dead else 0.5
		speed = 0.0 if dead else 1.6
	elif airborne and not dead:
		want[&"shake"] = 0.0


func release(hand: Object) -> void:
	if held_by == hand:
		throw_from(hand)


func landed(hit_speed: float) -> void:
	if hit_speed > 9.0:
		_damage((hit_speed - 7.0) * 4.0, false)
