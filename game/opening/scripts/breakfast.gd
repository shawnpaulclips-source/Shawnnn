class_name Breakfast
extends Item
## Egg, toast or sausage. Hold it to your mouth to eat it.

var kind := 0
var _bites := 0.0


func _ready() -> void:
	title = ["Egg", "Toast", "Sausage"][kind]
	mass = 0.08
	add_to_group("food")
	set_meta("food_kind", "ration")
	size = [Vector3(0.05, 0.05, 0.05), Vector3(0.09, 0.02, 0.09), Vector3(0.03, 0.03, 0.1)][kind]
	match kind:
		0:
			var s := SphereMesh.new()
			s.radius = 0.024
			s.height = 0.058
			Props._add(self, s, Props._mat(Color(0.85, 0.80, 0.70), 0.4), Vector3.ZERO)
		1:
			Props._add(self, Props._box(0.09, 0.016, 0.09), Props._mat(Color(0.52, 0.31, 0.13), 0.95), Vector3.ZERO)
		2:
			Hand._pill(self, Props._mat(Color(0.32, 0.12, 0.06), 0.35), 0.014, 0.1, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	box(size)


func at_mouth(player: Player, dt: float) -> void:
	_bites += dt
	scale = Vector3.ONE * maxf(0.3, 1.0 - _bites)
	if _bites < 0.8:
		return
	Sfx.play(&"organ_squish", player.mouth_position(), -14.0)
	Game.flags[&"breakfast"] = int(Game.flags.get(&"breakfast", 0)) + 1
	for h in player.hands:
		if h.item == self:
			h.item = null
	queue_free()
