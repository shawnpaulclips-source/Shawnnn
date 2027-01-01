class_name MicEar
## How loud the real microphone is, 0..1. Stays at 0 when the project has no
## microphone input or the player said no to it.

static var _player: AudioStreamPlayer
static var _meter: AudioEffectCapture
static var _level := 0.0
static var _frame := -1
## Tests put a number here.
static var fake := -1.0


static func level(tree: SceneTree) -> float:
	if fake >= 0.0:
		return fake
	if not ProjectSettings.get_setting("audio/driver/enable_input", false):
		return 0.0
	if _player == null or not is_instance_valid(_player):
		_start(tree)
	if _frame == Engine.get_process_frames():
		return _level
	_frame = Engine.get_process_frames()
	var n := _meter.get_frames_available()
	if n > 0:
		var loud := 0.0
		for f in _meter.get_buffer(n):
			loud = maxf(loud, absf(f.x))
		_level = lerpf(_level, loud, 0.5)
	return _level


static func _start(tree: SceneTree) -> void:
	OS.request_permission("android.permission.RECORD_AUDIO")
	var bus := AudioServer.bus_count
	AudioServer.add_bus(bus)
	AudioServer.set_bus_name(bus, "MicEar")
	AudioServer.set_bus_mute(bus, true)
	_meter = AudioEffectCapture.new()
	AudioServer.add_bus_effect(bus, _meter)
	_player = AudioStreamPlayer.new()
	_player.stream = AudioStreamMicrophone.new()
	_player.bus = "MicEar"
	tree.root.add_child(_player)
	_player.play()
