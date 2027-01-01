class_name Talk
extends Node3D
## Plays spoken lines in order, moves the speaker's jaw and shows the words.
## Lines without a recording still show, for as long as they take to say.

const LINES := {
	"B01": ["Deck", "Hey. Hey! Boots on, sleeping beauty. They’re calling our names."],
	"B02": ["Deck", "Up top."],
	"B03": ["Deck", "Ow! Jesus. Save it for the bad guys."],
	"B04": ["Deck", "That was sad. My grandma hits harder."],
	"B05": ["Deck", "Cool. Just leave me hanging. I’ll remember that."],
	"B06": ["Deck", "You hear the windows rattle last night? That wasn’t thunder, man."],
	"B07": ["Deck", "Nobody in the mess hall is talking. You ever seen that? Nobody."],
	"B08": ["Vega", "Name’s on the list, hands on the counter. One rifle, one sidearm, one knife."],
	"B09": ["Vega", "Check the chamber. Every time. I don’t care who handed it to you."],
	"B10": ["Vega", "Rounds are on your left. Load your own magazines. I’m not your mother."],
	"B11": ["Vega", "Pack the heavy things low and the things you need fast on top. You’ll thank me in the dark."],
	"B12": ["Vega", "Take the extra water. Don’t write it down."],
	"B13": ["Deck", "She’s never given anybody extra anything."],
	"R01": ["Marsh", "At 0340 yesterday a single warhead went off over Halden Valley. We did not launch it."],
	"R02": ["Marsh", "Fort Halden sat eleven miles from the center. Four hundred people. We lost contact in nine minutes."],
	"R03": ["Marsh", "This is a flyover. You look, you record, you come home. You do not land."],
	"R04": ["Deck", "Sir, if nobody’s alive down there, who are we looking for?"],
	"R05": ["Marsh", "Movement, Specialist. We have been seeing movement."],
	"R06": ["Marsh", "If you go down, get to the Fort Halden radio room and call us on the red handset. Nobody else will come looking."],
	"R07": ["Deck", "“If you go down.” Did he just say “if you go down”?"],
	"F01": ["Tower", "Lantern Two, you are clear to lift. Wind is from the west. Stay out of the ash."],
	"F02": ["Hollis", "Lantern Two, lifting. Keep your hands in and your lunch down, folks."],
	"F03": ["Deck", "Okay, when we get back, you still owe me forty bucks."],
	"F04": ["Deck", "Look at that. The whole tree line’s just lying down. Like somebody combed it."],
	"F05": ["Hollis", "That’s the valley. Or it was. Masks on, please."],
	"F06": ["Hollis", "Warm up here. Anybody else warm?"],
	"F07": ["Deck", "There’s a guy on that road. He’s just standing there. Why’s he looking up at us?"],
	"F08": ["Radio", "This is an emergency broadcast. Stay inside. Do not open the door to people you know."],
	"F09": ["Deck", "Did that say people you know?"],
	"F10": ["Deck", "Hey. Are we going down? We’re not supposed to land."],
	"F11": ["Deck", "Hollis? Hey, Hollis, you’re dropping us. Hollis!"],
	"F12": ["Deck", "Oh God. His face. Oh God, his face is coming off on the stick!"],
	"F13": ["Tower", "Lantern Two, you are losing altitude. Lantern Two, respond."],
	"F14": ["Deck", "Grab something! Grab my hand! Don’t you let go of..."],
	"C01": ["Tower", "...tern Two... no signal... marking you lost..."],
	"C02": ["", "[wet breathing, behind the wreck]"],
	"C03": ["Deck", "F... fort... y..."],
	"C04": ["Deck", "[screams]"],
}
const COLORS := {"Deck": "ffd28a", "Vega": "a8d8b0", "Marsh": "c9cfe6", "Hollis": "b6d0e8", "Tower": "9fb4a4", "Radio": "d9a05a"}
## Voices that come through the headset.
const RADIO := ["Tower", "Hollis", "Radio"]

## The line being said now, or "".
var now := ""
## Everything said so far, in order.
var said: Array[String] = []
var speakers: Dictionary[String, Person] = {}

