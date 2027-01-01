extends Node
## Plays a random variation of a named sound. Missing names are silent, so audio
## can land in any order. Files: res://audio/sfx/<name>_NN.wav or <name>.ogg

const DIR := "res://audio/sfx/"
const VOICES := 20

var played: Dictionary[StringName, int] = {}
var _bank: Dictionary[StringName, Array] = {}
var _pool: Array[AudioStreamPlayer3D] = []
var _next := 0


func _ready() -> void:
	for f in ResourceLoader.list_directory(DIR):
		if not (f.ends_with(".wav") or f.ends_with(".ogg")):
			continue
		var stem := f.get_basename()
		var cut := stem.rfind("_")
		if cut > 0 and stem.substr(cut + 1).is_valid_int():
			stem = stem.substr(0, cut)
		if not _bank.has(stem):
			_bank[StringName(stem)] = []
		var s: AudioStream = load(DIR + f)
		if s is AudioStreamOggVorbis:
			s.loop = stem.ends_with("_loop")
		_bank[StringName(stem)].append(s)
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 3.0
		p.max_distance = 30.0
		add_child(p)
		_pool.append(p)


func play(sound: StringName, at: Vector3, volume_db := 0.0, pitch_spread := 0.08) -> void:
	played[sound] = played.get(sound, 0) + 1
	if not _bank.has(sound):
		return
	var p := _pool[_next]
	_next = (_next + 1) % VOICES
	p.stream = _bank[sound].pick_random()
	p.global_position = at
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - pitch_spread, 1.0 + pitch_spread)
	p.play()


func loop(sound: StringName, parent: Node, volume_db := 0.0) -> void:
	if not _bank.has(sound):
		return
	var p := AudioStreamPlayer.new()
	p.stream = _bank[sound][0]
	p.volume_db = volume_db
	parent.add_child(p)
	p.play()
