class_name WLItems
## Everything worth finding in a dead town. Each call makes a fresh one.
## Food carries metadata `eat`: what a whole one does to each meter, and how
## many seconds it takes.

const CAN_KINDS: Array[Array] = [
	["Beans", 30.0, 2.0, 0.55], ["Peaches", 16.0, 16.0, 1.35], ["Dog food", 24.0, 2.0, 0.7],
	["Nails", 0.0, 0.0, 2.1], ["Soup", 20.0, 12.0, 1.1]]


static func food(i: Item, food_kind: String, eat: Dictionary) -> Item:
	i.add_to_group("food")
	i.set_meta("food_kind", food_kind)
	i.set_meta("eat", eat)
	return i


static func _shell(title: String, size: Vector3, mass: float) -> Item:
	var i := Item.new()
	i.title = title
	i.size = size
	i.mass = mass
	i.box(size)
	return i


static func make(what: StringName) -> Item:
	match what:
		&"water":
			return food(Props.bottle(), "water", {"thirst": 50.0, "time": 4.0, "vessel": true})
		&"dirty_water":
			return dirty_water()
		&"ration":
			return food(Props.ration(), "ration", {"hunger": 45.0, "thirst": -4.0, "time": 5.0})
		&"bandage":
			return Props.bandage()
		&"can":
			return WLCan.new()
		&"chocolate":
			return chocolate()
		&"soda":
			return soda()
		&"treat":
			return treat()
		&"tablets":
			return pills("Radiation tablets", Color(0.75, 0.62, 0.12), {"rad": -35.0, "time": 1.2})
		&"painkillers":
			return pills("Painkillers", Color(0.5, 0.1, 0.08), {"blood": 25.0, "time": 1.2})
		&"filter":
			return filter()
		&"mask":
			return mask()
		&"flashlight":
			return Flashlight.new()
		&"magazine":
			return Props.magazine()
		&"chalk":
			return WLChalk.new()
		&"fuel":
			return fuel()
		&"chair":
			return chair()
		&"photo":
			return WLPhoto.new()
		&"key":
			return key("Safe key")
		&"pot":
			return pot()
	push_warning("No item called %s" % what)
	return Props.ration()


static func dirty_water() -> Item:
	var i := _shell("Cloudy water", Vector3(0.075, 0.24, 0.075), 0.7)
	var glass := Props._mat(Color(0.34, 0.27, 0.12, 0.8), 0.1)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	Props._add(i, Props._can(0.036, 0.16), glass, Vector3(0, -0.035, 0))
	Props._add(i, Props._can(0.036, 0.05, 0.013), glass, Vector3(0, 0.07, 0))
	Props._add(i, Props._can(0.015, 0.02), Props._mat(Color(0.5, 0.06, 0.04)), Vector3(0, 0.105, 0))
	return food(i, "water", {"thirst": 40.0, "rad": 14.0, "time": 4.0, "vessel": true, "dirty": true})


static func chocolate() -> Item:
	var i := _shell("Chocolate bar", Vector3(0.05, 0.015, 0.14), 0.1)
	Props._add(i, Props._box(0.05, 0.012, 0.14), Props._mat(Color(0.28, 0.05, 0.06), 0.35), Vector3.ZERO)
	Props._add(i, Props._box(0.052, 0.013, 0.05), Props._mat(Color(0.7, 0.55, 0.2), 0.3, 0.6), Vector3(0, 0, 0.02))
	return food(i, "ration", {"hunger": 12.0, "time": 1.5})


static func soda() -> Item:
	var i := _shell("Warm soda", Vector3(0.066, 0.12, 0.066), 0.36)
	Props._add(i, Props._can(0.032, 0.108), Props._mat(Color(0.55, 0.16, 0.05), 0.3, 0.5), Vector3.ZERO)
	Props._add(i, Props._can(0.032, 0.008, 0.026), Props._mat(Color(0.6, 0.6, 0.58), 0.25, 0.9), Vector3(0, 0.057, 0))
	return food(i, "water", {"thirst": 24.0, "hunger": 6.0, "time": 2.5})


