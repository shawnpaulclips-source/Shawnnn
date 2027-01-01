class_name Ammo
extends Weapon
## One loose round, or a box of them. Push a round into a magazine or a loading
## port with your other hand. Touching a box to either feeds rounds one by one.

## Which guns take it: 9mm, 556, 357, 308, 12g, flare, nail.
var kind: StringName
var count := 1
const BOX_OF: Dictionary[StringName, int] = {&"9mm": 50, &"556": 60, &"357": 30, &"308": 20, &"12g": 25, &"nail": 1, &"flare": 1}
const FILES: Dictionary[StringName, String] = {&"9mm": "round_9mm", &"556": "round_556", &"357": "round_357",
	&"308": "round_308", &"12g": "shell_12g", &"flare": "shell_flare", &"nail": "nail_strip"}
const NAMES: Dictionary[StringName, String] = {&"9mm": "9 mm", &"556": "5.56", &"357": ".357", &"308": ".308",
	&"12g": "12 gauge", &"flare": "Flare", &"nail": "Nails"}

var is_box := false
var _label: Label3D
var _wait := 0.0


static func one(of: StringName) -> Ammo:
	var a := Ammo.new()
	a.setup(of, false)
	return a


static func full_box(of: StringName) -> Ammo:
	var a := Ammo.new()
	a.setup(of, true)
	return a


func setup(of: StringName, boxed: bool) -> void:
	kind = of
	is_box = boxed
	if boxed:
		count = BOX_OF[of]
		build("ammo_box", NAMES[of] + " box", 0.5)
		_label = Label3D.new()
		_label.pixel_size = 0.0004
		_label.font_size = 48
		_label.outline_size = 0
		_label.modulate = Color(0.12, 0.08, 0.05)
		_label.position = Vector3(size.x * 0.5 + 0.0015, -0.012, 0)
		_label.rotation.y = PI / 2
		add_child(_label)
		_show()
	else:
		count = 15 if of == &"nail" else 1
		build(FILES[of], NAMES[of] + (" strip" if of == &"nail" else " round"), 0.05 if of == &"nail" else 0.02)
	add_to_group("ammo")
	grip_kind = &"palm" if boxed else &"pinch"
	grip_radius = 0.035 if boxed else 0.006


## Takes up to `want` rounds out. Empty rounds disappear, empty boxes stay as litter.
func take_out(want: int) -> int:
	var n := mini(want, count)
	count -= n
	if is_box:
		_show()
	elif count <= 0:
		if held_by is Hand:
			held_by.item = null
		held_by = null
		queue_free()
	return n


func _show() -> void:
	_label.text = "%s\n%d" % [NAMES[kind], count]
	if parts.has(&"Rounds"):
		parts[&"Rounds"].visible = count > 0


func _loose() -> Weapon:
	return Ammo.one(kind)


## Trigger on a held box: one round into the other hand, if it is empty.
func use() -> void:
	var o := other_hand()
	if not is_box or count <= 0 or o == null or o.item or o.gripping:
		return
	var r := _loose()
	world().add_child(r)
	r.global_position = o.global_position
	count -= 1
	_show()
	if o.is_fist():
		o.take(r)
	else:
		r.released(Vector3.ZERO, Vector3.ZERO)


## For guns and magazines: the ammunition of this kind in the other hand, when it
## is close enough to `port` and enough time has passed to feed another.
static func offered(to: Weapon, of: StringName, port: Vector3) -> Ammo:
	var o := to.other_hand()
	if o == null or not o.item is Ammo:
		return null
	var a: Ammo = o.item
	if a.kind != of or a.count <= 0 or a._wait > 0.0:
		return null
	if a.gap(port) > (0.035 if a.is_box else 0.045):
		return null
	a._wait = 0.28
	return a


func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	_wait = maxf(0.0, _wait - dt)


func strike(_hand: Hand, _dt: float) -> bool:
	return true
