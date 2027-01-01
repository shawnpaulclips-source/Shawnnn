class_name RatSwarm
extends Enemy
## A nest: spawns its rats around itself and is dead when they all are.

@export var count := 8
var tame := false
var rats: Array[ZombieRat] = []


func _ready() -> void:
	super._ready()
	for i in count:
		var r := ZombieRat.new()
		r.target = target
		r.tame = tame
		var a := TAU * i / count
		r.position = Vector3(sin(a), 0, cos(a)) * randf_range(0.3, 0.9)
		r.rotation.y = randf() * TAU
		r.died.connect(_one_less)
		add_child(r)
		r.top_level = true
		rats.append(r)


func set_tame(on: bool) -> void:
	tame = on
	for r in rats:
		r.tame = on


func _one_less() -> void:
	if is_dead():
		died.emit()


func is_dead() -> bool:
	return rats.all(func(r: ZombieRat) -> bool: return r.dead)


func is_calm() -> bool:
	return rats.all(func(r: ZombieRat) -> bool: return r.is_calm())
