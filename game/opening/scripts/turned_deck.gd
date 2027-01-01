class_name TurnedDeck
extends Zombie
## Deck, after. He kneels behind the wreck with his face driven in and only
## comes for you once he has tried to say what he was saying.

## Set once he has tried to speak.
var spoke := false
## Stays down until the level or a wound wakes him.
var patient := true


func _ready() -> void:
	body_glb = "res://opening/models/deck_turned.glb"
	super._ready()


## Walking up to him does not wake him. Being hit or hearing a shot does.
func _think(dt: float) -> void:
	if patient and mode == Mode.WAITING:
		sim.muscle = move_toward(sim.muscle, 1.0, dt)
		return
	super._think(dt)


func wake() -> void:
	patient = false
	super.wake()


func hear(at: Vector3) -> void:
	if patient and at.distance_to(global_position) > 12.0:
		return
	super.hear(at)
