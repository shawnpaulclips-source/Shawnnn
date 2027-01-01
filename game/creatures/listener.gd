class_name Listener
extends Monster
## No eyes at all. It hears footsteps, gunshots, and your real voice through the
## headset microphone. Stay quiet and it walks straight past you.

## Loudness of your real voice that gives you away.
const VOICE := 0.06

var _certain := 0.0
var _last_sound := Vector3.INF
var _wander := 0.0
var _click := 0.0
var home := Vector3.ZERO


func _init() -> void:
	shape = &"listener"
	stoop = 0.18
	fast = 1.7
	strong = 16.0
	patience = 0
	gore_look = {"corrosion": 0.45}


func _ready() -> void:
	super._ready()
	home = global_position
	_met = true


func is_calm() -> bool:
	return mode == Mode.DEAD or _certain <= 0.0


func is_blind() -> bool:
	return true


## How sure it is of where you are, 0 to about 6 seconds' worth.
func certainty() -> float:
	return _certain


func hear(at: Vector3) -> void:
	if mode == Mode.DEAD:
		return
	_last_sound = at
	if _certain < 1.0:
		Sfx.play(&"zombie_throat_click", head_position(), 2.0)
	_certain = 6.0


func _felt(_by: StringName) -> void:
	if target:
		hear(target.global_position)


func turn_on_you() -> void:
	_felt(&"")


func _think(dt: float) -> void:
	_t += dt
	if target == null:
		target = Game.player
	if mode == Mode.DEAD or target is not Player:
		super._think(dt)
		return
	var p := target as Player
	var far := p.global_position.distance_to(global_position)
	_listen(p, far)
	if mode == Mode.CRAWLING or not _can_stand():
		mood = Mood.HOSTILE
		super._think(dt)
		return
	sim.muscle = move_toward(sim.muscle, 1.0, dt * 0.9)
	_certain -= dt
	_click -= dt
	_jaw = move_toward(_jaw, 0.1, dt)
	if _click <= 0.0:
		_click = randf_range(1.6, 3.4) if _certain <= 0.0 else 0.7
		_jaw = 0.35
		Sfx.play(&"zombie_throat_click", head_position(), -4.0, 0.15)
	var hunting := _certain > 0.0 and _last_sound != Vector3.INF
	mood = Mood.HOSTILE if hunting else Mood.TALK
	var goal := _last_sound if hunting else walk_to
	if not hunting:
		_attack = 0.0
		if far < 1.3:
			# Right beside you, tilting its head, and not sure.
			gesture = &"reach"
			gesture_left = 0.2
			point_at = p.camera.global_position + Vector3(sin(_t) * 0.3, 0.1, 0)
		else:
			gesture = &"idle"
		_wander -= dt
		if _wander <= 0.0 or walk_to == Vector3.INF:
			_wander = randf_range(5.0, 10.0)
			walk_to = home + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
			goal = walk_to
	var to := (goal - global_position) * Vector3(1, 0, 1)
	look_at_point = goal + Vector3(sin(_t * 0.8) * 2.0, 1.5, 0)
	_heading = rotate_toward(_heading, atan2(to.x, to.z), dt * (4.0 if hunting else 1.0))
	global_rotation = Vector3(0, _heading, 0)
	var top := WALK_SPEED + fast if hunting else 0.55
	_speed = move_toward(_speed, top if to.length() > 0.6 and grips.is_empty() else 0.0, dt * 3.0)
	global_position += _clear(Vector3(sin(_heading), 0, cos(_heading)) * _speed * dt)
	if hunting:
		if to.length() < 0.7 and far > 1.4:
			# It got to where the sound was and nobody is there.
			_certain = minf(_certain, 1.2)
		var health_was := p.health
		_think_attack(dt, far)
		if p.health < health_was:
			p.hurt(strong, head_position())


func _listen(p: Player, far: float) -> void:
	var loud := MicEar.level(get_tree())
	if loud > VOICE and far < 4.0 + loud * 40.0:
		hear(p.global_position)
	var steps := Vector2(p.velocity.x, p.velocity.z).length()
	if steps > 1.5 and far < 5.0 or steps > 0.7 and far < 1.6:
		hear(p.global_position)


func can_call() -> bool:
	return true
