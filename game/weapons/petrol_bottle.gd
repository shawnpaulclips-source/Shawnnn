extends Weapon
## Trigger lights the rag. Throw it: where it breaks, the fire stays.

var lit := false
var _flame: CPUParticles3D
var _light: OmniLight3D
var _thrown := false


func _ready() -> void:
	build("petrol_bottle", "Petrol bottle", 0.9)
	set_handle_grip()
	hit_noise = 5.0
	contact_monitor = true
	max_contacts_reported = 1
	body_entered.connect(func(_b: Node) -> void:
		if _thrown:
			shatter())


func set_handle_grip() -> void:
	var neck := Vector3(0, 0, -size.z * 0.18)
	var belly := Vector3(0, 0, size.z * 0.2)
	add_grip(&"handle", neck, neck, rolls(Basis.IDENTITY, 2), 0.017)
	add_grip(&"handle", neck, neck, rolls(Basis(Vector3.UP, PI), 2), 0.017)
	add_grip(&"handle", belly, belly, rolls(Basis.IDENTITY, 2), 0.035)


func use() -> void:
	if lit:
		return
	lit = true
	Sfx.play(&"lighter", global_position)
	_flame = GunFx.me().puff(Color(1.0, 0.55, 0.15, 0.8), 14, 0.4, 0.05)
	_flame.reparent(self)
	_flame.position = mark(&"Wick")
	_flame.one_shot = false
	_flame.explosiveness = 0.0
	_flame.direction = Vector3.UP
	_flame.emitting = true
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.55, 0.2)
	_light.omni_range = 3.0
	_light.position = mark(&"Wick")
	add_child(_light)


func released(velocity: Vector3, spin: Vector3) -> void:
	super.released(velocity, spin)
	_thrown = held_by == null and velocity.length() > 2.5


func throw_at(target: Vector3, with_speed: float) -> void:
	super.throw_at(target, with_speed)
	_thrown = true


func _physics_process(dt: float) -> void:
	var was := global_position
	super._physics_process(dt)
	if _thrown:
		for e: Enemy in enemies():
			if e.blunt(get_instance_id(), was - linear_velocity * dt, was, 0.06, 0.8, false, dt) > 0.0:
				if lit:
					Fire.ignite(e, 12.0)
				shatter()
				return


func landed(where: Vector3, hit_speed: float, enemy: Enemy) -> void:
	super.landed(where, hit_speed, enemy)
	if hit_speed > 3.0:
		if lit:
			Fire.ignite(enemy, 12.0)
		shatter()


func shatter() -> void:
	if is_queued_for_deletion():
		return
	_thrown = false
	var here := global_position
	Sfx.play(&"glass_break", here)
	Game.noise(here, 25.0)
	if lit:
		var floor_at := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(here + Vector3.UP * 0.1, here + Vector3.DOWN * 3.0, 1))
		Fire.pool(floor_at.position if not floor_at.is_empty() else here, 1.2, 18.0)
	if held_by is Hand:
		held_by.item = null
	queue_free()
