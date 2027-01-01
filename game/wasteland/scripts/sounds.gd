class_name WLSounds
## Fills gaps in the shared sound bank with rough stand-ins, and plays sounds
## that come from a place.

const DIR := "res://wasteland/sfx/"


static func fill() -> void:
	for f in ResourceLoader.list_directory(DIR):
		if f.ends_with(".wav"):
			var name := StringName(f.get_basename())
			if not Sfx._bank.has(name):
				Sfx._bank[name] = [load(DIR + f)]


static func at(name: StringName, parent: Node3D, volume_db := 0.0, reach := 18.0, play := true) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.unit_size = 2.5
	p.max_distance = reach
	p.volume_db = volume_db
	if Sfx._bank.has(name):
		p.stream = Sfx._bank[name][0]
		if p.stream is AudioStreamOggVorbis:
			p.stream.loop = true
	parent.add_child(p)
	if play:
		p.play.call_deferred()
	return p
