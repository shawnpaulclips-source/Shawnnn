class_name ZombieDog
extends Beast
## Hunts with others of its kind: one circles behind you while the rest keep you
## busy. It lunges for the arm you block with and hangs on until you pry it off.

enum Mode { PROWL, HUNT, CIRCLE, WINDUP, LUNGE, LATCHED, BACK_OFF }

const SIGHT := 12.0

var mode := Mode.PROWL
var home := Vector3.ZERO
var _clock := 0.0
var _side := 1.0
var _roam := Vector3.ZERO
var _prey_hand: Node3D
var _bite := 0.0
var _pry := 0.0
var _pry_hand: Object
var _pry_from := Vector3.ZERO
var _growl := 0.0


func _init() -> void:
	shape = &"zombie_dog"
	health = 55.0


func _ready() -> void:
	super._ready()
	add_to_group("zombie_dogs")
	home = global_position
	_roam = home
	_side = 1.0 if randf() < 0.5 else -1.0
	want[&"tail_up"] = -0.2


func is_calm() -> bool:
	return dead or mode == Mode.PROWL


func hear(at: Vector3) -> void:
	if mode == Mode.PROWL and not dead:
		_roam = at
		look_at_point = at


func _set_mode(m: Mode) -> void:
	mode = m
	_clock = 0.0


func _think(dt: float) -> void:
	_clock += dt
	_growl -= dt
	want[&"crouch"] = 0.0
	want[&"growl"] = 0.0
	want[&"jaw"] = 0.15
	if mode == Mode.LATCHED:
		_hang_on(dt)
		return
	if target == null:
		target = Game.player
	if target == null:
		halt(dt)
		return
	var far := global_position.distance_to(target.global_position)
	match mode:
		Mode.PROWL:
			if travel(_roam, 0.9, 0.3, dt) < 0.5 and _clock > 3.0:
				_clock = 0.0
				_roam = home + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
			want[&"eat"] = 0.55 if speed < 0.1 and fposmod(_clock, 3.0) > 1.2 else 0.0
			if far < SIGHT and _sees(target):
				for d: ZombieDog in get_tree().get_nodes_in_group("zombie_dogs"):
					if d.global_position.distance_to(global_position) < 15.0 and d.mode == Mode.PROWL:
						d._set_mode(Mode.HUNT)
				Sfx.play(&"zombie_dog_bark", head_position(), 2.0)
		Mode.HUNT, Mode.CIRCLE:
			want[&"eat"] = 0.0
			look_at_point = _player_head()
			mode = Mode.CIRCLE if _my_place() == 2 else Mode.HUNT
			_snarl()
			if mode == Mode.CIRCLE:
				_circle_behind(far, dt)
			else:
				travel(target.global_position, 4.6 if far > 4.0 else 2.2, 1.9, dt)
			want[&"growl"] = 1.0 if far < 4.5 else 0.0
			if far < 2.5 and _clock > 1.1 and _my_turn():
				_set_mode(Mode.WINDUP)
		Mode.WINDUP:
			halt(dt)
			face(target.global_position, dt)
			want[&"crouch"] = 1.0
			want[&"growl"] = 1.0
			want[&"ears_back"] = 1.0
			if _clock > 0.55:
				_lunge()
		Mode.LUNGE:
			want[&"jaw"] = 1.0
			_try_bite()
			if not airborne and mode == Mode.LUNGE:
				_set_mode(Mode.BACK_OFF)
		Mode.BACK_OFF:
			want[&"ears_back"] = 0.4
			var away := global_position - target.global_position
			away.y = 0.0
			travel(global_position + away.normalized().rotated(Vector3.UP, 0.7 * _side) * 3.0, 3.0, 0.2, dt)
			if _clock > 1.3:
				_set_mode(Mode.HUNT)


