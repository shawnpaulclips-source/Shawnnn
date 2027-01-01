class_name Player
extends CharacterBody3D
## Your body, head and hands, the sheath on your hip and the pack on your back.

signal fell
signal was_hurt(amount: float)
## Two open hands met. speed in metres per second.
signal clapped(at: Vector3, speed: float)

const WALK := 1.9
const TURN := deg_to_rad(30.0)

var health := 100.0
## Other systems change these: weight and hunger slow you, exhaustion weakens rips.
var pace := 1.0
var strength := 1.0
## 1 fresh, 0 exhausted. Fast swings and ripping use it up, standing still brings it back.
var stamina := 1.0
## Cutscenes set this to hold the feet still. Head and hands always stay free.
var rooted := false
## Child of the left wrist, for the watch.
var wrist: Node3D
var origin: XROrigin3D
var camera: XRCamera3D
var hands: Array[Hand] = []
var pack: Backpack
var knife: Knife
## Off in tests, which move the head and hands themselves.
var tracked := true

var _vignette: ShaderMaterial
var _hurt := 0.0
var _black := 1.0
var _fade := 0.0
var _slow_tint := 0.0
var _turned := false
var _flipped := false
var _slowed := false
var _since_hurt := 10.0
var _clap_ready := true
var _beat := 0.0
var _down := false
var _falling := 0.0
var _sheath: Node3D


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	var c := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.2
	shape.height = 1.5
	c.shape = shape
	c.position.y = 0.8
	add_child(c)
	origin = XROrigin3D.new()
	add_child(origin)
	camera = XRCamera3D.new()
	camera.near = 0.04
	camera.far = 60.0
	camera.position.y = 1.68
	origin.add_child(camera)
	for is_left in [true, false]:
		var hand := Hand.new()
		hand.left = is_left
		hand.player = self
		hand.name = "LeftHand" if is_left else "RightHand"
		if tracked:
			var ctl := XRController3D.new()
			ctl.tracker = &"left_hand" if is_left else &"right_hand"
			ctl.pose = &"grip"
			origin.add_child(ctl)
			hand.controller = ctl
		add_child(hand)
		hand.top_level = true
		hands.append(hand)
		if is_left:
			wrist = Node3D.new()
			wrist.position = Vector3(-0.022, 0.075, 0.0)
			hand.add_child(wrist)
	add_to_group("player")
	_build_vignette()
	_build_sheath()
	_build_gauge()


func _build_vignette() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.5)
	_vignette = ShaderMaterial.new()
	_vignette.shader = load("res://shaders/vignette.gdshader")
	_vignette.render_priority = 100
	quad.material = _vignette
	var n := MeshInstance3D.new()
	n.mesh = quad
	n.position.z = -0.09
	n.extra_cull_margin = 100.0
	camera.add_child(n)


func _build_sheath() -> void:
	_sheath = Node3D.new()
	add_child(_sheath)
	Props._add(_sheath, Props._box(0.03, 0.22, 0.05), Props._mat(Color(0.11, 0.08, 0.05), 0.9), Vector3(0, -0.15, 0))
	Props._add(_sheath, Props._box(0.034, 0.02, 0.056), Props._mat(Color(0.2, 0.15, 0.09), 0.9), Vector3(0, -0.06, 0))


## Frames a second on the right cuff, so a playtest can report how it runs.
func _build_gauge() -> void:
	var l := Label3D.new()
	l.pixel_size = 0.0005
	l.font_size = 48
	l.modulate = Color(0.75, 0.85, 0.45)
	l.outline_size = 0
	l.position = Vector3(0.062, 0.11, 0)
	l.rotation = Vector3(0, PI / 2, PI / 2)
	hands[1].add_child(l)
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	t.ignore_time_scale = true
	t.timeout.connect(func() -> void: l.text = "%d fps" % Engine.get_frames_per_second())
	add_child(t)


func give(new_knife: Knife, new_pack: Backpack) -> void:
	knife = new_knife
	pack = new_pack
	_sheathe()
	wear(pack)


func _physics_process(dt: float) -> void:
	if tracked:
		_read_controllers(dt)
	_follow_head()
	_place_worn()
	for h in hands:
		h.step(dt)
	_check_clap()
	_feel(dt)


