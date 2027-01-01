class_name Twin
extends Monster
## One half of the Twins. See the_twins.gd.

var pair: TheTwins


func _init() -> void:
	stoop = 0.08
	fast = 0.5
	strong = 4.0
	patience = 1
	gore_look = {"corrosion": 0.3, "melt": 0.25}
	lines_hurt = ["Him! I said cut HIM!"]


func on_hurt(by: StringName) -> void:
	# Carving at the join is bound to nick somebody.
	if pair and by == &"blade" and _hits < 3:
		_hits += 1
		say("Ow! Left a bit!", 2.0)
		return
	super.on_hurt(by)


func on_hostile() -> void:
	if pair:
		pair.provoked(self)


func on_threat(_p: Player) -> void:
	if pair:
		say("Yes. That. Use that.", 12.0)


func on_calm(p: Player, _dt: float) -> void:
	if mood == Mood.FRIEND and p.global_position.distance_to(global_position) < 3.0:
		say("I had forgotten which bits were mine.", 60.0)


func on_five(_p: Player) -> void:
	say("My own hand. Look at that.", 4.0)
