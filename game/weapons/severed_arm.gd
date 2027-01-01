extends Melee
## A floppy club. The hand can still grab: squeeze the trigger near someone.

var _bend := Vector2.ZERO
var _swing := Vector2.ZERO
var _hand: Anchor


func _ready() -> void:
	build("severed_arm", "Severed arm", 3.0)
	set_handle(0.0, 0.06, 0.026)
	hit_noise = 4.0
	heaviness = 1.1
	head_radius = 0.06
	wall_sound = &"limb_drop"
	add_to_group("food")
	set_meta("food_kind", "meat")


func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	# The upper half hangs from the elbow and lags behind every swing.
	var down := global_basis.inverse() * Vector3.DOWN
	var lag := Vector3.ZERO
	if held_by is Hand:
		lag = global_basis.inverse() * held_by.velocity * 0.25
	var want := Vector2(clampf(down.y - lag.y, -1.3, 1.3), clampf(-down.x + lag.x, -1.3, 1.3))
	_swing += ((want - _bend) * 90.0 - _swing * 7.0) * dt
	_bend += _swing * dt
	set_part(&"Upper", Vector3.ZERO, Basis.from_euler(Vector3(_bend.x, _bend.y, 0)))
	if _hand and (not is_instance_valid(_hand.gripping) or not held_by is Hand or held_by.trigger < 0.4):
		_hand.queue_free()
		_hand = null


func use() -> void:
	if _hand:
		return
	_hand = Anchor.new()
	add_child(_hand)
	_hand.position = mark(&"Hand")
	for e: Enemy in enemies():
		if _hand.hold_on(e):
			buzz(0.6, 0.1)
			return
	_hand.queue_free()
	_hand = null
