extends Node
## Holds what outlives a level: the player, the story so far, and how to move on.

signal level_changed(id: StringName)

## Play order. Each id is a scene at res://world/<id>/<id>.tscn whose root
## extends Level. Ids without a scene yet are skipped.
const ORDER: Array[StringName] = [
	&"base", &"flight", &"crash", &"street", &"fort", &"radio_room", &"holding"]

var player: Player
var level: Level
var main: Node3D
## Story facts, such as flags[&"deck"] = &"spared".
var flags: Dictionary[StringName, Variant] = {}


## Every enemy within `reach` metres of a sound hears it. Table of distances: the
## weapons list in the design.
func noise(at: Vector3, reach: float) -> void:
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if e.global_position.distance_to(at) <= reach:
			e.hear(at)


## Builds something by path, for example make("weapons/m9_pistol"). Looks for a
## scene, then a script. Returns null, with a warning, if nobody has made it yet.
func make(path: String) -> Node3D:
	for end in [".tscn", ".gd"]:
		var full: String = "res://" + path + end
		if ResourceLoader.exists(full):
			var r := load(full)
			return r.instantiate() if r is PackedScene else r.new()
	push_warning("Nothing at res://%s yet" % path)
	return null


func has_level(id: StringName) -> bool:
	return ResourceLoader.exists("res://world/%s/%s.tscn" % [id, id])


## The next level in story order that exists.
func after(id: StringName) -> StringName:
	for i in range(ORDER.find(id) + 1, ORDER.size()):
		if has_level(ORDER[i]):
			return ORDER[i]
	return &"holding"


func go(id: StringName) -> void:
	main.change_level(id)
