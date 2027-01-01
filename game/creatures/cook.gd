class_name CookMonster
extends Monster
## Mess hall chef, far too big. All he wants is for somebody to eat.

var _pot := Node3D.new()
var _bowl: StewBowl
var _next_bowl := 0.0
var _wasted := 0


func _init() -> void:
	shape = &"cook"
	stoop = 0.16
	bulk = 0.06
	fast = 0.25
	strong = 14.0
	gore_look = {"corrosion": 0.35}
	lines_hurt = ["You hit the cook? You HIT the COOK?", "Then you are going in the pot."]


func _ready() -> void:
	super._ready()
	_build_kitchen()
	var ladle := Node3D.new()
	var steel := Props._mat(Color(0.45, 0.46, 0.45), 0.35, 0.8)
	Props._add(ladle, Props._can(0.007, 0.36), steel, Vector3(0, 0, -0.10), Vector3(PI / 2, 0, 0))
	var cup := SphereMesh.new()
	cup.radius = 0.045
	cup.height = 0.05
	cup.is_hemisphere = true
	Props._add(ladle, cup, steel, Vector3(0, 0, -0.30), Vector3(PI, 0, 0))
	hold_prop("Left", ladle)


func _build_kitchen() -> void:
	add_child(_pot)
	_pot.top_level = true
	_pot.global_transform = global_transform * Transform3D(Basis.IDENTITY, Vector3(-0.95, 0, 0.15))
	var iron := Props._mat(Color(0.09, 0.09, 0.09), 0.5, 0.6)
	var stew := GoreLook.make(&"body", {"has_rest": false, "is_meat": true, "noise_tex": ZombieModel.noise()})
	Props._add(_pot, Props._box(0.7, 0.62, 0.6), Props._mat(Color(0.20, 0.20, 0.18), 0.6, 0.5), Vector3(0, 0.31, 0))
	Props._add(_pot, Props._can(0.25, 0.32, 0.27), iron, Vector3(0, 0.78, 0))
	Props._add(_pot, Props._can(0.25, 0.01), stew, Vector3(0, 0.935, 0))
	for i in 5:
		Hand._pill(_pot, stew, 0.022, 0.10, Vector3(sin(i * 2.1) * 0.13, 0.945, cos(i * 2.1) * 0.13), Vector3(PI / 2, i * 1.3, 0))


func on_meet(bloody: bool) -> void:
	if bloody:
		say("Hands like that at my table? Fine. It is that kind of kitchen now.")
	else:
		say("Skin and bone! Nobody leaves my mess hall like that.")
	say("Sit. Eat. I made it this morning. It was still warm.")


func wants(item: Item) -> bool:
	return item.get_meta("food_kind", "") == "meat" and item is not StewBowl


func on_given(item: Item, _p: Player) -> void:
	Sfx.play(&"organ_squish", _pot.global_position)
	item.queue_free()
	do(&"stir", 4.0)
	say("Fresh! You understand. You are a professional.", 5.0)
	if mood == Mood.FRIEND:
		get_tree().create_timer(4.0).timeout.connect(func() -> void:
			if mode != Mode.DEAD and mood == Mood.FRIEND and not presenting():
				present(Props.ration()))


func on_calm(p: Player, dt: float) -> void:
	_next_bowl -= dt
	if _bowl and not is_instance_valid(_bowl):
		_bowl = null
	if _bowl == null and _next_bowl <= 0.0 and not speech.busy():
		_bowl = StewBowl.new()
		_bowl.eaten.connect(_was_eaten)
		_bowl.spilled.connect(_was_spilled)
		present(_bowl)
		say("Here. Take it. While it still moves.", 30.0)
	if not presenting() and not speech.busy() and gesture == &"idle":
		do(&"stir", 3.0)
	if _bowl and _bowl.held_by and p.global_position.distance_to(global_position) < 3.0:
		say("Go on. To your mouth. Chew.", 14.0)


func _was_eaten() -> void:
	_bowl = null
	_next_bowl = 75.0
	Game.flags[&"bad_meat"] = Game.flags.get(&"bad_meat", 0) + 1
	if mood != Mood.FRIEND:
		set_mood(Mood.FRIEND)
		say("He ate it. He ATE it! Oh, that is a good boy.")
		say("You come back. There is always a bowl for you.")
	else:
		say("Seconds! Nobody ever wanted seconds.", 3.0)


func _was_spilled() -> void:
	_bowl = null
	_next_bowl = 6.0
	_wasted += 1
	if mood == Mood.HOSTILE or mode == Mode.DEAD:
		return
	if _wasted >= 2:
		say("You threw it on my FLOOR.")
		turn_on_you()
	else:
		say("That was somebody's leg! Do not waste it.")


func on_threat(_p: Player) -> void:
	say("Knives stay on the block in here.", 8.0)
	if _menace > 2.9:
		turn_on_you()


func on_five(_p: Player) -> void:
	say("Ha! Greasy.", 4.0)


func hand_lost_line() -> String:
	return "Leave it. It goes in the soup."
