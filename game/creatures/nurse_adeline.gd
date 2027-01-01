class_name NurseAdeline
extends Monster
## Medic with her own jaw wired shut. Needs medicine for patients who are past it.

var _heal := 0.0
var _heal_note := 0.0


func _init() -> void:
	shape = &"nurse_adeline"
	stoop = 0.05
	shaky = 0.6
	fast = 0.7
	strong = 5.0
	gore_look = {"corrosion": 0.25}
	lines_hurt = ["Mmh! [she looks at you, hurt]", "MMMH! [the wires in her jaw strain]"]


func _ready() -> void:
	super._ready()
	var clip := Node3D.new()
	Props._add(clip, Props._box(0.16, 0.012, 0.22), Props._mat(Color(0.30, 0.20, 0.11), 0.8), Vector3(0, 0, -0.06))
	Props._add(clip, Props._box(0.145, 0.004, 0.19), Props._mat(Color(0.72, 0.68, 0.56), 0.95), Vector3(0, 0.008, -0.055))
	hold_prop("Left", clip)


## Her mouth cannot open.
func _think(dt: float) -> void:
	super._think(dt)
	if mode != Mode.DEAD:
		_jaw = 0.0


func on_meet(bloody: bool) -> void:
	if bloody:
		say("Mmh! Mm-mmh? [she reaches for your hands, looking for the wound]")
	else:
		say("Mmh. Mm-mmh. [her jaw is wired shut]")
	say("[she points at the beds, then holds out an empty hand: bandages, medicine]")
	do(&"offer", 5.0)


func wants(item: Item) -> bool:
	return item.title == "Bandage" or item.is_in_group("medicine")


func on_given(item: Item, _p: Player) -> void:
	item.queue_free()
	if mood != Mood.FRIEND:
		set_mood(Mood.FRIEND)
		say("[she presses it to her chest with both hands]")
		say("Mmh. [she taps your arm, then her own heart: she will look after you]")
		do(&"pray", 3.5)
	else:
		say("Mm-hm. [she writes it down]", 4.0)


func on_calm(p: Player, dt: float) -> void:
	var near := p.global_position.distance_to(global_position)
	if mood != Mood.FRIEND:
		if near < 2.5 and not speech.busy():
			if say("[she mimes winding a bandage]", 16.0):
				do(&"fold", 2.5)
		return
	_heal_note -= dt
	if p.health < 99.0 and near < 5.0 and _menace < 0.5:
		if near > 1.05:
			walk_to = p.global_position + (global_position - p.global_position).normalized() * 0.85
			say("Mmh! [she has seen you are hurt]", 20.0)
			return
		walk_to = Vector3.INF
		point_at = p.camera.global_position + Vector3(0, -0.35, 0)
		do(&"reach", 0.4)
		_heal += dt
		if _heal > 1.0:
			p.health = minf(100.0, p.health + dt * 22.0)
			if _heal_note <= 0.0:
				_heal_note = 1.3
				Sfx.play(&"bar_wrap", p.camera.global_position, -10.0, 0.25)
				for h in p.hands:
					h.buzz(0.15, 0.1)
		if p.health >= 99.0:
			say("Mm. [good as new, more or less]", 8.0)
			_heal = 0.0


func on_threat(_p: Player) -> void:
	do(&"cower", 1.0)
	say("Mm-mm! [she puts herself between you and the beds]", 8.0)


func on_five(_p: Player) -> void:
	say("Mm! [her eyes smile]", 4.0)


func hand_lost_line() -> String:
	return "Mmh. [she picks a needle out of her apron, used to this]"
