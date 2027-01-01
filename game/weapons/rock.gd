extends Melee
## Fits the palm. Hit with it or throw it, and where it lands they come to look.

var _flying := false


func _ready() -> void:
	build("rock", "Rock", 0.7)
	for t in rolls(Basis.IDENTITY, 4):
		add_grip(&"palm", Vector3.ZERO, Vector3.ZERO, [t, t * Basis(Vector3.UP, PI), t * Basis(Vector3.RIGHT, PI / 2)], 0.045)
	hit_noise = 6.0
	heaviness = 1.0
	head_radius = 0.055
	wall_sound = &"blunt_hit"
	npc_damage = 15.0
	contact_monitor = true
	max_contacts_reported = 1
	body_entered.connect(_landed)


func released(velocity: Vector3, spin: Vector3) -> void:
	super.released(velocity, spin)
	_flying = velocity.length() > 2.5


func _landed(_body: Node) -> void:
	if linear_velocity.length() > 1.5 or _flying:
		Sfx.play(&"blunt_hit", global_position, -6.0)
		Game.noise(global_position, 12.0)
	_flying = false


func _physics_process(dt: float) -> void:
	var was := global_position
	super._physics_process(dt)
	if _flying and held_by == null:
		for e: Enemy in enemies():
			if e.blunt(get_instance_id(), was - linear_velocity * dt, was, 0.06, 1.3, false, dt) > 0.0:
				landed(was, linear_velocity.length(), e)
				linear_velocity *= 0.25
				_flying = false
				return
