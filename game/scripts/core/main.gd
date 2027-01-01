class_name Main
extends Node3D
## Starts the headset, makes the player once, and swaps levels around them.

const KIT := [["Ration", Vector3(-0.1, 0, -0.1)], ["Ration", Vector3(-0.1, 0, -0.03)],
	["Water bottle", Vector3(0.1, 0, -0.1)], ["Water bottle", Vector3(0.1, 0, 0.1)],
	["Bandage", Vector3(-0.1, 0, 0.1)]]

var level: Level
var player: Player
## Tests set these before adding the node.
var scripted := false
var first_level: StringName = &""

var _changing := false


func _ready() -> void:
	Game.main = self
	var xr := XRServer.find_interface("OpenXR")
	if not scripted and xr and xr.is_initialized():
		get_viewport().use_xr = true
		# Some of the dead listen to your real voice.
		OS.request_permission("RECORD_AUDIO")
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		xr.session_begun.connect(func() -> void: xr.display_refresh_rate = 72.0)
		xr.pose_recentered.connect(func() -> void: XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true))
	player = Player.new()
	player.tracked = not scripted
	add_child(player)
	Game.player = player
	player.fell.connect(_died)
	var knife := Knife.new()
	add_child(knife)
	var pack := Backpack.new()
	add_child(pack)
	player.give(knife, pack)
	# Heavy things low, quick things on top, the way the armory sergeant says.
	for k in KIT:
		var thing: Item = {"Ration": Props.ration, "Water bottle": Props.bottle, "Bandage": Props.bandage}[k[0]].call()
		add_child(thing)
		thing.global_position = pack.to_global(k[1])
		pack.stow(thing)
	_enter(first_level if first_level != &"" else Game.after(&""))


func change_level(id: StringName) -> void:
	if _changing:
		return
	_changing = true
	player.fade(1.0)
	await get_tree().create_timer(1.4).timeout
	_leave()
	_enter(id)
	player.fade(0.0)
	_changing = false


func _leave() -> void:
	# What is in your hands or on your back comes along. The rest stays behind.
	for h in player.hands:
		if h.gripping:
			h.gripping.release(h)
			h.gripping = null
		if h.item:
			h.item.reparent(self)
	if not player.pack.worn and player.pack.held_by == null:
		player.wear(player.pack)
	if level:
		remove_child(level)
		level.queue_free()
	for n in get_children():
		if n is Item and n.held_by == null and n != player.pack and n != player.knife:
			n.queue_free()
	if player.knife.held_by == null and not player.knife.has_meta("sheathed"):
		player._sheathe()


func _enter(id: StringName) -> void:
	level = (load("res://world/%s/%s.tscn" % [id, id]) as PackedScene).instantiate()
	add_child(level)
	Game.level = level
	level.finished.connect(func(next: StringName) -> void:
		change_level(next if next != &"" and Game.has_level(next) else Game.after(id)))
	player.place(level.start)
	level.begin(player)
	Gore.warm_up(player.camera)
	Game.level_changed.emit(id)


func _died() -> void:
	await get_tree().create_timer(2.5).timeout
	for h in player.hands:
		if h.gripping:
			h.gripping.release(h)
			h.gripping = null
	level.retry(player)
	player.place(level.start)
	player.revive()