func _sees(who: Node3D) -> bool:
	var to := who.global_position - global_position
	if to.length() < 3.0:
		return true
	if Vector3(sin(_heading), 0, cos(_heading)).dot(to.normalized()) < -0.1:
		return false
	var q := PhysicsRayQueryParameters3D.create(head_position(), _player_head(), 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _player_head() -> Vector3:
	return target.camera.global_position if target is Player else target.global_position + Vector3.UP


## 0 and 1 stay in front, 2 goes round the back. Places close up as dogs die.
func _my_place() -> int:
	var n := 0
	for d: ZombieDog in get_tree().get_nodes_in_group("zombie_dogs"):
		if d == self:
			return n % 3
		if not d.dead and d.mode != Mode.PROWL and d.global_position.distance_to(global_position) < 15.0:
			n += 1
	return 0


## Only one is in the air or on your arm at a time.
func _my_turn() -> bool:
	for d: ZombieDog in get_tree().get_nodes_in_group("zombie_dogs"):
		if d != self and not d.dead and d.mode in [Mode.WINDUP, Mode.LUNGE, Mode.LATCHED]:
			return false
	return true


func _circle_behind(far: float, dt: float) -> void:
	var look := -(target.camera as Node3D).global_basis.z if target is Player else target.global_basis.z
	look.y = 0.0
	var from := global_position - target.global_position
	from.y = 0.0
	var wide := 2.3
	if from.normalized().dot(look.normalized()) < -0.6:
		travel(target.global_position, 2.4, 1.8, dt)
		return
	var round := from.normalized().rotated(Vector3.UP, 0.7 * _side) * maxf(wide, minf(far, 4.0))
	travel(target.global_position + round, 4.2, 0.1, dt)


func _snarl() -> void:
	if _growl <= 0.0:
		_growl = randf_range(2.0, 4.0)
		Sfx.play(&"zombie_dog_growl" if randf() < 0.7 else &"zombie_dog_bark", head_position(), -2.0)


func _lunge() -> void:
	_prey_hand = null
	var at := _player_head() + Vector3(0, -0.45, 0)
	if target is Player:
		# The arm held up between you and the dog is the one it takes.
		var best := 0.9
		for h: Hand in target.hands:
			var d := h.global_position.distance_to(mouth_position())
			var reach := h.global_position.distance_to(_player_head())
			if reach > 0.25 and d - reach * 0.3 < best + 1.2:
				best = d - reach * 0.3 - 1.2
				_prey_hand = h
		if _prey_hand:
			at = _prey_hand.global_position
	var aim := at - global_basis * Vector3(0, 0.72, 0.5) * size
	aim.y = maxf(aim.y, _floor + 0.15)
	_set_mode(Mode.LUNGE)
	Sfx.play(&"zombie_dog_bark", head_position(), 3.0)
	leap(aim, 0.38)


func _try_bite() -> void:
	if target is not Player or (target as Player).health <= 0.0:
		return
	if _prey_hand and mouth_position().distance_to(_prey_hand.global_position) < 0.30:
		_set_mode(Mode.LATCHED)
		airborne = false
		_bite = 0.0
		_pry = 0.0
		target.hurt(9.0, mouth_position())
		Sfx.play(&"flesh_tear", mouth_position())
		return
	if mouth_position().distance_to(_player_head() + Vector3(0, -0.4, 0)) < 0.45:
		target.hurt(12.0, mouth_position())
		Sfx.play(&"flesh_tear", mouth_position())
		_set_mode(Mode.BACK_OFF)


## Teeth in your arm: it follows the hand, thrashing, until pried or shaken off.
func _hang_on(dt: float) -> void:
	if _prey_hand == null or not is_instance_valid(_prey_hand) or target.health <= 0.0:
		_drop_off(Vector3.ZERO)
		return
	look_at_point = Vector3.INF
	want[&"growl"] = 0.0
	want[&"jaw"] = 0.25 + _pry
	want[&"shake"] = 0.45 if fposmod(_clock, 1.5) < 0.6 else 0.05
	want[&"stretch"] = 0.0
	var off := mouth_position() - global_position
	var at := _prey_hand.global_position + Vector3(0, 0.02, 0) - off
	at.y = maxf(at.y, _floor)
	global_position = global_position.lerp(at, 1.0 - exp(-dt * 22.0))
	face(target.global_position, dt)
	_bite += dt
	if _bite > 0.8:
		_bite = 0.0
		target.hurt(4.0, mouth_position())
		Gore.spray(mouth_position(), Vector3.DOWN, 0.2)
		if _prey_hand is Hand:
			_prey_hand.buzz(1.0, 0.2)
	if _pry_hand:
		var pulled: float = (_pry_hand.global_position - _prey_hand.global_position).length() - _pry_from.length()
		_pry = clampf(maxf(_pry, pulled / 0.14), 0.0, 1.0)
		if _pry_hand.has_method("buzz"):
			_pry_hand.buzz(0.3 + _pry * 0.5, 0.03)
		if _pry >= 1.0:
			Sfx.play(&"bone_break", mouth_position())
			_damage(18.0, false)
			_drop_off(_pry_hand.velocity if _pry_hand is Hand else Vector3.ZERO)
	elif _prey_hand is Hand and _prey_hand.velocity.length() > 4.5:
		_drop_off(_prey_hand.velocity * 0.6)


func _drop_off(push: Vector3) -> void:
	if _pry_hand is Hand:
		_pry_hand.gripping = null
	_pry_hand = null
	_prey_hand = null
	want[&"shake"] = 0.0
	if dead:
		return
	airborne = true
	velocity = push + Vector3.UP * 1.0
	_set_mode(Mode.BACK_OFF)


func die() -> void:
	super.die()
	if mode == Mode.LATCHED:
		_drop_off(Vector3.ZERO)
		airborne = true


func knocked(swing: Vector3) -> void:
	if mode == Mode.LATCHED and swing.length() > 3.0:
		_drop_off(swing * 0.3)
	elif mode != Mode.LATCHED and swing.length() > 3.0:
		_set_mode(Mode.BACK_OFF)


func grab(hand: Object, at: Vector3) -> bool:
	if nearest_bone(at, 0.07) == &"":
		return false
	if mode == Mode.LATCHED and hand != _prey_hand:
		_pry_hand = hand
		_pry_from = (hand as Node3D).global_position - _prey_hand.global_position
		return true
	return false


func release(hand: Object) -> void:
	if hand == _pry_hand:
		_pry_hand = null
