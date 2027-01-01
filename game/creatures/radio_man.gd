class_name RadioMan
extends Monster
## Fused to his headset. He can only repeat what he has overheard. Loud sounds
## are agony. Give him some quiet and he will listen to the whole valley for you.

const CHATTER := ["\"...say again, you are breaking up...\"", "\"...this is Kestrel Two, we are going down, we are...\"",
	"\"...mum, if you get this, I am fine...\"", "\"...weather for the weekend: clear skies...\"", "\"...do not approach the lights...\""]

var _noise := 0.0
var _quiet := 0.0
var _chat := 3.0
var _scan := 6.0
var _handset := Speech.new()


func _init() -> void:
	shape = &"radio_man"
	stoop = 0.22
	shaky = 1.0
	fast = 0.9
	gore_look = {"corrosion": 0.4}
	lines_hurt = ["\"...taking fire, taking fire...\"", "\"...weapons free. I say again, weapons free...\""]


func _ready() -> void:
	super._ready()
	add_child(_handset)
	_handset.top_level = true
	_handset.font_size = 30
	_handset.modulate = Color(0.6, 0.9, 0.55, 0)


func on_meet(_bloody: bool) -> void:
	do(&"clutch", 3.0)
	say("\"...unknown station, unknown station, identify...\"")
	say("\"...keep the noise down. People are trying to sleep...\"")


## Every bang goes straight through the headset.
func hear(at: Vector3) -> void:
	super.hear(at)
	if mood == Mood.HOSTILE or mode == Mode.DEAD:
		return
	_quiet = 0.0
	_noise += 1.0
	do(&"clutch", 3.0)
	Sfx.play(&"ear_ringing", head_position(), -12.0)
	if mood != Mood.FRIEND and _noise >= 3.0:
		say("\"...LOUD AND CLEAR. LOUD AND CLEAR. LOUD...\"")
		turn_on_you()
	else:
		say("\"...cease, cease, CEASE transmission...\"", 3.0)


func on_calm(p: Player, dt: float) -> void:
	_noise = maxf(0.0, _noise - dt * 0.04)
	_chat -= dt
	var near := p.global_position.distance_to(global_position)
	if mood != Mood.FRIEND:
		var loud := MicEar.level(get_tree())
		if loud > 0.35 and near < 8.0:
			hear(p.global_position)
		if near < 7.0:
			_quiet += dt
		if _quiet > 9.0:
			say("\"...good. Good. Hold that...\"", 60.0)
		if _quiet > 20.0:
			set_mood(Mood.FRIEND)
			say("\"...signal is five by five. Welcome to the net...\"")
			say("\"...I will be your eyes. Out...\"")
			do(&"salute", 2.5)
			return
	elif near > 8.0 or not speech.busy():
		_watch_the_valley(p, dt)
	if _chat <= 0.0 and not speech.busy():
		_chat = randf_range(9.0, 16.0)
		say(CHATTER.pick_random(), 30.0)
	if gesture == &"idle" and fposmod(_t, 11.0) < 3.0:
		do(&"clutch", 1.0)


## Warns you about groups of the dead and which way they are.
func _watch_the_valley(p: Player, dt: float) -> void:
	_scan -= dt
	if _scan > 0.0:
		return
	_scan = 14.0
	var n := 0
	var middle := Vector3.ZERO
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if e != self and not e.is_dead() and not e.is_in_group("companion") and not e is Monster and not e.is_in_group("rats"):
			var d := e.global_position.distance_to(p.global_position)
			if d < 60.0 and d > 4.0:
				n += 1
				middle += e.global_position
	if n < 3:
		return
	var to := middle / n - p.global_position
	var ways := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
	var way: String = ways[posmod(roundi(atan2(to.x, -to.z) / (PI / 4.0)), 8)]
	tell("\"...%s contacts, moving, %d metres %s of you...\"" % ["multiple" if n < 8 else "a whole lot of", roundi(to.length() / 5.0) * 5, way], p)


## Through the radio when you are away, out loud when you are beside him.
func tell(line: String, p: Player) -> void:
	if p.global_position.distance_to(global_position) < 8.0:
		say(line, 10.0)
		return
	Sfx.play(&"answering_beep", p.camera.global_position, -16.0)
	_handset.say(line)


func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if target is Player and _handset.busy():
		var c: Node3D = target.camera
		_handset.global_position = c.global_position + c.global_basis * Vector3(-0.22, -0.26, -0.9)


func on_threat(_p: Player) -> void:
	do(&"cower", 1.0)
	say("\"...friendlies, friendlies, check your fire...\"", 7.0)


func on_five(_p: Player) -> void:
	say("\"...solid copy...\"", 4.0)


func hand_lost_line() -> String:
	return "\"...we have lost the right antenna...\""
