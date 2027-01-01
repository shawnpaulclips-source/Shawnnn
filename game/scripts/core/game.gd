extends Node
## Holds what outlives a level: the player, the story so far, and how to move on.

signal level_changed(id: StringName)
## The player slept or the story moved on. Zombies get smarter from here.
signal day_started(day: int)

## Play order. Each id is a scene at res://world/<id>/<id>.tscn whose root
## extends Level. Ids without a scene yet are skipped.
const ORDER: Array[StringName] = [
	&"base", &"flight", &"crash", &"street", &"fort", &"radio_room", &"holding"]

var player: Player
var level: Level
var main: Node3D
## Story facts, such as flags[&"deck"] = &"spared".
var flags: Dictionary[StringName, Variant] = {}
## The shared day count, from 1. Lives in flags so a new run starts over with the rest.
var day: int:
	get:
		return flags.get(&"day", 1)


const SLOW := 0.3
## Real seconds of slow motion when full, and to fill back up.
const SLOW_SECONDS := 6.0
const SLOW_REFILL := 18.0

## 1 full, 0 empty.
var slow_left := 1.0
var is_slow := false


## Slows the world but not your head or hands. Physics still steps 72 times a real
## second, each step covering less world time.
func set_slow(on: bool) -> void:
	on = on and slow_left > 0.05
	if on == is_slow:
		return
	is_slow = on
	Engine.time_scale = SLOW if on else 1.0
	AudioServer.playback_speed_scale = 0.55 if on else 1.0
	if player:
		Sfx.play(&"slowmo_in" if on else &"slowmo_out", player.camera.global_position, -4.0, 0.0)


func _process(dt: float) -> void:
	var real := dt / Engine.time_scale
	slow_left = clampf(slow_left + (-real / SLOW_SECONDS if is_slow else real / SLOW_REFILL), 0.0, 1.0)
	if slow_left == 0.0:
		set_slow(false)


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


## Call when the player wakes up after a night. Nothing else changes the day.
func next_day() -> void:
	flags[&"day"] = day + 1
	day_started.emit(day)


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
