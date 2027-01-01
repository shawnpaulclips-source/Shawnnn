class_name DogPack
extends Enemy
## Three hunting dogs placed as one enemy.

@export var count := 3
var dogs: Array[ZombieDog] = []


func _ready() -> void:
	super._ready()
	for i in count:
		var d := ZombieDog.new()
		d.target = target
		d.position = Vector3((i - 1) * 1.1, 0, absf(i - 1) * 0.6)
		d.died.connect(func() -> void:
			if is_dead():
				died.emit())
		add_child(d)
		d.top_level = true
		dogs.append(d)


func is_dead() -> bool:
	return dogs.all(func(d: ZombieDog) -> bool: return d.dead)


func is_calm() -> bool:
	return dogs.all(func(d: ZombieDog) -> bool: return d.is_calm())
