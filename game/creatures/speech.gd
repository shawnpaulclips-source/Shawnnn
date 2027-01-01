class_name Speech
extends Label3D
## Words that float over whoever is talking and turn to face you. Lines queue up.
## When res://audio/voice/<id>.wav exists for a line's id, it plays too.

signal said(id: StringName)

var speaking := false
var _queue: Array[Dictionary] = []
var _left := 0.0
var _voice: AudioStreamPlayer3D
var _murmur := 0.0


func _ready() -> void:
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	font_size = 40
	pixel_size = 0.0011
	outline_size = 14
	width = 620.0
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	modulate = Color(0.93, 0.90, 0.80, 0.0)
	outline_modulate = Color(0.03, 0.02, 0.02, 0.0)
	render_priority = 20
	outline_render_priority = 19
	_voice = AudioStreamPlayer3D.new()
	add_child(_voice)


func say(line: String, id: StringName = &"") -> void:
	if line != "" and _queue.size() < 4:
		_queue.append({"text": line, "id": id})


func hush() -> void:
	_queue.clear()
	_left = 0.0


func busy() -> bool:
	return _left > 0.0 or not _queue.is_empty()


func _process(dt: float) -> void:
	if _left <= 0.0 and not _queue.is_empty():
		var next: Dictionary = _queue.pop_front()
		text = next.text
		_left = clampf(1.0 + text.length() * 0.055, 1.6, 7.0)
		var path := "res://audio/voice/%s.wav" % next.id
		if next.id != &"" and ResourceLoader.exists(path):
			_voice.stream = load(path)
			_voice.play()
			_left = _voice.stream.get_length() + 0.3
		said.emit(next.id)
	_left -= dt
	speaking = _left > 0.35
	_murmur -= dt
	if speaking and not _voice.playing and _murmur <= 0.0 and not text.begins_with("["):
		_murmur = randf_range(1.6, 2.6)
		Sfx.play(&"zombie_idle", global_position, -14.0, 0.2)
	var show := clampf(_left * 4.0, 0.0, 1.0)
	modulate.a = move_toward(modulate.a, show, dt * 6.0)
	outline_modulate.a = modulate.a * 0.85
	visible = modulate.a > 0.01
