class_name BurntMan
extends Monster
## Charcoal, and still smoking. Water, or an end to it. He never raises a hand.

signal route_opened

## Somewhere the level wants him to walk and point once he has had water.
@export var route := Vector3.INF

var _smoke: CPUParticles3D
var _groan := 2.0


func _init() -> void:
	shape = &"burnt_man"
	stoop = 0.30
	shaky = 1.6
	gore_look = {"burn": 0.8, "ember": 1.0, "corrosion": 0.3, "ash": 0.3}
	lines_hurt = ["Yes... like that...", "Please... finish it..."]


func _ready() -> void:
	super._ready()
	var puff := QuadMesh.new()
	puff.size = Vector2(0.22, 0.22)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.gradient = Gradient.new()
	soft.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	soft.width = 64
	soft.height = 64
	mat.albedo_texture = soft
	puff.material = mat
	_smoke = CPUParticles3D.new()
	_smoke.mesh = puff
	_smoke.amount = 14
	_smoke.lifetime = 2.6
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_smoke.emission_box_extents = Vector3(0.2, 0.35, 0.12)
	_smoke.direction = Vector3.UP
	_smoke.spread = 14.0
	_smoke.gravity = Vector3(0, 0.12, 0)
	_smoke.initial_velocity_min = 0.15
	_smoke.initial_velocity_max = 0.35
	_smoke.scale_amount_min = 0.5
	_smoke.scale_amount_max = 1.5
	_smoke.color = Color(0.22, 0.21, 0.20, 0.20)
	add_child(_smoke)
	_smoke.position.y = 1.25


func on_meet(_bloody: bool) -> void:
	say("Water... please... water...")
	do(&"reach", 4.0)


func wants(item: Item) -> bool:
	return item.get_meta("food_kind", "") == "water"


func on_given(item: Item, _p: Player) -> void:
	item.queue_free()
	Sfx.play(&"drink", head_position())
	Sfx.play(&"gun_empty", head_position(), -18.0)
	_smoke.color = Color(0.75, 0.75, 0.75, 0.35)
	_smoke.initial_velocity_max = 0.9
	dress({"ember": 0.0})
	get_tree().create_timer(4.0).timeout.connect(func() -> void:
		if is_instance_valid(_smoke):
			_smoke.emitting = false)
	shaky = 0.3
	stoop = 0.14
	if mood == Mood.FRIEND:
		say("More... bless you...", 3.0)
		return
	set_mood(Mood.FRIEND)
	Game.flags[&"burnt_route"] = true
	say("Oh... oh, that is cold. I forgot cold.")
	say("There is a way through the fire. It knows me. Come.")
	walk_to = route
	route_opened.emit()


func on_calm(p: Player, dt: float) -> void:
	_groan -= dt
	if mood == Mood.FRIEND:
		if route != Vector3.INF and walk_to == Vector3.INF:
			point_at = route + Vector3(0, 1.2, 0)
			do(&"point", 0.5)
			if p.global_position.distance_to(global_position) < 4.0:
				say("Through there. Walk where I walked.", 20.0)
		return
	if _groan <= 0.0:
		_groan = randf_range(7.0, 11.0)
		Sfx.play(&"zombie_hurt", head_position(), -8.0)
		if say(["It is still burning. Inside.", "Water... or the knife. Either one.", "I can hear myself cook."].pick_random(), 12.0):
			do(&"reach" if randf() < 0.6 else &"clutch", 3.0)


## A raised knife is a kindness to him.
func on_threat(_p: Player) -> void:
	if mood != Mood.FRIEND:
		say("Yes. The head. Do it quick.", 9.0)
		do(&"pray", 1.0)


## He never fights back.
func on_hurt(_by: StringName) -> void:
	_hits += 1
	say(lines_hurt[mini(_hits - 1, 1)], 2.0)


func turn_on_you() -> void:
	pass


func grab(hand: Object, at: Vector3) -> bool:
	var held := super.grab(hand, at)
	if held and not Game.flags.get(&"burnt_route", false) and target is Player:
		target.hurt(4.0, at)
		Sfx.play(&"gun_empty", at, -10.0)
	return held


func _die() -> void:
	if mode == Mode.DEAD:
		return
	_smoke.emitting = false
	super._die()
	if mood != Mood.FRIEND:
		Game.flags[&"burnt_man"] = &"mercy"
