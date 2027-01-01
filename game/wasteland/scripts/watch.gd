class_name WLWatch
extends Node3D
## The only readout in the game: five bars, a clock and where you are headed.
## It lights up when you turn your wrist to look at it.

const BARS: Array[Array] = [
	["FOOD", Color(0.95, 0.6, 0.15)], ["WATER", Color(0.3, 0.7, 0.95)], ["BREATH", Color(0.75, 0.8, 0.55)],
	["BLOOD", Color(0.9, 0.12, 0.08)], ["RADS", Color(0.65, 0.95, 0.1)]]
const LONG := 0.036

var survival: WLSurvival
var _bars: Array[MeshInstance3D] = []
var _mats: Array[StandardMaterial3D] = []
var _screen: Node3D
var _clock: Label3D
var _goal: Label3D
var _since := 0.0


func _ready() -> void:
	# The wrist node sits inside the forearm. Straps wrap it and the face sits outward.
	Props._add(self, Props._can(0.041, 0.024, 0.039), Props._mat(Color(0.09, 0.09, 0.07), 0.9), Vector3.ZERO)
	var face := Node3D.new()
	face.position = Vector3(-0.046, 0.0, 0.0)
	# Reads upright when the forearm lies across your chest.
	face.basis = Basis(Vector3.UP, Vector3.FORWARD, Vector3.LEFT)
	add_child(face)
	Props._add(face, Props._box(0.064, 0.056, 0.012), Props._mat(Color(0.13, 0.135, 0.11), 0.5, 0.4), Vector3(0, 0, -0.004))
	Props._add(face, Props._box(0.058, 0.050, 0.002), Props._mat(Color(0.012, 0.018, 0.012), 0.1), Vector3(0, 0, 0.0025))
	_screen = Node3D.new()
	_screen.position.z = 0.0042
	face.add_child(_screen)
	for k in BARS.size():
		var y := 0.0125 - k * 0.0066
		_text(BARS[k][0], Vector3(-0.0275, y, 0), 15, BARS[k][1], HORIZONTAL_ALIGNMENT_LEFT)
		var m := Props._mat(BARS[k][1])
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mats.append(m)
		_bars.append(Props._add(_screen, Props._box(LONG, 0.0034, 0.0005), m, Vector3(0.009, y, 0)))
	_clock = _text("", Vector3(0.0275, 0.0205, 0), 18, Color(0.75, 0.85, 0.6), HORIZONTAL_ALIGNMENT_RIGHT)
	_goal = _text("", Vector3(-0.0275, -0.0212, 0), 14, Color(0.75, 0.85, 0.6), HORIZONTAL_ALIGNMENT_LEFT)
	_text("USAF-9", Vector3(-0.0275, 0.0205, 0), 12, Color(0.4, 0.46, 0.34), HORIZONTAL_ALIGNMENT_LEFT)


func _text(words: String, at: Vector3, points: int, color: Color, align: HorizontalAlignment) -> Label3D:
	var l := Label3D.new()
	l.text = words
	l.font_size = points * 4
	l.pixel_size = 0.00006
	l.outline_size = 0
	l.modulate = color
	l.shaded = false
	l.double_sided = false
	l.horizontal_alignment = align
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	l.position = at
	_screen.add_child(l)
	return l


func _process(dt: float) -> void:
	var eye := survival.player.camera.global_position
	var to := eye - _screen.global_position
	var seen := to.length() < 0.75 and _screen.global_basis.z.normalized().dot(to.normalized()) > 0.35
	_screen.visible = seen
	_since += dt
	if not seen or _since < 0.2:
		return
	_since = 0.0
	var values := [survival.hunger, survival.thirst, survival.player.stamina * 100.0, survival.blood, survival.radiation]
	for k in _bars.size():
		var v := clampf(values[k] / 100.0, 0.01, 1.0)
		_bars[k].scale.x = v
		_bars[k].position.x = 0.009 - LONG * 0.5 * (1.0 - v)
		var bad: bool = v > 0.6 if k == 4 else v < 0.25
		var c: Color = BARS[k][1]
		_mats[k].albedo_color = Color(1, 1, 1) if bad and fmod(Time.get_ticks_msec() * 0.001, 0.6) < 0.3 else c
	var minutes := 17 * 60 + 42 + int(Time.get_ticks_msec() / 10000.0)
	_clock.text = "%02d:%02d%s" % [(minutes / 60) % 24, minutes % 60, "  +" if survival.bleeding <= 0.0 else "  BLEED"]
	_goal.text = survival.objective if not survival.masked else "%s  F%d%%" % [survival.objective, roundi(survival.filter * 100.0)]
