class_name StewBowl
extends Item
## The Cook's special. Filling, in the sense that you will not want anything else.

signal eaten
signal spilled

var _left := 1.6
var _broth: MeshInstance3D
var _was_held := false
var _gone := false


func _init() -> void:
	super._init()
	title = "Bowl of something"
	add_to_group("food")
	set_meta("food_kind", "meat")
	size = Vector3(0.15, 0.07, 0.15)
	mass = 0.5
	var tin := Props._mat(Color(0.42, 0.42, 0.38), 0.4, 0.7)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.068
	rim.outer_radius = 0.076
	rim.rings = 20
	rim.ring_segments = 6
	Props._add(self, Props._can(0.045, 0.055, 0.072), tin, Vector3(0, -0.005, 0))
	Props._add(self, rim, tin, Vector3(0, 0.022, 0))
	_broth = Props._add(self, Props._can(0.067, 0.008), GoreLook.make(&"body", {"has_rest": false, "is_meat": true, "noise_tex": ZombieModel.noise()}), Vector3(0, 0.021, 0))
	for s in [-1.0, 1.0]:
		Hand._pill(_broth, Props._mat(Color(0.50, 0.36, 0.27), 0.6), 0.008, 0.034, Vector3(0.02 * s, 0.006, 0.01 * s), Vector3(PI / 2, s, 0))
	box(size)


func at_mouth(player: Player, dt: float) -> void:
	if _gone:
		return
	var before := _left
	_left -= dt
	_broth.scale = Vector3(1, maxf(0.2, _left / 1.6), 1)
	if int(before * 2.0) != int(_left * 2.0):
		Sfx.play(&"eat", player.mouth_position())
		if held_by is Hand:
			held_by.buzz(0.4, 0.06)
	if _left <= 0.0:
		_gone = true
		player.health = minf(100.0, player.health + 30.0)
		Sfx.play(&"stomach_growl", player.camera.global_position, -4.0)
		_broth.visible = false
		remove_from_group("food")
		eaten.emit()


func released(velocity: Vector3, spin: Vector3) -> void:
	super.released(velocity, spin)
	_was_held = true


func _physics_process(_dt: float) -> void:
	# Tipped out on the floor.
	if _was_held and not _gone and held_by == null and pack == null and (global_basis.y.y < 0.3 or linear_velocity.length() > 2.5):
		_gone = true
		_broth.visible = false
		remove_from_group("food")
		Gore.spray(global_position, Vector3.UP, 0.5)
		Sfx.play(&"organ_squish", global_position)
		spilled.emit()
