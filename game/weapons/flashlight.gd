extends Flashlight
## Flickers when the battery contact slips. Slap it to bring it back.

var _steady := randf_range(45.0, 120.0)
var _failing := false
var _bright := 5.0


func _ready() -> void:
	super()
	_bright = lamp.light_energy
	var path := "res://models/weapons/flashlight.glb"
	if not ResourceLoader.exists(path):
		return
	for n in get_children():
		if n is MeshInstance3D:
			n.visible = false
	var body := (load(path) as PackedScene).instantiate() as Node3D
	add_child(body)
	(body.get_node("Lens") as MeshInstance3D).material_override = _lens


func _physics_process(dt: float) -> void:
	if not lamp.visible:
		return
	if not _failing:
		_steady -= dt
		if _steady <= 0.0:
			_failing = true
		return
	lamp.light_energy = _bright * (0.9 if randf() < 0.25 else 0.06)
	_lens.emission_energy_multiplier = lamp.light_energy / _bright
	if not held_by is Hand or held_by.player == null:
		return
	var other: Hand = held_by.player.hands[1 if held_by.left else 0]
	if other.item == null and other.velocity.length() > 1.2 and gap(other.global_position) < 0.1:
		slap()


func slap() -> void:
	_failing = false
	_steady = randf_range(45.0, 120.0)
	lamp.light_energy = _bright
	_lens.emission_energy_multiplier = 1.0
	Sfx.play(&"slap", global_position, -8.0)
	if held_by is Hand:
		held_by.buzz(0.8, 0.06)
