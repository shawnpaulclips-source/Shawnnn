class_name Magazine
extends Weapon
## A detachable magazine. Feed it loose rounds, push it into its gun, and read how
## many are left on its side.

var kind: StringName
var caliber: StringName
var capacity := 0
var rounds := 0
var in_gun: Weapon

var _label: Label3D


func setup(file: String, name_shown: String, fits: StringName, takes: StringName, holds: int) -> void:
	kind = fits
	caliber = takes
	capacity = holds
	rounds = holds
	build(file, name_shown, 0.3)
	_label = Label3D.new()
	_label.pixel_size = 0.0004
	_label.font_size = 40
	_label.outline_size = 6
	_label.modulate = Color(0.86, 0.82, 0.66)
	_label.position = Vector3(size.x * 0.5 + 0.001, 0, 0)
	_label.rotation.y = PI / 2
	add_child(_label)
	add_to_group("magazines")
	# Top of the magazine points out of the thumb side, either way round.
	var up := Basis(Vector3.RIGHT, -PI / 2)
	add_grip(&"palm", Vector3.ZERO, Vector3(0, -size.y * 0.25, 0), [up, up * Basis(Vector3.UP, PI)], 0.018)
	refresh()


func refresh() -> void:
	_label.text = "%d/%d" % [rounds, capacity]
	_label.visible = in_gun == null
	if parts.has(&"Rounds"):
		parts[&"Rounds"].visible = rounds > 0


func add_round() -> bool:
	if rounds >= capacity:
		return false
	rounds += 1
	refresh()
	Sfx.play(&"round_in", global_position, -8.0)
	return true


func take_round() -> bool:
	if rounds <= 0:
		return false
	rounds -= 1
	refresh()
	return true


func _physics_process(dt: float) -> void:
	if in_gun:
		return
	super._physics_process(dt)
	if held_by and rounds < capacity:
		var top := global_transform * Vector3(0, size.y * 0.5, 0)
		var a := Ammo.offered(self, caliber, top)
		if a and add_round():
			a.take_out(1)
			buzz(0.3, 0.03)


func strike(_hand: Hand, _dt: float) -> bool:
	return true
