class_name WLCan
extends Item
## A tin whose label burned off. Shake it to guess. The trigger pulls the tab,
## and an open one leaks over everything else in the bag.

var kind: int
var is_open := false
var _lid: MeshInstance3D
var _was := Vector3.ZERO
var _shaken := 0.0
var _leak := 0.0


func _init() -> void:
	super._init()
	kind = randi() % WLItems.CAN_KINDS.size()
	title = "Burnt can"
	size = Vector3(0.08, 0.11, 0.08)
	mass = 0.45
	box(size)
	var tin := Props._mat(Color(0.3, 0.26, 0.23), 0.45, 0.7)
	var c := Props._can(0.039, 0.1)
	c.cap_top = false
	tin.cull_mode = BaseMaterial3D.CULL_DISABLED
	Props._add(self, c, tin, Vector3.ZERO)
	Props._add(self, Props._can(0.0395, 0.045), Props._mat(Color(0.05, 0.045, 0.04), 1.0), Vector3(0, -0.005, 0))
	var fill: Color = [Color(0.35, 0.1, 0.04), Color(0.85, 0.45, 0.1), Color(0.3, 0.17, 0.1), Color(0.3, 0.3, 0.32), Color(0.5, 0.26, 0.08)][kind]
	Props._add(self, Props._can(0.037, 0.005), Props._mat(fill, 0.2), Vector3(0, 0.036, 0))
	_lid = Props._add(self, Props._can(0.039, 0.003), Props._mat(Color(0.55, 0.54, 0.5), 0.3, 0.9), Vector3(0, 0.05, 0))


func use() -> void:
	if is_open:
		return
	is_open = true
	_lid.position = Vector3(0, 0.07, -0.035)
	_lid.rotation.x = 1.2
	Sfx.play(&"can_open", global_position)
	Game.noise(global_position, 3.0)
	title = WLItems.CAN_KINDS[kind][0]
	var k: Array = WLItems.CAN_KINDS[kind]
	if k[1] > 0.0:
		WLItems.food(self, "meat" if title == "Dog food" else "ration", {"hunger": k[1], "thirst": k[2], "time": 4.0})


func _physics_process(dt: float) -> void:
	if held_by and not is_open:
		var v := (global_position - _was) / dt
		_shaken += maxf(0.0, v.length() - 1.2) * dt
		if _shaken > 0.16:
			_shaken = 0.0
			var heavy: float = WLItems.CAN_KINDS[kind][3]
			Sfx.play(&"can_rattle" if kind == 3 else &"can_slosh", global_position, -8.0 if heavy < 1.0 else -2.0)
	_was = global_position
	if pack and is_open:
		_leak += dt
		if _leak > 8.0:
			_leak = 0.0
			for i in pack.contents:
				if i.title == "Bandage":
					soak(i)


static func soak(i: Item) -> void:
	i.title = "Soaked bandage"
	for m: Node in i.get_children():
		if m is MeshInstance3D and m.material_override is StandardMaterial3D:
			m.material_override.albedo_color = m.material_override.albedo_color.lerp(Color(0.28, 0.13, 0.05), 0.75)
