extends Weapon
## Petrol. Touch its spout to the chainsaw to fill it, or to a bottle to make a
## petrol bottle out of it.

var litres := 5.0
var _wait := 0.0


func _ready() -> void:
	build("fuel_can", "Fuel can", 4.0)
	add_grip(&"handle", mark(&"Grip"), mark(&"Grip"), [Basis.IDENTITY, Basis(Vector3.UP, PI)], 0.012)
	hit_noise = 7.0


func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	_wait -= dt
	var o := other_hand()
	if o == null or o.item == null or litres <= 0.0 or _wait > 0.0:
		return
	var spout := at(&"Spout")
	if o.item.has_method("refuel") and spout.distance_to(o.item.at(&"Fuel")) < 0.16:
		_wait = 0.25
		litres -= 0.1
		o.item.refuel(9.0)
		buzz(0.2, 0.05)
		Sfx.play(&"pour", spout, -8.0)
	elif o.item.title.to_lower().contains("bottle") and not o.item.has_method("shatter") and o.item.gap(spout) < 0.06:
		_wait = 1.0
		litres -= 0.5
		var was := o.item
		var made := Game.make("weapons/petrol_bottle") as Weapon
		world().add_child(made)
		made.global_transform = was.global_transform
		o.item = null
		was.held_by = null
		was.queue_free()
		o.take(made)
		Sfx.play(&"pour", spout, -4.0)