static func treat() -> Item:
	var i := _shell("Dog treat", Vector3(0.03, 0.025, 0.1), 0.05)
	var m := Props._mat(Color(0.5, 0.33, 0.16), 0.95)
	Props._add(i, Props._can(0.009, 0.07), m, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	for z: float in [-0.04, 0.04]:
		for x: float in [-0.009, 0.009]:
			var s := SphereMesh.new()
			s.radius = 0.012
			s.height = 0.024
			s.radial_segments = 8
			s.rings = 4
			Props._add(i, s, m, Vector3(x, 0, z))
	return food(i, "treat", {"hunger": 4.0, "time": 1.0})


static func pills(title: String, color: Color, eat: Dictionary) -> Item:
	var i := _shell(title, Vector3(0.045, 0.085, 0.045), 0.06)
	Props._add(i, Props._can(0.021, 0.06), Props._mat(color, 0.3), Vector3(0, -0.01, 0))
	Props._add(i, Props._can(0.0213, 0.03), Props._mat(Color(0.8, 0.78, 0.7)), Vector3(0, -0.012, 0))
	Props._add(i, Props._can(0.022, 0.02), Props._mat(Color(0.85, 0.85, 0.82)), Vector3(0, 0.032, 0))
	i.set_meta("eat", eat)
	return i


static func filter() -> Item:
	var i := _shell("Mask filter", Vector3(0.09, 0.05, 0.09), 0.2)
	Props._add(i, Props._can(0.044, 0.04), Props._mat(Color(0.2, 0.23, 0.18), 0.6), Vector3.ZERO)
	Props._add(i, Props._can(0.03, 0.05), Props._mat(Color(0.06, 0.06, 0.06)), Vector3.ZERO)
	return i


static func mask() -> Item:
	var i := _shell("Gas mask", Vector3(0.18, 0.2, 0.14), 0.7)
	var rubber := Props._mat(Color(0.07, 0.075, 0.065), 0.75)
	var s := SphereMesh.new()
	s.radius = 0.085
	s.height = 0.2
	s.radial_segments = 16
	s.rings = 8
	Props._add(i, s, rubber, Vector3.ZERO)
	for x: float in [-0.035, 0.035]:
		Props._add(i, Props._can(0.028, 0.02), Props._mat(Color(0.3, 0.29, 0.25), 0.3, 0.8), Vector3(x, 0.03, -0.073), Vector3(PI / 2, 0, 0))
		Props._add(i, Props._can(0.024, 0.022), Props._mat(Color(0.04, 0.06, 0.05), 0.05, 0.2), Vector3(x, 0.03, -0.074), Vector3(PI / 2, 0, 0))
	Props._add(i, Props._can(0.034, 0.06), Props._mat(Color(0.2, 0.23, 0.18)), Vector3(0, -0.05, -0.09), Vector3(PI / 2, 0, 0))
	return i


static func fuel() -> Item:
	var i := _shell("Fuel can", Vector3(0.17, 0.42, 0.34), 9.0)
	var red := Props._mat(Color(0.38, 0.07, 0.04), 0.5, 0.3)
	Props._add(i, Props._box(0.16, 0.34, 0.33), red, Vector3(0, -0.03, 0))
	for x: float in [-0.055, 0.0, 0.055]:
		Props._add(i, Props._box(0.018, 0.02, 0.16), red, Vector3(x, 0.19, 0.02))
	Props._add(i, Props._can(0.022, 0.06), Props._mat(Color(0.1, 0.1, 0.1)), Vector3(0, 0.17, -0.13), Vector3(0.5, 0, 0))
	return i


## Heavy enough to hold a door shut.
static func chair() -> Item:
	var i := _shell("Chair", Vector3(0.42, 0.9, 0.42), 5.0)
	var wood := Props._mat(Color(0.27, 0.17, 0.1), 0.8)
	Props._add(i, Props._box(0.42, 0.035, 0.42), wood, Vector3(0, 0.0, 0))
	for x: float in [-0.185, 0.185]:
		Props._add(i, Props._box(0.04, 0.45, 0.04), wood, Vector3(x, -0.225, 0.185))
		Props._add(i, Props._box(0.04, 0.9, 0.04), wood, Vector3(x, 0.0, -0.185))
	for y: float in [0.2, 0.32, 0.42]:
		Props._add(i, Props._box(0.36, 0.05, 0.018), wood, Vector3(0, y, -0.185))
	return i


static func key(title: String) -> Item:
	var i := _shell(title, Vector3(0.03, 0.012, 0.075), 0.03)
	var brass := Props._mat(Color(0.6, 0.42, 0.14), 0.3, 0.9)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.008
	ring.outer_radius = 0.014
	Props._add(i, ring, brass, Vector3(0, 0, 0.026))
	Props._add(i, Props._box(0.005, 0.004, 0.045), brass, Vector3(0, 0, -0.008))
	Props._add(i, Props._box(0.013, 0.004, 0.012), brass, Vector3(0.006, 0, -0.026))
	return i


static func pot() -> Item:
	var i := _shell("Cooking pot", Vector3(0.24, 0.14, 0.24), 0.9)
	var iron := Props._mat(Color(0.16, 0.15, 0.14), 0.5, 0.7)
	iron.cull_mode = BaseMaterial3D.CULL_DISABLED
	var c := Props._can(0.11, 0.12)
	c.cap_top = false
	Props._add(i, c, iron, Vector3.ZERO)
	Props._add(i, Props._box(0.025, 0.012, 0.16), iron, Vector3(0, 0.04, 0.18))
	return i


## Words on paper, for letters, notes and lists.
static func note(text: String, title := "Note") -> Item:
	var i := _shell(title, Vector3(0.15, 0.006, 0.2), 0.02)
	Props._add(i, Props._box(0.15, 0.002, 0.2), Props._mat(Color(0.62, 0.56, 0.42), 1.0), Vector3.ZERO)
	var l := Label3D.new()
	l.text = text
	l.font_size = 40
	l.pixel_size = 0.00024
	l.outline_size = 0
	l.modulate = Color(0.08, 0.05, 0.04)
	l.shaded = true
	l.double_sided = false
	l.width = 560.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position.y = 0.002
	l.rotation.x = -PI / 2
	l.visibility_range_end = 4.0
	i.add_child(l)
	return i