func _read_controllers(dt: float) -> void:
	for h in hands:
		var c := h.controller
		if c.get_has_tracking_data():
			h.global_transform = c.global_transform.orthonormalized()
		h.visible = c.get_has_tracking_data()
		h.grip = c.get_float("grip")
		h.trigger = c.get_float("trigger")
	var left := hands[0].controller
	var right := hands[1].controller
	var stick := left.get_vector2("primary")
	var look := camera.global_basis
	var ahead := Vector3(-look.z.x, 0, -look.z.z).normalized()
	var side := Vector3(look.x.x, 0, look.x.z).normalized()
	velocity = Vector3.ZERO if stick.length() < 0.15 or _down or rooted else (ahead * stick.y + side * stick.x) * WALK * pace
	if Game.is_slow:
		velocity *= 2.0
	velocity.y = 0.0 if is_on_floor() else _falling - 9.8 * dt
	_falling = velocity.y
	move_and_slide()
	var turn := right.get_vector2("primary").x
	if absf(turn) > 0.7 and not _turned:
		_turned = true
		var pivot := camera.global_position
		origin.global_position = pivot + (origin.global_position - pivot).rotated(Vector3.UP, -signf(turn) * TURN)
		origin.rotate_y(-signf(turn) * TURN)
	elif absf(turn) < 0.4:
		_turned = false
	var flip := right.is_button_pressed("ax_button") or left.is_button_pressed("ax_button")
	if flip and not _flipped:
		for h in hands:
			if h.item:
				h.item.flip()
	_flipped = flip
	var slow := right.is_button_pressed("by_button") or left.is_button_pressed("by_button")
	if slow and not _slowed:
		Game.set_slow(not Game.is_slow)
	_slowed = slow


## The body stays under the head, so leaning and real steps both work.
func _follow_head() -> void:
	var off := camera.global_position - global_position
	off.y = 0.0
	if off.length() > 0.01:
		var before := global_position
		move_and_collide(off)
		origin.global_position -= global_position - before


func _ahead() -> Vector3:
	var f := -camera.global_basis.z
	if absf(f.y) > 0.8:
		f = camera.global_basis.y * -signf(f.y) * -1.0 if f.y < 0.0 else -camera.global_basis.y
	return Vector3(f.x, 0, f.z).normalized()


func _body() -> Transform3D:
	var z := -_ahead()
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), camera.global_position)


func mouth_position() -> Vector3:
	return camera.global_transform * Vector3(0, -0.09, -0.09)


func back_position() -> Vector3:
	return _body() * Vector3(0, -0.22, 0.24)


func hip_position() -> Vector3:
	var b := _body()
	var at := b * Vector3(0.21, 0, 0.0)
	at.y = camera.global_position.y * 0.56
	return at


func _place_worn() -> void:
	var b := _body()
	if pack and pack.worn:
		pack.global_transform = Transform3D(b.basis, back_position() + Vector3(0, -0.14, 0))
	_sheath.global_transform = Transform3D(b.basis, hip_position())
	if knife and knife.has_meta("sheathed"):
		knife.global_transform = Transform3D(b.basis * Basis(Vector3.RIGHT, -PI / 2), hip_position())


func _sheathe() -> void:
	knife.held_by = null
	knife.freeze = true
	knife.set_meta("sheathed", true)


func wear(p: Backpack) -> void:
	p.held_by = null
	p.freeze = true
	p.worn = true
	p.open = 0.0
	p.collision_layer = 0
	p.collision_mask = 0


## Reaching over a shoulder takes the pack off. Reaching to the hip draws the knife.
func try_reach_back(hand: Hand) -> bool:
	if pack and pack.worn:
		var local := _body().affine_inverse() * hand.global_position
		if local.z > 0.02 and local.y > -0.35 and absf(local.x) < 0.35:
			pack.worn = false
			pack.collision_layer = 2
			pack.collision_mask = 3
			pack.hang_next = true
			hand.take(pack)
			Sfx.play(&"item_grab", hand.global_position)
			return true
	if knife and knife.has_meta("sheathed") and hand.global_position.distance_to(hip_position()) < 0.17:
		knife.remove_meta("sheathed")
		hand.take(knife)
		Sfx.play(&"item_grab", hand.global_position)
		return true
	return false


func try_put_away(hand: Hand, item: Item) -> bool:
	if item == pack:
		var local := _body().affine_inverse() * hand.global_position
		if local.z > 0.02 and local.y > -0.4:
			wear(pack)
			Sfx.play(&"item_stow", hand.global_position)
			return true
		if pack.global_basis.y.y > 0.3:
			# Set down level, so it stands instead of toppling.
			var z := pack.global_basis.z
			z.y = 0.0
			z = z.normalized()
			pack.global_basis = Basis(Vector3.UP.cross(z), Vector3.UP, z)
			pack.released(Vector3.ZERO, Vector3.ZERO)
			return true
	if item == knife and hand.global_position.distance_to(hip_position()) < 0.2:
		_sheathe()
		Sfx.play(&"item_stow", hand.global_position)
		return true
	return false


