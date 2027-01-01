class_name Surgeon
extends Monster
## Rebuilds himself out of other people. Cut an arm off and he sews on another.
## What he really wants is a pair of steady hands. Yours.

const SPARES := 3

var spares := SPARES
var _talk := 0.0
var _fitting := 0.0
var _fit_from: LimbItem


func _init() -> void:
	shape = &"surgeon"
	stoop = 0.12
	fast = 0.85
	strong = 8.0
	patience = 0
	gore_look = {"corrosion": 0.25}
	lines_hurt = ["Ah. So we are operating today."]


func _ready() -> void:
	super._ready()
	_arm_himself()


func _arm_himself() -> void:
	var saw := Node3D.new()
	var steel := Props._mat(Color(0.55, 0.55, 0.53), 0.3, 0.85)
	Props._add(saw, Props._box(0.02, 0.035, 0.11), Props._mat(Color(0.10, 0.06, 0.04), 0.6), Vector3(0, 0, 0.0))
	Props._add(saw, Props._box(0.003, 0.055, 0.24), steel, Vector3(0, 0.0, -0.17))
	for i in 15:
		Props._add(saw, Props._box(0.003, 0.010, 0.010), steel, Vector3(0, -0.030, -0.06 - i * 0.0155), Vector3(PI / 4, 0, 0))
	hold_prop("Right", saw)


func on_meet(_bloody: bool) -> void:
	say("Look at those hands. Ten fingers. All original.")
	say("Mine shake. Would you sell them? No? Then hold still.")
	point_at = target.hands[1].global_position
	do(&"point", 4.0)


func on_calm(p: Player, dt: float) -> void:
	_talk += dt
	if p.global_position.distance_to(global_position) < 1.5 or _talk > 11.0:
		say("This will not take long.")
		turn_on_you()


func on_palm(_p: Player) -> void:
	say("Yes... like that. Show me the palm. Beautiful.", 10.0)


func _think(dt: float) -> void:
	if mode != Mode.DEAD and mood == Mood.HOSTILE and target is Player:
		if _fitting > 0.0:
			_fit(dt)
			return
		if spares > 0 and not wounds.is_gone(&"Head") and _limbs_lost() > 0 and sim.muscle > 0.5:
			_fitting = 4.5
			_fit_from = _nearest_limb()
			say(["Borrowed anyway.", "I have another.", "That one never fitted."][SPARES - spares])
	super._think(dt)


func _limbs_lost() -> int:
	var n := 0
	for part: StringName in wounds.gone:
		if part != &"Head":
			n += 1
	return n


func _nearest_limb() -> LimbItem:
	var best: LimbItem = null
	var reach := 4.0
	for i: Node in get_tree().get_nodes_in_group("items"):
		if i is LimbItem and i.part != &"Head" and i.held_by == null and i.pack == null and i.global_position.distance_to(global_position) < reach:
			reach = i.global_position.distance_to(global_position)
			best = i
	return best


## Backs off, bends over the stump and sews. This is when to hit him.
func _fit(dt: float) -> void:
	_t += dt
	_fitting -= dt
	sim.muscle = move_toward(sim.muscle, 0.9, dt)
	_speed = 0.0
	speech.global_position = sim.pos[&"HeadTop"] + Vector3(0, 0.2, 0) if sim.has(&"HeadTop") else global_position + Vector3(0, 2, 0)
	var away := (global_position - target.global_position) * Vector3(1, 0, 1)
	if _fitting > 3.0 and mode == Mode.HUNTING:
		global_position += _clear(away.normalized() * dt * 0.9)
	_attack = 0.0
	if fposmod(_fitting, 0.7) < dt:
		Sfx.play(&"knife_stab", sim.pos[&"UpperChest"], -12.0, 0.3)
		Gore.drip(sim.pos[&"UpperChest"])
	if _fitting > 0.0:
		return
	spares -= 1
	if _fit_from and is_instance_valid(_fit_from) and _fit_from.held_by == null:
		_fit_from.queue_free()
	regrow()
	Sfx.play(&"bone_break", sim.pos[&"UpperChest"], 2.0)
	say("There. Good as somebody else's.")


## A whole body again, keeping the damage that matters: skull and brain.
func regrow() -> void:
	var lost := wounds.gone.keys()
	for h in grips.keys():
		release(h)
		if h is Hand:
			h.gripping = null
	var kept := Wounds.new()
	kept.brain = wounds.brain
	kept.skull = wounds.skull
	wounds = kept
	model.skeleton.owner = null
	var old := get_children().filter(func(n: Node) -> bool: return n.is_ancestor_of(model.skeleton))
	for n: Node in old:
		remove_child(n)
		n.queue_free()
	_marks.clear()
	_strips.clear()
	_picks.clear()
	_bleeds.clear()
	missing.clear()
	broken.clear()
	model = ZombieModel.create(self, body_glb)
	sim = BodySim.new()
	sim.space = get_world_3d().direct_space_state
	sim.setup(model.rest, global_transform)
	_turns = sim.orientations()
	for j in BodyPlan.PARTS:
		_was[j] = _part_transform(j)
	dress(gore_look)
	mode = Mode.HUNTING
	for part: StringName in lost:
		# A ring of black stitches where the new one starts.
		var at := model.rest[part]
		var r: float = BodyPlan.PARTS[part][1]
		for i in 4:
			var a := TAU * i / 4.0
			var out := Vector3(0, cos(a), sin(a)) * r
			_add_wound(part, at + out, at + out.rotated(Vector3.RIGHT, 0.9), 0.007, -0.3)
	if not props.has("Right"):
		_arm_himself()
	_pose()