var _left := 0.0
var _speaker: Person
var _voice: AudioStreamPlayer3D
var _ear: AudioStreamPlayer
var _text: Label3D
var _hint: Label3D
var _hint_left := 0.0


func _ready() -> void:
	_voice = AudioStreamPlayer3D.new()
	_voice.unit_size = 5.0
	_voice.max_distance = 45.0
	add_child(_voice)
	if AudioServer.get_bus_index(&"Headset") < 0:
		AudioServer.add_bus()
		var bus := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, &"Headset")
		var high := AudioEffectHighPassFilter.new()
		high.cutoff_hz = 450.0
		var low := AudioEffectLowPassFilter.new()
		low.cutoff_hz = 3200.0
		var grit := AudioEffectDistortion.new()
		grit.drive = 0.25
		for e: AudioEffect in [high, low, grit]:
			AudioServer.add_bus_effect(bus, e)
	_ear = AudioStreamPlayer.new()
	_ear.bus = &"Headset"
	add_child(_ear)
	_text = _label(44, 0.0011)
	_hint = _label(36, 0.0010)
	_hint.modulate = Color(0.95, 0.93, 0.85)


func _label(size: int, pixel: float) -> Label3D:
	var l := Label3D.new()
	l.font_size = size
	l.pixel_size = pixel
	l.outline_size = 14
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.width = 1050.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.no_depth_test = true
	l.fixed_size = false
	l.shaded = false
	l.render_priority = 20
	l.outline_render_priority = 19
	l.top_level = true
	add_child(l)
	return l


## Starts a line and returns how long it lasts.
func start(id: String, volume_db := 0.0) -> float:
	var who: String = LINES[id][0]
	var words: String = LINES[id][1]
	now = id
	said.append(id)
	_speaker = speakers.get(who)
	var file := "res://audio/voice/%s.wav" % id
	var stream: AudioStream = load(file) if ResourceLoader.exists(file) else null
	_left = stream.get_length() + 0.15 if stream else 0.9 + words.length() * 0.052
	if stream:
		if who in RADIO:
			_ear.stream = stream
			_ear.volume_db = volume_db - 4.0
			_ear.play()
		else:
			_voice.stream = stream
			_voice.volume_db = volume_db
			_voice.play()
	_text.text = words
	_text.modulate = Color(COLORS.get(who, "ffffff"))
	return _left


func stop() -> void:
	_left = 0.0
	_voice.stop()
	_ear.stop()


func is_busy() -> bool:
	return _left > 0.0


## A short instruction, shown above the spoken words.
func hint(words: String, seconds := 7.0) -> void:
	_hint.text = words
	_hint_left = seconds


func _process(dt: float) -> void:
	_left = maxf(0.0, _left - dt)
	_hint_left = maxf(0.0, _hint_left - dt)
	if _left == 0.0:
		now = ""
	for p: Person in speakers.values():
		if is_instance_valid(p):
			p.talking = move_toward(p.talking, 1.0 if p == _speaker and _left > 0.2 else 0.0, dt * 8.0)
	if _speaker and is_instance_valid(_speaker) and _speaker.is_inside_tree():
		_voice.global_position = _speaker.head_position()
	_text.visible = _left > 0.0
	_hint.visible = _hint_left > 0.0
	var cam := get_viewport().get_camera_3d()
	if cam == null or not (_text.visible or _hint.visible):
		return
	# Hangs low in front and drifts after the head, so it never feels glued on.
	var ahead := -cam.global_basis.z
	ahead.y = clampf(ahead.y, -0.5, 0.35)
	ahead = ahead.normalized()
	for l: Label3D in [_text, _hint]:
		var want := cam.global_position + ahead * 1.7 + Vector3(0, -0.50 if l == _text else -0.26, 0)
		var far := l.global_position.distance_to(want)
		l.global_position = want if far > 1.5 else l.global_position.lerp(want, minf(1.0, dt * 4.0))
		var away := l.global_position - cam.global_position
		if away.length() > 0.1:
			l.global_basis = Basis.looking_at(away.normalized(), Vector3.UP)