## Two open hands meeting. How fast decides between a tap, a clap and a crack.
func _check_clap() -> void:
	var a := hands[0]
	var b := hands[1]
	var gap := a.global_position.distance_to(b.global_position)
	if gap > 0.16:
		_clap_ready = true
	if not _clap_ready or gap > 0.11 or a.item or b.item or a.is_fist() or b.is_fist():
		return
	_clap_ready = false
	var speed := (a.velocity - b.velocity).length()
	if speed < 0.5:
		return
	var at := (a.global_position + b.global_position) * 0.5
	Sfx.play(&"high_five" if speed > 5.0 else &"clap", at, -12.0 if speed < 1.5 else 2.0)
	for h in hands:
		h.buzz(clampf(speed / 6.0, 0.2, 1.0), 0.06)
	clapped.emit(at, speed)
	if speed >= 1.5:
		Game.noise(at, 15.0)


func light_on(at: Vector3) -> float:
	var most := 0.0
	for f: Node in get_tree().get_nodes_in_group("items"):
		if f is Flashlight and f.pack == null:
			most = maxf(most, f.lights(at))
	return most


func hurt(amount: float, from: Vector3) -> void:
	if _down:
		return
	# The pack held out in front takes the bite for you.
	for h in hands:
		if h.item == pack and pack:
			var guard := (pack.global_position - camera.global_position) * Vector3(1, 0, 1)
			var bite := (from - camera.global_position) * Vector3(1, 0, 1)
			if guard.normalized().dot(bite.normalized()) > 0.6:
				h.buzz(1.0, 0.15)
				Sfx.play(&"punch", pack.global_position, -3.0)
				return
	health -= amount
	was_hurt.emit(amount)
	_hurt = 1.0
	_since_hurt = 0.0
	for h in hands:
		h.buzz(1.0, 0.18)
	Sfx.play(&"punch", camera.global_position.lerp(from, 0.3))
	if health <= 0.0:
		_down = true
		Game.set_slow(false)
		fell.emit()


## Puts the player somewhere, facing the way the marker's -Z points.
func place(at: Transform3D) -> void:
	global_transform = Transform3D(Basis.IDENTITY, at.origin)
	var ahead := -at.basis.z
	origin.rotation.y = atan2(-ahead.x, -ahead.z) - camera.rotation.y
	origin.position = Vector3.ZERO
	var off := camera.global_position - global_position
	origin.global_position -= Vector3(off.x, 0, off.z)
	_falling = 0.0


## Fades the view. 0 clear, 1 black.
func fade(to: float) -> void:
	_fade = to


func tire(amount: float) -> void:
	stamina = maxf(0.0, stamina - amount)


## How hard you can pull right now.
func power() -> float:
	return strength * lerpf(0.55, 1.0, smoothstep(0.0, 0.4, stamina))


func revive() -> void:
	health = 100.0
	stamina = 1.0
	_down = false
	_black = 1.0


func _feel(dt: float) -> void:
	_since_hurt += dt
	var effort := 0.0
	for h in hands:
		effort += maxf(0.0, h.velocity.length() - 2.5)
	tire(effort * dt * 0.035)
	if effort == 0.0:
		stamina = minf(1.0, stamina + dt * (0.14 if velocity.length() < 0.2 else 0.06))
	if _since_hurt > 6.0 and not _down:
		health = minf(100.0, health + dt * 6.0)
	_hurt = move_toward(_hurt, (1.0 - health / 100.0) * 0.75, dt * 1.4)
	_black = move_toward(_black, 1.0 if _down else _fade, dt * 0.8)
	_vignette.set_shader_parameter("hurt", _hurt)
	_slow_tint = move_toward(_slow_tint, 1.0 if Game.is_slow else 0.0, dt / Engine.time_scale * 4.0)
	_vignette.set_shader_parameter("slow", _slow_tint)
	_vignette.set_shader_parameter("black", _black)
	# Your heart gets louder as something closes in behind you.
	_beat -= dt
	if _beat <= 0.0:
		var near := 0.0
		for z: Enemy in get_tree().get_nodes_in_group("enemies"):
			if z.is_calm():
				continue
			var to := z.global_position - global_position
			if to.normalized().dot(_ahead()) < 0.2:
				near = maxf(near, 1.0 - to.length() / 5.0)
		_beat = lerpf(1.1, 0.45, near)
		if near > 0.05:
			Sfx.play(&"heartbeat", camera.global_position, lerpf(-14.0, 2.0, near), 0.0)
