class_name SergeantPike
extends Monster
## Still in plate armour, still giving orders, and the dead still follow them.
## He will not be your friend. Dog tags get you one salute.

const PLATES: Array[StringName] = [&"Chest", &"UpperChest", &"Spine", &"Hips"]
const ORDERS := ["ON YOUR FEET! THAT MAN IS OUT OF UNIFORM!", "LEFT FLANK, MOVE!", "NOBODY EATS UNTIL HE IS DOWN!", "CLOSE THE GATE!"]

## What the chest plate can still take.
var plate := 6.0
var _saluted := false
var _stand_down := 0.0
var _order := 2.0
var _seen := 0.0


func _init() -> void:
	shape = &"sergeant_pike"
	stoop = 0.0
	bulk = 0.05
	fast = 0.75
	strong = 9.0
	notice = 9.0
	patience = 0
	gore_look = {"corrosion": 0.3}
	lines_hurt = ["CONTACT!"]


func on_meet(_bloody: bool) -> void:
	do(&"point", 3.0)
	point_at = target.camera.global_position
	say("YOU! Name, rank and unit!")


func wants(_item: Item) -> bool:
	return false


func on_calm(p: Player, dt: float) -> void:
	if _stand_down > 0.0:
		_stand_down -= dt
		do(&"salute", 0.5)
		if _stand_down <= 0.0:
			say("That is all the respect you get. DISMISSED!")
			turn_on_you()
		return
	if _shown_tags(p):
		return
	_seen += dt
	if _seen > 4.5:
		say("No tags. Deserter. TAKE HIM!")
		turn_on_you()


func _shown_tags(p: Player) -> bool:
	if _saluted:
		return false
	for h in p.hands:
		if h.item and h.item.is_in_group("dog_tags") and h.global_position.y > p.camera.global_position.y - 0.45 and h.global_position.distance_to(p.camera.global_position) > 0.25:
			_saluted = true
			_stand_down = 6.0
			_attack = 0.0
			mood = Mood.TALK
			speech.hush()
			do(&"salute", 1.0)
			say("...Soldier. [he salutes]")
			return true
	return false


func on_threat(_p: Player) -> void:
	pass


func _think(dt: float) -> void:
	if mode != Mode.DEAD and mood == Mood.HOSTILE and target is Player:
		if _shown_tags(target):
			return
		_order -= dt
		if _order <= 0.0:
			_order = randf_range(7.0, 11.0)
			_give_order()
	super._think(dt)


## Every ordinary zombie in earshot gets up and comes for you, faster than it should.
func _give_order() -> void:
	say(ORDERS.pick_random(), 6.0)
	Sfx.play(&"zombie_attack", head_position(), 3.0, 0.02)
	for z: Enemy in get_tree().get_nodes_in_group("enemies"):
		if z is Zombie and z is not Monster and not z.is_dead() and z.global_position.distance_to(global_position) < 25.0:
			z.target = target
			z.playing_dead = false
			z.wake()
			z.sim.muscle = 1.0
			z._heard = target.global_position


func plated(joint: StringName) -> bool:
	return plate > 0.0 and joint in PLATES


## The plate soaks up bullets until it cracks.
func shot(from: Vector3, to: Vector3, power: float) -> Vector3:
	var best := &""
	var near := INF
	var at := Vector3.INF
	for joint in BodyPlan.PARTS:
		var end: StringName = BodyPlan.PARTS[joint][0]
		if not (sim.has(joint) and sim.has(end)) or wounds.is_gone(joint):
			continue
		var c := Geometry3D.get_closest_points_between_segments(from, to, sim.pos[joint], sim.pos[end])
		if c[0].distance_to(c[1]) < BodyPlan.PARTS[joint][1] and from.distance_to(c[0]) < near:
			near = from.distance_to(c[0])
			best = joint
			at = c[0]
	if best == &"" or not plated(best):
		return super.shot(from, to, power)
	_hit_plate(at, power * 1.2)
	sim.push(best, (to - from).normalized() * 2.0 * power, _step())
	_felt(&"shot")
	return at


func _blade_part(source: int, joint: StringName, a: Vector3, b: Vector3, r: float,
		base0: Vector3, tip0: Vector3, base1: Vector3, tip1: Vector3, speed: float) -> float:
	if not plated(joint):
		return super._blade_part(source, joint, a, b, r, base0, tip0, base1, tip1, speed)
	var on := Geometry3D.get_closest_points_between_segments(base1, tip1, a, b)
	if on[0].distance_to(on[1]) >= r:
		_end_strip(source, joint)
		return 0.0
	# The blade slides on through. The plate just does not bleed.
	var key := hash([source, joint])
	if not _touching.has(key):
		_touching[key] = true
		_hit_plate(_part_transform(joint) * on[0], 0.25)
	return 0.1


func _hit_plate(at: Vector3, amount: float) -> void:
	plate -= amount
	Sfx.play(&"metal_bar_hit", at, 0.0, 0.2)
	if plate <= 0.0:
		Sfx.play(&"metal_bend", at, 4.0)
		say("My plate...")
		sim.muscle = 0.3
