extends Melee
## Can be thrown, and sticks where it lands.

var _flying := false
var _was := Transform3D.IDENTITY
var _into: Enemy
var _joint: StringName = &""
var _on_part := Transform3D.IDENTITY


func _ready() -> void:
	build("hatchet", "Hatchet", 0.9, &"hip")
	set_handle(0.05, 0.10, 0.015)
	hit_noise = 5.0
	lasts = 200
	chop_sound = &"axe_chop"
	sharpen_up(2.5)


func grabbed(hand: Node3D) -> void:
	_flying = false
	_into = null
	super.grabbed(hand)


func released(velocity: Vector3, spin: Vector3) -> void:
	super.released(velocity, spin)
	if held_by == null and not is_hung() and velocity.length() > 3.0:
		_flying = true
		_was = global_transform
		# Turns end over end, head first.
		angular_velocity = global_basis.x * -velocity.length() * 2.2


func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if _into:
		if not is_instance_valid(_into) or Spike.part_gone(_into, _joint):
			_into = null
			freeze = false
		else:
			global_transform = Spike.part_transform(_into, _joint) * _on_part
		return
	if not _flying:
		return
	var now := global_transform
	for e: Enemy in enemies():
		if cut(_was, now, dt, blade_base, blade_tip, bite) <= 0.0:
			break
		var p := Spike.part_near(e, now * blade_base.lerp(blade_tip, 0.5), 0.06)
		if p != &"":
			_stick()
			_into = e
			_joint = p
			_on_part = Spike.part_transform(e, p).affine_inverse() * now
			return
	var from := _was * blade_base.lerp(blade_tip, 0.5)
	var to := now * blade_base.lerp(blade_tip, 0.5)
	var wall := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to + (to - from).normalized() * 0.06, 1))
	if not wall.is_empty():
		_stick()
		Game.noise(wall.position, hit_noise)
	elif linear_velocity.length() < 1.5:
		_flying = false
	_was = now


func _stick() -> void:
	_flying = false
	freeze = true
	Sfx.play(&"axe_chop", global_position)
