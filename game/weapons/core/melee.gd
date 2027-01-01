class_name Melee
extends Weapon
## Knives, axes, clubs and tools. Blades go through whatever they touch and never
## bounce. They wear: an edge goes dull and a stone brings it back, wood cracks.

## Extra passes of cutting for the same swing. An axe takes an arm in one.
var bite := 1.0
var head_radius := 0.05
## Full hits it survives. 0 lasts for ever.
var lasts := 0
var breaks := false
var broken := false
var wall_sound: StringName = &"metal_bar_hit"
var chop_sound: StringName = &""

var _in_flesh := false


## Call after build(). Lets it be held anywhere along `back` to `front` metres from
## the grip, either way up and either way round.
func set_handle(back: float, front: float, radius: float) -> void:
	var g := mark(&"Grip")
	var a := g + Vector3(0, 0, back)
	var b := g - Vector3(0, 0, front)
	add_grip(&"handle", a, b, rolls(Basis.IDENTITY, 2), radius)
	add_grip(&"handle", a, b, rolls(Basis(Vector3.UP, PI), 2), radius)
	npc_damage = clampf(9.0 + mass * 7.0, 9.0, 32.0)


## A or X. Short ones turn to an icepick grip, long ones roll to their other face.
func flip() -> void:
	turn = turn * Basis(Vector3.BACK if marks.has(&"Grip2") or marks.has(&"Hook") else Vector3.UP, PI)
	hold = Transform3D(turn, -(turn * held_point))
	_grip = hold
	_have_before = false
	follow()
	buzz(0.2, 0.03)


## Call after build(). Gives it an edge from its EdgeA to EdgeB marks.
func sharpen_up(passes: float) -> void:
	bite = passes
	blade_base = mark(&"EdgeA")
	blade_tip = mark(&"EdgeB")
	npc_cuts = true


func support_point(to: Vector3) -> Vector3:
	if not marks.has(&"Grip2"):
		return Vector3.INF
	var p := Geometry3D.get_closest_point_to_segment(to, mark(&"Grip") + Vector3(0, 0, 0.16), mark(&"Grip2") + Vector3(0, 0, -0.1))
	return p if p.distance_to(held_point) > 0.07 else Vector3.INF


func sharpness() -> float:
	return lerpf(0.35, 1.0, condition)


func hit(was: Transform3D, now: Transform3D, dt: float) -> void:
	if has_blade():
		var deep := cut(was, now, dt, blade_base, blade_tip, bite * sharpness())
		if deep > 0.0 and not _in_flesh:
			var speed := (now * blade_tip).distance_to(was * blade_tip) / dt
			Game.noise(now * blade_tip, hit_noise)
			if chop_sound != &"" and speed > 1.5:
				Sfx.play(chop_sound, now * blade_tip)
			wear_down()
		_in_flesh = deep > 0.0
		if not _in_flesh:
			knock_world(was * blade_tip, now * blade_tip, dt)
	if marks.has(&"Strike") and not has_blade():
		club(was, now, dt, mark(&"Strike"), head_radius)


func landed(where: Vector3, speed: float, enemy: Enemy) -> void:
	super.landed(where, speed, enemy)
	Sfx.play(&"blunt_hit", where, linear_to_db(clampf(speed / 5.0, 0.3, 1.2)))
	if speed > 2.5:
		wear_down()


func on_world(where: Vector3, _normal: Vector3, speed: float) -> void:
	Sfx.play(wall_sound, where, linear_to_db(clampf(speed / 6.0, 0.2, 1.0)))
	wear_down(0.5)


func wear_down(amount := 1.0) -> void:
	if lasts <= 0 or broken:
		return
	condition = maxf(0.0, condition - amount / lasts)
	worn()
	if condition < 0.01 and breaks:
		snap()


## Override to show damage.
func worn() -> void:
	pass


## A stroke on the whetstone.
func hone(amount: float) -> void:
	if has_blade() and not breaks:
		condition = minf(1.0, condition + amount)


## Breaks in half. The stub stays in your hand and is only good for hitting.
func snap() -> void:
	broken = true
	blade_base = Vector3.ZERO
	blade_tip = Vector3.ZERO
	bite = 0.0
	Sfx.play(&"bone_break", global_position)
	buzz(1.0, 0.2)
	title = "Broken " + title.to_lower()
	# Shorten it towards the grip.
	var grip := mark(&"Grip")
	model.position = Vector3(model.position.x, model.position.y, grip.z + (model.position.z - grip.z) * 0.45)
	model.scale.z = 0.45
	heaviness *= 0.4
	if marks.has(&"Strike"):
		marks[&"Strike"] = grip + (marks[&"Strike"] - grip) * 0.45
	else:
		marks[&"Strike"] = grip + Vector3(0, 0, -0.06)
