extends Melee
## Hooks a jaw or ribcage and drags the body. Trigger lets go.

var _hook: Anchor


func _ready() -> void:
	build("meat_hook", "Meat hook", 0.6)
	# The bar lies in the fist and the hook comes out between the fingers.
	var fist := Basis(Vector3.RIGHT, -PI / 2)
	add_grip(&"handle", mark(&"Grip"), mark(&"Grip"), [fist, fist * Basis(Vector3.BACK, PI)], 0.016)
	turn = fist
	set_hold()
	hit_noise = 4.0
	sharpen_up(0.6)
	npc_damage = 16.0


func hit(was: Transform3D, now: Transform3D, dt: float) -> void:
	if _hook:
		if not is_instance_valid(_hook.gripping):
			unhook()
		else:
			buzz(0.15, 0.03)
		return
	var deep := cut(was, now, dt, blade_base, blade_tip, bite)
	var speed := (now * blade_tip).distance_to(was * blade_tip) / dt
	if deep <= 0.0 or speed < 0.8:
		return
	_hook = Anchor.new()
	add_child(_hook)
	_hook.position = mark(&"Hook")
	for e: Enemy in enemies():
		if _hook.hold_on(e):
			buzz(1.0, 0.12)
			Sfx.play(&"organ_squish", at(&"Hook"))
			return
	unhook()


func unhook() -> void:
	if _hook:
		_hook.queue_free()
		_hook = null


func use() -> void:
	unhook()


func released(velocity: Vector3, spin: Vector3) -> void:
	unhook()
	super.released(velocity, spin)
