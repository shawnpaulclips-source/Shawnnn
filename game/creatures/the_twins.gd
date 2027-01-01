class_name TheTwins
extends Enemy
## Ross and Cal, melted into each other at the shoulder, and sick of it. Cut the
## flesh between them. One of them thanks you.

signal parted(friend: Monster, foe: Monster)

const APART := 0.47
const TOUGH := 0.016
const ROW := [[0, "You are leaning again."], [1, "I am not leaning. YOU are leaning."],
	[0, "Every night he talks in his sleep."], [1, "We do not sleep, Ross."], [0, "Then what do you call it?"],
	[1, "Screaming, Ross. I call it screaming."], [0, "I want the left side."], [1, "I AM the left side."]]

var ross: Twin
var cal: Twin
var is_joined := true
var _cut := 0.0
var _flesh: MeshInstance3D
var _row := 0
var _pause := 1.0
var _asked := false
var _touch: Dictionary[int, bool] = {}


func _ready() -> void:
	super._ready()
	ross = _twin(&"twin_ross", -1.0)
	cal = _twin(&"twin_cal", 1.0)
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 24
	ball.rings = 12
	_flesh = MeshInstance3D.new()
	_flesh.mesh = ball
	_flesh.material_override = GoreLook.make(&"body", {"has_rest": false, "melt": 1.0, "corrosion": 0.5, "noise_tex": ZombieModel.noise(), "grain_scale": 1.4})
	_flesh.top_level = true
	add_child(_flesh)


func _twin(title: StringName, side: float) -> Twin:
	var t := Twin.new()
	t.shape = title
	t.pair = self
	t.target = target
	t.position = Vector3(APART * 0.5 * side, 0, 0)
	t.died.connect(func() -> void:
		if is_dead():
			died.emit())
	add_child(t)
	t.top_level = true
	return t


func is_dead() -> bool:
	return ross.is_dead() and cal.is_dead()


func is_calm() -> bool:
	return ross.is_calm() and cal.is_calm()


func head_position() -> Vector3:
	return ross.head_position().lerp(cal.head_position(), 0.5)


func bridge() -> Array[Vector3]:
	return [ross.sim.pos[&"LeftUpperArm"], cal.sim.pos[&"RightUpperArm"]]


func _physics_process(dt: float) -> void:
	if not is_joined:
		return
	var b := bridge()
	var middle := b[0].lerp(b[1], 0.5) + Vector3(0, -0.06, 0)
	var along := b[1] - b[0]
	var x := along.normalized() if along.length() > 0.01 else Vector3.RIGHT
	var y := (Vector3.UP - x * x.y).normalized()
	var thin := 1.0 - 0.45 * clampf(_cut / TOUGH, 0.0, 1.0)
	_flesh.global_transform = Transform3D(Basis(x * (along.length() + 0.26), y * 0.36 * thin, x.cross(y) * 0.20 * thin), middle)
	# They cannot walk apart, and the stronger one drags the other.
	var off := (cal.global_position - ross.global_position) * Vector3(1, 0, 1)
	var side := ross.global_basis.x
	var fix := (side * APART - off) * 0.5
	if ross.is_dead() or cal.is_dead():
		var alive := cal if ross.is_dead() else ross
		var other := ross if ross.is_dead() else cal
		if not alive.is_dead():
			other.sim.push(&"UpperChest", (alive.sim.pos[&"UpperChest"] - other.sim.pos[&"UpperChest"]) * 1.5, dt)
	else:
		ross.global_position -= fix * minf(1.0, dt * 8.0)
		cal.global_position += fix * minf(1.0, dt * 8.0)
		cal._heading = lerp_angle(cal._heading, ross._heading, minf(1.0, dt * 6.0))
	_argue(dt)


func _argue(dt: float) -> void:
	if not (ross.is_calm() and cal.is_calm()) or ross.is_dead() or cal.is_dead() or not (ross._met or cal._met):
		return
	_pause -= dt
	if _pause > 0.0 or ross.speech.busy() or cal.speech.busy():
		return
	_pause = 0.5
	if _row == 4 and not _asked:
		_asked = true
		ross.say("You. With the knife. Cut him off me.")
		cal.say("Cut HIM off ME.")
		for t: Twin in [ross, cal]:
			t.point_at = bridge()[0]
			t.do(&"point", 4.0)
		_pause = 4.0
		return
	var line: Array = ROW[_row % ROW.size()]
	_row += 1
	([ross, cal][line[0]] as Twin).say(line[1], 1.0)


func blade(source: int, base_was: Vector3, tip_was: Vector3, base: Vector3, tip: Vector3, _dt: float) -> float:
	if not is_joined:
		return 0.0
	var b := bridge()
	var inside := b[0].distance_to(b[1])
	var c := Geometry3D.get_closest_points_between_segments(base, tip, b[0], b[1])
	# Only the part that belongs to neither of them.
	var t := c[1].distance_to(b[0]) / maxf(0.01, inside)
	if c[0].distance_to(c[1]) > 0.15 or inside < 0.02 or t < 0.02 or t > 0.98:
		_touch.erase(source)
		return 0.0
	if not _touch.has(source):
		_touch[source] = true
		Sfx.play(&"knife_slice", c[0])
		Gore.spray(c[0], Vector3.UP, 0.5)
	_cut += (base.lerp(tip, 0.5) - base_was.lerp(tip_was, 0.5)).length() * 0.16
	if _cut >= TOUGH * 4.0:
		part(c[0])
	return 0.8


## The one on your side of the cut is free, and grateful. The other is not.
func part(at: Vector3) -> void:
	if not is_joined:
		return
	is_joined = false
	_flesh.visible = false
	Sfx.play(&"flesh_tear", at, 4.0)
	Gore.spray(at, Vector3.UP, 1.0)
	Gore.pool(Vector3(at.x, global_position.y, at.z))
	for t: Twin in [ross, cal]:
		t.pair = null
		var arm := &"LeftUpperArm" if t == ross else &"RightUpperArm"
		if not t.is_dead():
			t._add_wound(arm, t.model.rest[arm], t.model.rest[arm] + Vector3(0, -0.12, 0), 0.03, 0.6)
	var you := target.global_position if target else at
	var friend := ross if ross.global_position.distance_to(you) <= cal.global_position.distance_to(you) else cal
	var foe := cal if friend == ross else ross
	if not friend.is_dead() and friend.mood != Monster.Mood.HOSTILE:
		friend.forgiving_until = friend._t + 2.5
		friend.set_mood(Monster.Mood.FRIEND)
		friend.say("Oh. Oh, that is quiet. Thank you.")
		friend.walk_to = friend.global_position + (friend.global_position - foe.global_position).normalized() * 1.5
	if not foe.is_dead():
		foe.say("Come back. COME BACK. You do not get to leave!")
		foe.turn_on_you()
	Game.flags[&"the_twins"] = friend.shape
	parted.emit(friend, foe)


## Hurt one and you have hurt both.
func provoked(by: Twin) -> void:
	for t: Twin in [ross, cal]:
		if t != by and not t.is_dead() and t.mood != Monster.Mood.HOSTILE:
			t.say("Now look what you did.")
			t.turn_on_you()
