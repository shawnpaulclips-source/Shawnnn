class_name Enemy
extends Node3D
## What the hands, weapons and noise system need from anything you can fight or
## pet. Extend this, override what applies, and call super._ready().

signal died


func _ready() -> void:
	add_to_group("enemies")


## Who it hunts. The level or the spawner sets this to the player.
var target: Node3D


func is_dead() -> bool:
	return false


## Dead, asleep, friendly or playing dead: nothing the player should fear yet.
func is_calm() -> bool:
	return is_dead()


## Where the head is, for aiming, eye shine and sounds.
func head_position() -> Vector3:
	return global_position + Vector3.UP


## A noise at a point that reached this enemy.
func hear(_at: Vector3) -> void:
	pass


## A blade moved from one line to another during this step. Never stop it.
## Returns how deep it went, 0..1, and 0 for a miss.
func blade(_source: int, _base_was: Vector3, _tip_was: Vector3, _base: Vector3, _tip: Vector3, _dt: float) -> float:
	return 0.0


## A fist, palm or club moved from one point to another. Returns hit speed, or 0.
func blunt(_source: int, _was: Vector3, _now: Vector3, _radius: float, _heaviness: float, _open_hand: bool, _dt: float) -> float:
	return 0.0


## A bullet along a line. Returns the world point it hit, or Vector3.INF.
## `power` is 1 for a rifle round, 0.5 for a pistol, 0.15 for one shotgun pellet.
func shot(_from: Vector3, _to: Vector3, _power: float) -> Vector3:
	return Vector3.INF


## A closed hand. Return true to be held, and read hand.global_position each step
## until release(hand) is called.
func grab(_hand: Object, _at: Vector3) -> bool:
	return false


## The same, for hooks and nails, which hold the limb and never pull pieces out.
func hold_part(hand: Object, at: Vector3) -> bool:
	return grab(hand, at)


func release(_hand: Object) -> void:
	pass


## Heat or toxins for this step. Burning things keep walking.
func burn(_amount: float) -> void:
	pass
