extends Knife
## The knife from the armory with its real model. It never breaks, but it goes dull
## and wants a whetstone.

var condition := 1.0

var _cutting := false


func _ready() -> void:
	super()
	var path := "res://models/weapons/combat_knife.glb"
	if not ResourceLoader.exists(path):
		return
	for n in get_children():
		if n is MeshInstance3D:
			n.free()
	add_child((load(path) as PackedScene).instantiate())


func hone(amount: float) -> void:
	condition = minf(1.0, condition + amount)


func strike(hand: Hand, _dt: float) -> bool:
	# The ordinary blade handling still does the cutting. This only counts wear.
	var now := false
	for e: Enemy in Weapon.enemies():
		if Spike.part_near(e, to_global(blade_tip), 0.0) != &"":
			now = true
	if now and not _cutting:
		condition = maxf(0.0, condition - 0.008)
		hand.buzz(0.2, 0.02)
	_cutting = now
	blade_tip.z = -0.065 - LENGTH * lerpf(0.75, 1.0, condition)
	return false
