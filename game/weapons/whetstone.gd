extends Weapon
## Draw a blade along it to bring the edge back.

var _last := Vector3.INF
var _ring := 0.0


func _ready() -> void:
	build("whetstone", "Whetstone", 0.4)
	grip_kind = &"palm"
	grip_radius = 0.027


func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	_ring -= dt
	var o := other_hand()
	if o == null or o.item == null or not o.item.has_method("hone") or not o.item.has_blade():
		_last = Vector3.INF
		return
	var near := Geometry3D.get_closest_point_to_segment(global_position, o.item.to_global(o.item.blade_base), o.item.to_global(o.item.blade_tip))
	if gap(near) > 0.025:
		_last = Vector3.INF
		return
	var here := o.item.to_local(global_position)
	if _last != Vector3.INF:
		var stroke := here.distance_to(_last)
		if stroke > 0.0005:
			o.item.call("hone", stroke * 0.5)
			o.buzz(0.15, 0.02)
			if _ring <= 0.0:
				_ring = 0.45
				Sfx.play(&"sharpen", near, -6.0)
	_last = here


func strike(_hand: Hand, _dt: float) -> bool:
	return true
