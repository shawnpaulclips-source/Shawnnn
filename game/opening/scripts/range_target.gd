class_name RangeTarget
extends Enemy
## A steel silhouette that drops when shot and stands back up.

var hits := 0
var _fall := 0.0
var _down := 0.0
var _plate: Node3D


func _ready() -> void:
	super._ready()
	_plate = Node3D.new()
	add_child(_plate)
	var steel := SetKit.surface("steel", Color(0.9, 0.88, 0.8), 1.0, 0.6, 0.3)
	Props._add(_plate, Props._box(0.46, 0.85, 0.03), steel, Vector3(0, 1.0, 0))
	Props._add(_plate, Props._box(0.2, 0.28, 0.03), steel, Vector3(0, 1.57, 0))
	Props._add(_plate, Props._box(0.06, 0.6, 0.04), steel, Vector3(0, 0.3, 0))
	Props._add(_plate, Props._can(0.09, 0.034), Props._mat(Color(0.6, 0.06, 0.04)), Vector3(0, 1.1, 0), Vector3(PI / 2, 0, 0))


func is_calm() -> bool:
	return true


func head_position() -> Vector3:
	return global_position + Vector3(0, 1.57, 0)


func shot(from: Vector3, to: Vector3, _power: float) -> Vector3:
	if _down > 0.0:
		return Vector3.INF
	var into := global_transform.affine_inverse()
	var a := into * from
	var b := into * to
	if signf(a.z) == signf(b.z) or is_equal_approx(a.z, b.z):
		return Vector3.INF
	var p := a.lerp(b, a.z / (a.z - b.z))
	var body := absf(p.x) < 0.23 and p.y > 0.57 and p.y < 1.43
	var head := absf(p.x) < 0.1 and p.y >= 1.43 and p.y < 1.71
	if not (body or head):
		return Vector3.INF
	hits += 1
	_down = 2.5
	Sfx.play(&"gun_empty", global_transform * p, 8.0)
	return global_transform * p


func _physics_process(dt: float) -> void:
	_down = maxf(0.0, _down - dt)
	_fall = move_toward(_fall, 1.45 if _down > 0.0 else 0.0, dt * (9.0 if _down > 0.0 else 1.5))
	_plate.rotation.x = -_fall
