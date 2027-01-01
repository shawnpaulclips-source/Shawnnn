class_name WLTurned
extends Zombie
## The dead of this place. Until something wakes them they keep doing what they
## did when they were alive.

## &"" stands bent over. Others: sit, salute, type, mop, phone, face_wall, lie.
var job: StringName = &""
## Sleeps through the player coming close. Only wake() or a wound rouses it.
var dormant := false
var tint := Color.WHITE
var _base := Vector3.ZERO


func _ready() -> void:
	super._ready()
	_base = global_position
	if tint != Color.WHITE:
		dye(tint)


## Burnt, pale or green, without touching anyone else's material.
func dye(color: Color) -> void:
	for m: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if m.material_override is ShaderMaterial:
			_dye(m.material_override, color)
		for s in m.get_surface_override_material_count():
			if m.get_surface_override_material(s) is ShaderMaterial:
				_dye(m.get_surface_override_material(s), color)


func _dye(mat: ShaderMaterial, color: Color) -> void:
	if mat.get_shader_parameter("is_meat"):
		return
	mat.set_shader_parameter("skin_a", Color(0.30, 0.33, 0.24) * color)
	mat.set_shader_parameter("skin_b", Color(0.17, 0.12, 0.11) * color)
	mat.set_shader_parameter("corrosion", 0.25 + 0.6 * randf())
	# Used once the richer body shader is in place.
	mat.set_shader_parameter("burn", 1.0 if color.get_luminance() < 0.4 else 0.0)


func wake() -> void:
	dormant = false
	super.wake()


func hear(at: Vector3) -> void:
	if not dormant:
		super.hear(at)


func _think(dt: float) -> void:
	if mode == Mode.WAITING and dormant:
		if not wounds.cut.is_empty() or not wounds.tear.is_empty() or wounds.skull > 0.0:
			wake()
		return
	if mode == Mode.WAITING and job == &"mop":
		# Back and forth across the same clean floor.
		var t := Time.get_ticks_msec() * 0.00025
		global_position = _base + Vector3(sin(t * TAU) * 0.9, 0, 0)
	super._think(dt)


func _animate_stand() -> void:
	if mode != Mode.WAITING or job == &"":
		super._animate_stand()
		return
	var t := Time.get_ticks_msec() * 0.001
	var rest := model.rest
	var hips := Vector3(0, rest[&"Hips"].y - 0.05, 0)
	var lean := Basis(Vector3.RIGHT, 0.12 + sin(t * 0.7) * 0.02)
	var nod := 0.2
	var feet := 0.03
	match job:
		&"sit", &"type":
			hips = Vector3(0, 0.56, 0)
			lean = Basis(Vector3.RIGHT, 0.10 if job == &"sit" else 0.24)
			feet = 0.42
		&"mop":
			lean = Basis(Vector3.RIGHT, 0.34)
		&"face_wall":
			lean = Basis(Vector3.RIGHT, 0.05)
	_torso_targets(hips, lean, nod)
	for side in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		var ankle := Vector3(0.12 * s, rest[StringName(side + "Foot")].y, feet * (1.0 if job in [&"sit", &"type"] else s))
		_leg_targets(side, hips + lean * (rest[StringName(side + "UpperLeg")] - rest[&"Hips"]), ankle)
		var shoulder: Vector3 = hips + lean * (rest[StringName(side + "UpperArm")] - rest[&"Hips"])
		var hand := shoulder + Vector3(0.05 * s, -0.5, 0.08)
		var pole := Vector3(0.5 * s, -1.0, -0.3)
		match job:
			&"sit":
				hand = shoulder + Vector3(-0.02 * s, -0.42, 0.34)
			&"type":
				hand = shoulder + Vector3(-0.06 * s, -0.36 + absf(sin(t * 7.0 + s)) * 0.03, 0.4)
			&"mop":
				hand = shoulder + Vector3(sin(t * 1.6) * 0.15 - 0.1 * s, -0.32 + 0.08 * s, 0.34)
			&"salute":
				if s < 0.0:
					var up := smoothstep(0.0, 0.25, sin(t * 0.5))
					hand = shoulder + Vector3(0.05, -0.5, 0.08).lerp(Vector3(0.10, 0.2, 0.13), up)
					pole = Vector3(-1.0, -0.1, 0.1)
			&"phone":
				if s > 0.0:
					hand = shoulder + Vector3(0.0, -0.2, 0.34)
			&"face_wall":
				hand = shoulder + Vector3(0.0, 0.05 + sin(t * 0.8 + s) * 0.08, 0.36)
		_arm_targets(side, shoulder, hand, pole)
