class_name Collector
extends Monster
## Wears other people's faces. Buys eyes and ears at a fair price, right up to
## the moment he decides he would like yours.

const GOODS := ["weapons/m9_pistol", "weapons/machete", "weapons/hatchet", "weapons/baseball_bat", "weapons/crowbar"]

var _deals := 0
var _greed := 0.0


func _init() -> void:
	shape = &"collector"
	stoop = 0.20
	fast = 0.95
	strong = 6.0
	patience = 1
	gore_look = {"corrosion": 0.3}
	lines_hurt = ["Not the faces! I only just got them to sit right!"]


func on_meet(bloody: bool) -> void:
	say("Oh, what a lovely pair. Are you using both?" if not bloody else "You have been harvesting. I smell it on your hands.")
	say("Eyes. Ears. Bring them to me whole and I will make it worth your while.")
	do(&"pray", 4.0)


func wants(item: Item) -> bool:
	return (item is BitItem and item.kind == &"eye") or item.title in ["Ear", "Biscuit's ear"]


func on_given(item: Item, _p: Player) -> void:
	item.queue_free()
	_deals += 1
	_greed += 0.34
	if _deals >= 3:
		Game.flags[&"collector_deals"] = _deals
	say(["Still warm. Oh, you are good at this.", "Look how it looks at me.", "I had one this colour. I lost it."].pick_random(), 2.0)
	speech.said.connect(_pay, CONNECT_ONE_SHOT)


func _pay(_id: StringName) -> void:
	if mode == Mode.DEAD or mood == Mood.HOSTILE or presenting():
		return
	present(loot(GOODS, [Props.magazine, Props.bandage, Props.ration, Props.bottle].pick_random()))
	say("A deal is a deal.", 15.0)


func on_calm(p: Player, dt: float) -> void:
	var near := p.global_position.distance_to(global_position)
	var to := (head_position() - p.camera.global_position).normalized()
	var turned := (-p.camera.global_basis.z).dot(to) < 0.1
	if near < 4.0 and turned and not presenting():
		# He creeps up whenever you look away, and stops when you look back.
		walk_to = p.global_position + (global_position - p.global_position).normalized() * 0.7
		if _deals > 0:
			_greed += dt * 0.10
		if near < 1.0 and _greed > 0.6:
			say("Hold still. I only want the one.")
			p.hurt(10.0, head_position())
			turn_on_you()
	elif walk_to != Vector3.INF and not turned:
		walk_to = Vector3.INF
		say(["I was only looking.", "You have very attentive eyes.", "Do go on. Turn around."].pick_random(), 6.0)
	if _greed >= 1.2 and not presenting() and not speech.busy():
		say("One more trade. Yours.")
		turn_on_you()


func on_palm(_p: Player) -> void:
	walk_to = Vector3.INF
	say("No? Later, then. Everyone says later.", 10.0)


func on_threat(_p: Player) -> void:
	do(&"cower", 1.0)
	say("Careful! You will scratch the merchandise.", 8.0)
