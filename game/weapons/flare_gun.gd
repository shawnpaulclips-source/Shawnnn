extends Gun
## Burns a target and pulls every zombie to the light. One flare at a time.


func _ready() -> void:
	build("flare_gun", "Flare gun", 0.6, &"hip")
	action = Action.BREAK
	caliber = &"flare"
	sound = &"gunshot_pistol"
	report = 60.0
	kick = 0.10
	rack_part = &""
	chamber = LIVE
	set_gun(0.26)


func _launch(from: Vector3, dir: Vector3, _wide: float, _shooter: Enemy, _at_player: bool) -> void:
	var f := Flare.new()
	world().add_child(f)
	f.global_position = from
	f.velocity = dir * 38.0


func _show_parts(dt: float) -> void:
	super._show_parts(dt)
	set_part(&"Barrel", Vector3.ZERO, Basis(Vector3.RIGHT, -0.85 * _swing))
	set_part(&"Hammer", Vector3.ZERO, Basis(Vector3.RIGHT, 0.5 if chamber == LIVE else 0.0))
