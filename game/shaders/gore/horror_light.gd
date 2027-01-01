class_name HorrorLight
extends Node
## Put this under any Light3D to make it misbehave. `bulb` can be the mesh that
## should glow along with it.

enum Mode {
	EMERGENCY, ## Red for one second in every three.
	FLICKER, ## A bad tube: mostly on, with stutters.
	DYING, ## A generator running down. Dark after `seconds`, then emits `went_dark`.
	FIRE, ## Restless orange.
	GEIGER, ## Sick green that throbs.
}

signal went_dark

@export var mode := Mode.FLICKER
@export var seconds := 6.0
@export var bulb: MeshInstance3D

var level := 1.0
var _energy := 1.0
var _clock := 0.0
var _hold := 0.0
var _glow: StandardMaterial3D
@onready var _light := get_parent() as Light3D


func _ready() -> void:
	if _light == null:
		push_warning("HorrorLight needs a Light3D as its parent")
		set_process(false)
		return
	_energy = _light.light_energy
	var tints := {Mode.EMERGENCY: Color(1.0, 0.05, 0.02), Mode.FIRE: Color(1.0, 0.45, 0.12), Mode.GEIGER: Color(0.5, 1.0, 0.2)}
	if tints.has(mode):
		_light.light_color = tints[mode]
	if bulb:
		_glow = StandardMaterial3D.new()
		_glow.albedo_color = Color(0.05, 0.05, 0.05)
		_glow.emission_enabled = true
		_glow.emission = _light.light_color
		bulb.material_override = _glow


func _process(dt: float) -> void:
	_clock += dt
	match mode:
		Mode.EMERGENCY:
			var t := fmod(_clock, 3.0)
			level = smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.88, 1.0, t))
		Mode.FLICKER:
			_hold -= dt
			if _hold < 0.0:
				var bad := randf() < 0.35
				level = randf_range(0.0, 0.5) if bad else randf_range(0.85, 1.0)
				_hold = randf_range(0.02, 0.09) if bad else randf_range(0.08, 1.6)
		Mode.DYING:
			var left := clampf(1.0 - _clock / seconds, 0.0, 1.0)
			# Surges get slower and weaker as it runs out of fuel.
			level = left * (0.65 + 0.35 * sin(_clock * (4.0 + 22.0 * left)))
			if left == 0.0:
				level = 0.0
				_apply()
				set_process(false)
				went_dark.emit()
				return
		Mode.FIRE:
			level = 0.75 + 0.18 * sin(_clock * 11.0) + 0.12 * sin(_clock * 17.3 + 1.0)
		Mode.GEIGER:
			level = 0.6 + 0.4 * sin(_clock * 1.6)
	_apply()


func _apply() -> void:
	_light.light_energy = _energy * level
	_light.visible = level > 0.01
	if _glow:
		_glow.emission_energy_multiplier = level * 2.0
