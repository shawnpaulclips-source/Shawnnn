class_name Visor
extends MeshInstance3D
## The lens of a gas mask. Add it under the player's camera while the mask is on.
## Breath fogs it, and a hand drawn across the face wipes it.

const WIPES := 8
const LENS := Vector2(0.20, 0.15)
const REFOG_SECONDS := 25.0

## Breaths a minute. Raise it after running or a fight.
var breaths := 16.0
var fogged := 0.0
var _mat: ShaderMaterial
var _phase := 0.0
var _from: PackedVector2Array = []
var _to: PackedVector2Array = []
var _clear: PackedFloat32Array = []
var _touch: Dictionary[int, int] = {}
var _next := 0
var _spatter := 0.0


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = LENS
	mesh = quad
	position = Vector3(0, -0.008, -0.07)
	extra_cull_margin = 100.0
	_mat = GoreLook.make(&"visor")
	_mat.render_priority = 90
	material_override = _mat
	_from.resize(WIPES)
	_to.resize(WIPES)
	_clear.resize(WIPES)


## Blood on the lens, 0..1. Wiping takes it off.
func splash(how_much: float) -> void:
	_spatter = clampf(_spatter + how_much, 0.0, 1.0)


func _process(dt: float) -> void:
	_phase += dt * breaths / 60.0
	var out := maxf(sin(_phase * TAU), 0.0)
	fogged = clampf(fogged + dt * (out * 0.10 - 0.022), 0.0, 1.0)
	for i in WIPES:
		_clear[i] = maxf(_clear[i] - dt / REFOG_SECONDS, 0.0)
	if is_inside_tree():
		var n := 0
		for hand: Node3D in get_tree().get_nodes_in_group("player_hand"):
			_wipe(n, hand.global_position)
			n += 1
	var lines := PackedVector4Array()
	for i in WIPES:
		lines.append(Vector4(_from[i].x, _from[i].y, _to[i].x, _to[i].y))
	_mat.set_shader_parameter("wipe", lines)
	_mat.set_shader_parameter("wiped", _clear)
	_mat.set_shader_parameter("breath", clampf(fogged + out * 0.18, 0.0, 1.0))
	_mat.set_shader_parameter("spatter", _spatter)


func _wipe(id: int, at: Vector3) -> void:
	var p := to_local(at)
	# The palm reaches the mask well before its centre touches the glass.
	if absf(p.z) > 0.12 or absf(p.x) > LENS.x * 0.7 or absf(p.y) > LENS.y * 0.9:
		_touch.erase(id)
		return
	var uv := Vector2(p.x / LENS.x + 0.5, 0.5 - p.y / LENS.y)
	if not _touch.has(id):
		_touch[id] = _next
		_from[_next] = uv
		_next = (_next + 1) % WIPES
	var slot := _touch[id]
	_spatter = maxf(_spatter - _to[slot].distance_to(uv) * 0.5 if _clear[slot] > 0.0 else _spatter, 0.0)
	_to[slot] = uv
	_clear[slot] = 1.0
	# Long strokes bend, so start a new segment every half lens.
	if _from[slot].distance_to(uv) > 0.5:
		_touch[id] = _next
		_from[_next] = uv
		_next = (_next + 1) % WIPES
