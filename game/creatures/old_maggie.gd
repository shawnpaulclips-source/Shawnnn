class_name OldMaggie
extends Monster
## An old woman in an attic, with a great many friends. Sit quietly, hurt no
## rats, and she will decide you are company.

@export var rats := 6

var swarm: RatSwarm
var _sat := 0.0
var _gift := 0.0
var _chair := Node3D.new()


func _init() -> void:
	shape = &"old_maggie"
	stoop = 0.34
	shaky = 0.5
	fast = 0.35
	strong = 3.0
	patience = 1
	gore_look = {"corrosion": 0.3}
	lines_hurt = ["Oh, you should not have done that, dear. They did not like that."]
	seat = 1.0


func _ready() -> void:
	super._ready()
	_build_chair()
	swarm = RatSwarm.new()
	swarm.count = rats
	swarm.tame = true
	swarm.target = target
	add_child(swarm)
	for r in swarm.rats:
		r.home = global_position + Vector3(randf_range(-1.3, 1.3), 0, randf_range(0.2, 1.5))
		r.died.connect(_rat_died)


func _build_chair() -> void:
	add_child(_chair)
	_chair.top_level = true
	_chair.global_transform = global_transform
	var wood := Props._mat(Color(0.19, 0.11, 0.06), 0.8)
	Props._add(_chair, Props._box(0.48, 0.035, 0.44), wood, Vector3(0, 0.36, -0.10))
	for x in [-0.20, 0.20]:
		Props._add(_chair, Props._box(0.035, 0.86, 0.035), wood, Vector3(x, 0.76, -0.34), Vector3(-0.16, 0, 0))
		for z in [-0.26, 0.08]:
			Props._add(_chair, Props._box(0.035, 0.34, 0.035), wood, Vector3(x, 0.19, z))
		Props._add(_chair, Props._box(0.035, 0.03, 0.80), wood, Vector3(x, 0.02, -0.08))
		Props._add(_chair, Props._box(0.04, 0.025, 0.40), wood, Vector3(x * 1.2, 0.60, -0.12))
		Props._add(_chair, Props._box(0.03, 0.24, 0.03), wood, Vector3(x * 1.2, 0.48, 0.04))
	for i in 4:
		Props._add(_chair, Props._box(0.38, 0.055, 0.014), wood, Vector3(0, 0.62 + i * 0.16, -0.318 - i * 0.026), Vector3(-0.16, 0, 0))


func on_meet(bloody: bool) -> void:
	say("Wipe your feet. And mind where you step, they are only little." if not bloody else "Is that yours, dear, or somebody else's? Do not drip on the babies.")
	say("Sit if you are sitting. I do not want any trouble.")


func on_calm(p: Player, dt: float) -> void:
	# A petted rat is a happy rat.
	if gesture == &"idle":
		do(&"fold", 2.0)
	_chair.rotation = Vector3(sin(_t * 1.9) * 0.05, _chair.rotation.y, 0)
	var near := p.global_position.distance_to(global_position)
	if near < 5.0 and _menace < 0.1:
		_sat += dt
	if mood != Mood.FRIEND and _sat > 22.0:
		_make_friends()
	elif mood == Mood.FRIEND:
		_gift -= dt
		if _gift <= 0.0 and near < 3.0 and not presenting():
			_gift = 180.0
			say("The boys found this. I have no use for it.", 30.0)
			present([Props.magazine, Props.ration, Props.bandage].pick_random().call())
	elif _sat > 10.0:
		say("Nobody sits any more. It is all running and screaming.", 90.0)


func _make_friends() -> void:
	set_mood(Mood.FRIEND)
	say("You have manners. I will tell them you have manners.")
	Game.flags[&"rats_friendly"] = true


func wants(item: Item) -> bool:
	return item.get_meta("food_kind", "") in ["ration", "meat", "treat"]


func on_given(item: Item, _p: Player) -> void:
	say("For them? Oh, you are a dear.", 4.0)
	# She sets it down for the rats.
	item.released(Vector3(0, 0.5, 0) + global_basis.z * 0.8, Vector3.ZERO)
	_sat += 15.0


func _rat_died() -> void:
	if mode == Mode.DEAD or mood == Mood.HOSTILE:
		return
	say("PERCIVAL!")
	turn_on_you()


func on_hostile() -> void:
	Game.flags.erase(&"rats_friendly")
	swarm.set_tame(false)
	for r: Node in get_tree().get_nodes_in_group("rats"):
		if r is ZombieRat and r.global_position.distance_to(global_position) < 20.0:
			r.tame = false
			r.target = target
			if not r.dead:
				r._set_mode(ZombieRat.Mode.CHASE)


func on_threat(_p: Player) -> void:
	say("Put that away before one of them gets ideas.", 8.0)
	if _menace > 2.9:
		turn_on_you()


func on_five(_p: Player) -> void:
	say("Ooh. Gently, dear.", 4.0)


func hand_lost_line() -> String:
	return "Oh, bother. Boys? Fetch."


func _die() -> void:
	var was_alive := mode != Mode.DEAD
	super._die()
	if was_alive:
		# With her gone they are nobody's rats.
		swarm.set_tame(false)
