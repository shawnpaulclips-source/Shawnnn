class_name Level
extends Node3D
## The root of every place in the game. Build it in the editor or in _ready().

## Ends the level. Main fades out and loads what comes next in Game.ORDER, or
## `next` when it is set.
signal finished(next: StringName)

## Where the player appears. -Z is the way they face.
var start := Transform3D.IDENTITY


## Runs after the player is standing at `start`.
func begin(_player: Player) -> void:
	pass


## The player died here. Main calls this after the fade, then places them at `start`.
func retry(_player: Player) -> void:
	pass


## Adds an enemy that hunts the player.
func spawn(e: Enemy, at: Vector3, yaw := 0.0) -> Enemy:
	e.position = at
	e.rotation.y = yaw
	e.target = Game.player
	add_child(e)
	return e
