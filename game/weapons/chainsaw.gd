extends Melee
## Cuts anything. Burns fuel and calls everyone. Pull the cord with your other hand
## to start it, squeeze the trigger for speed, and A or X stops it.

const TANK := 90.0
const CORD := 0.32

var running := false
## Seconds of full throttle left.
var fuel := TANK
var speed := 0.0

var _puller: Hand
var _pull_from := 0.0
var _closed := true
var _call := 0.0
var _sound: AudioStreamPlayer3D
var _smoke: CPUParticles3D


func _ready() -> void:
	build("chainsaw", "Chainsaw", 5.5)
	# The rear handle lies across the fist, like a pistol grip lying flat.
	var fist := Basis(Vector3.RIGHT, -0.5)
	add_grip(&"handle", mark(&"Grip"), mark(&"Grip"), [fist], 0.016)
	turn = fist
	set_hold()
	hit_noise = 6.0
	npc_damage = 45.0
	sharpen_up(4.0)
	_sound = AudioStreamPlayer3D.new()
	_sound.unit_size = 6.0
	var path := "res://audio/sfx/chainsaw_loop.ogg"
	if ResourceLoader.exists(path):
		_sound.stream = load(path)
	add_child(_sound)
	_smoke = GunFx.me().puff(Color(0.4, 0.4, 0.4, 0.18), 8, 0.9, 0.12)
	_smoke.reparent(self)
	_smoke.one_shot = false
	_smoke.explosiveness = 0.0
	_smoke.position = mark(&"Exhaust")


func flip() -> void:
	if running:
		stop()


func start() -> void:
	if fuel <= 0.0:
		Sfx.play(&"gun_empty", global_position)
		return
	running = true
	_smoke.emitting = true
	if _sound.stream:
		_sound.play()


func stop() -> void:
	running = false
	_smoke.emitting = false
	_sound.stop()


func released(velocity: Vector3, spin: Vector3) -> void:
	super.released(velocity, spin)
	if held_by == null:
		stop()


## Petrol from a can.
func refuel(seconds: float) -> void:
	fuel = minf(TANK, fuel + seconds)


func support_point(to: Vector3) -> Vector3:
	if to.distance_to(mark(&"Cord")) < to.distance_to(mark(&"Grip2")):
		return Vector3.INF
	return mark(&"Grip2")


func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	_work_cord()
	var squeeze: float = held_by.trigger if held_by is Hand else 0.0
	speed = move_toward(speed, (0.15 + squeeze * 0.85) if running else 0.0, dt * 3.0)
	if not running:
		return
	fuel -= dt * speed
	if fuel <= 0.0:
		stop()
		return
	_sound.pitch_scale = lerpf(0.7, 1.35, speed)
	_sound.volume_db = lerpf(-10.0, 2.0, speed)
	model.rotation = Vector3(randfn(0, 0.002), randfn(0, 0.002), 0) * (0.5 + speed)
	set_part(&"Chain", Vector3(0, 0, fposmod(Time.get_ticks_msec() * 0.00121, 0.0126) * speed))
	buzz(0.15 + speed * 0.35, 0.03)
	_call -= dt
	if _call <= 0.0:
		_call = 1.0
		Game.noise(global_position, lerpf(60.0, 200.0, speed))


func _work_cord() -> void:
	var o := other_hand()
	var closed := o != null and o.is_fist()
	if closed and not _closed and o.item == null and support == null and o.global_position.distance_to(at(&"Cord")) < 0.1:
		_puller = o
	if not closed or o.item:
		_puller = null
	_closed = closed
	var out := 0.0
	if _puller:
		out = _puller.global_position.distance_to(at(&"Cord"))
		if out > CORD:
			_puller.buzz(0.9, 0.1)
			# It does not always catch the first time.
			if not running and _puller.velocity.length() > 0.9 and randf() < 0.6:
				start()
			else:
				Sfx.play(&"gun_reload", global_position, -6.0)
			_puller = null
	if parts.has(&"Cord"):
		var to := global_basis.inverse() * (_puller.global_position - at(&"Cord")) if _puller else Vector3.ZERO
		set_part(&"Cord", to)


func hit(was: Transform3D, now: Transform3D, dt: float) -> void:
	if speed < 0.4:
		# Not running, it is only a heavy lump.
		club(was, now, dt, blade_tip, 0.05, 1.2)
		return
	# The chain moves even when your hand does not, so holding it there cuts.
	var drag := Transform3D(now.basis, now.origin - now.basis.y * 0.016 * speed)
	if cut(drag, now, dt, blade_base, blade_tip, bite) > 0.0:
		buzz(1.0, 0.05)
		if randf() < 0.3:
			Gore.spray(now * blade_base.lerp(blade_tip, randf()), now.basis.y.normalized() + now.basis.z.normalized(), 0.5)
