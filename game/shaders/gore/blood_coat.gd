class_name BloodCoat
extends Node
## Blood that builds up on a hand or weapon, runs, dries brown, and washes off.
## Use: `BloodCoat.on(knife).add(0.3)` on every hit. Costs nothing while clean.

const DRY_SECONDS := 70.0

var amount := 0.0
var dry := 0.0
## Where drips fall from, in the owner's space. Leave at INF for no drips.
var drip_from := Vector3.INF
var _mat: ShaderMaterial
var _meshes: Array[MeshInstance3D] = []
var _next_drip := 0.0


## Finds the coat already on `target`, or adds one.
static func on(target: Node3D) -> BloodCoat:
	for c in target.get_children():
		if c is BloodCoat:
			return c
	var coat := BloodCoat.new()
	target.add_child(coat)
	return coat


func _ready() -> void:
	_mat = GoreLook.make(&"coat")
	var target := get_parent()
	if target is MeshInstance3D:
		_meshes.append(target)
	for n in target.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(n)
	if target.get("blade_tip") is Vector3:
		# Blades drip off the handle end, along the groove.
		drip_from = target.blade_base
		_mat.set_shader_parameter("run_axis", (target.blade_base - target.blade_tip).normalized())
	set_process(false)


## how_much 0..1. Fresh blood also wets what had dried.
func add(how_much: float) -> void:
	dry *= 1.0 - clampf(how_much * 2.0, 0.0, 1.0)
	_set_amount(amount + how_much)


## Call while it is in water or being wiped. 1 cleans it completely.
func wash(how_much := 1.0) -> void:
	_set_amount(amount - how_much)


func _set_amount(to: float) -> void:
	amount = clampf(to, 0.0, 1.0)
	_mat.set_shader_parameter("amount", amount * 0.9)
	_mat.set_shader_parameter("dry", dry)
	for m in _meshes:
		if is_instance_valid(m):
			m.material_overlay = _mat if amount > 0.01 else null
	set_process(amount > 0.01)


func _process(dt: float) -> void:
	dry = minf(dry + dt / DRY_SECONDS, 1.0)
	_mat.set_shader_parameter("dry", dry)
	_next_drip -= dt
	if drip_from.is_finite() and _next_drip < 0.0 and dry < 0.25 and amount > 0.25:
		_next_drip = randf_range(0.5, 1.4) / amount
		var gore := get_node_or_null(^"/root/Gore")
		if gore:
			gore.drip((get_parent() as Node3D).to_global(drip_from))
