class_name WLStreet
extends WLLevel
## The housing street outside Fort Halden. Six houses, and how the people in each
## of them died.

const BURNT := Color(0.16, 0.14, 0.13)
const PALE := Color(1.25, 1.2, 1.1)
const WEST := -9.0
const EAST := 9.0

var cake: Node3D
var cake_touched := false
var guests: Array[Dictionary] = []
var cleaner: Dictionary
var wires: Array[Dictionary] = []
var pit := Rect2()
var pit_open := false
var pit_lid: StaticBody3D
var safe: WLOpenable
var table_chairs: Array[Node3D] = []
var chairs_moved := false
var been_near_table := false
var boots_dirty := true
var _mat_time := 0.0
var _safe_spot := Transform3D.IDENTITY
var _houses: Array[WLHouse] = []
var _arrived := false


func build() -> void:
	here = "STREET"
	storms = true
	ground_heat = 0.02
	area = Rect2(-26, -116, 52, 96)
	start = Transform3D(Basis.IDENTITY, Vector3(0, 0, -27))
	_safe_spot = start
	_ground()
	_boarded(WLHouse.new(self, &"boarded", Vector3(WEST, 0, -42), PI / 2))
	_party(WLHouse.new(self, &"party", Vector3(EAST, 0, -44), -PI / 2))
	_prepper(WLHouse.new(self, &"prepper", Vector3(WEST, 0, -62), PI / 2))
	_quiet(WLHouse.new(self, &"quiet", Vector3(EAST, 0, -64), -PI / 2))
	_burnt_out(WLHouse.new(self, &"burnt", Vector3(WEST, 0, -82), PI / 2))
	_garden(WLHouse.new(self, &"garden", Vector3(EAST, 0, -84), -PI / 2))
	_road_dead()
	_make_crowd()


func begin(player: Player) -> void:
	super.begin(player)
	survival.objective = "N  FORT HALDEN 90m"
	if not _arrived:
		_arrived = true
		get_tree().create_timer(3.0).timeout.connect(func() -> void:
			say("", "", "Smoke behind you. A road ahead.\nFort Halden has the only phone that still works."))


func safe_start() -> Transform3D:
	return _safe_spot


# --- Outside ------------------------------------------------------------------

func _ground() -> void:
	b.xf = Transform3D.IDENTITY
	b.chunk = &"ground"
	b.rooms = []
	var floors: Array[Rect2] = [Rect2(-3.2, -125, 6.4, 103)]
	for z: float in [-42.0, -62.0, -82.0]:
		floors.append(Rect2(-18, z - 5, 9, 10))
	for z: float in [-44.0, -64.0, -84.0]:
		floors.append(Rect2(9, z - 5, 9, 10))
	b.slab(Rect2(-34, -125, 68, 103), 0.0, 0.3, &"ash", floors, Color(0.95, 0.9, 0.85, 1.0), 2.6, &"", 7.0)
	b.slab(Rect2(-3.2, -125, 6.4, 103), 0.0, 0.3, &"asphalt", [], Color(1, 1, 1, 0.85), 3.2, &"", 6.0)
	# Cracked kerbs and what is left of the centre line.
	for k in 15:
		if k % 4 != 2:
			b.box(Vector3(0, 0.004, -28 - k * 6.0), Vector3(0.12, 0.006, 2.2), &"plaster", Color(1.2, 1.1, 0.6, 0.8), Basis(Vector3.UP, 0.01 * k), false)
		for x: float in [-3.3, 3.3]:
			b.box(Vector3(x, 0.03, -25 - k * 6.0), Vector3(0.22, 0.1, 5.6), &"concrete", Color(0.9, 0.9, 0.9, 0.95), Basis(Vector3.UP, sin(k * 3.0 + x) * 0.012), false)
	# Hills of ash keep you in the valley.
	for k in 26:
		var s := -1.0 if k % 2 else 1.0
		var z := -22.0 - (k / 2) * 8.0
		b.ball(Vector3(s * (31.0 + sin(k * 2.0) * 2.0), -1.0, z), Vector3(8.0, 4.2 + sin(k * 1.7) * 1.4, 7.0), &"ash",
			Color(0.62, 0.56, 0.52, 1.0), Basis(Vector3.UP, k), 7, 12, 0.05)
	for s: float in [-1.0, 1.0]:
		b.collide(Vector3(s * 25.5, 2, -72), Vector3(1, 4, 110))
	b.collide(Vector3(0, 2, -21.5), Vector3(60, 4, 1))
	b.collide(Vector3(0, 2, -117), Vector3(60, 4, 1))
	b.chunk = &"street"
	var rn := RandomNumberGenerator.new()
	rn.seed = 4
	for k in 8:
		var z := -30.0 - k * 11.5
		WLFurniture.pole(b, Vector3(-4.6 if k % 2 else 4.6, 0, z), 0.0, rn.randf_range(-0.14, 0.14))
	for k in 16:
		var s := -1.0 if k % 2 else 1.0
		# The blast laid every tree down the same way, away from the north.
		WLFurniture.dead_tree(b, Vector3(s * rn.randf_range(20.5, 24.0), 0, -26 - k * 5.6), rn.randf_range(3.0, 5.0), k + 1, k % 3 == 0)
	WLFurniture.car(b, Vector3(-1.9, 0, -36), 0.25, Color(0.85, 0.42, 0.34, 0.6))
	WLFurniture.car(b, Vector3(2.1, 0, -54), 2.9, Color(0.5, 0.62, 0.72, 0.6))
	WLFurniture.car(b, Vector3(-0.6, 0, -73), 1.25, Color(0.55, 0.5, 0.48, 0.95), true)
	WLFurniture.car(b, Vector3(2.0, 0, -98), 0.1, Color(0.75, 0.75, 0.55, 0.6))
	WLFurniture.rubble(b, Vector3(-4.0, 0, -71.0), 1.6, 26, &"brick", 3)
	WLFurniture.rubble(b, Vector3(4.6, 0, -94.0), 1.3, 18, &"concrete", 5)
	for z: float in [-51.5, -53.0]:
		WLFurniture.barrel(b, Vector3(4.2, 0, z), Color(0.95, 0.8, 0.2, 0.5), true)
	hot.append({"at": Vector3(4.2, 0.5, -52.2), "radius": 5.0, "rate": 1.6})
	hot.append({"at": Vector3(-0.6, 0.5, -73), "radius": 5.5, "rate": 1.1})
	# A fire in a drum, for cooking and for company.
	WLFurniture.barrel(b, Vector3(-4.4, 0, -51.0), Color(0.7, 0.45, 0.3, 0.9))
	var fire := WLFixtures.Campfire.new()
	fire.position = Vector3(-4.4, 0.92, -51.0)
	add_child(fire)
	loose(WLItems.make(&"pot"), Vector3(-5.2, 0.08, -50.6))
	# The road sign at the far end.
	for x: float in [-1.0, 1.0]:
		b.can(Vector3(5.0 + x, 0, -106), 0.05, 2.6, &"metal", Color(1, 1, 1, 0.4), true, -1.0, 6)
	b.box(Vector3(5.0, 2.1, -105.95), Vector3(2.8, 1.1, 0.05), &"paint", Color(0.8, 1.05, 0.7, 0.6), Basis.IDENTITY, false)
	sign_text("FORT HALDEN\nRESTRICTED AREA", Vector3(5.0, 2.2, -105.91), 0.0, 130, Color(0.85, 0.83, 0.7))
	sign_text("DO NOT OPEN THE DOOR\nTO PEOPLE YOU KNOW", Vector3(5.0, 1.72, -105.90), 0.0, 52, Color(0.5, 0.02, 0.02))


func _road_dead() -> void:
	b.xf = Transform3D.IDENTITY
	b.rooms = []
	b.chunk = &"street_dead"
	b.ranges[&"street_dead"] = 40.0
	WLBodies.add(b, Vector3(0.9, 0, -32.5), 2.6, &"down", &"burnt", 1)
	WLBodies.add(b, Vector3(-3.4, 0, -38.8), 1.2, &"curled", &"burnt", 2)
	WLBodies.add(b, Vector3(-1.55, 0.18, -36.25), 0.25, &"chair", &"burnt", 3)
	WLBodies.add(b, Vector3(2.2, 0, -47.5), 0.4, &"curled", &"burnt", 4)
	WLBodies.add(b, Vector3(-2.2, 0, -66.5), 3.6, &"down", &"rotten", 5)
	WLBodies.add(b, Vector3(0.8, 0, -79.0), 0.1, &"kneel", &"burnt", 6)
	WLBodies.add(b, Vector3(1.6, 0, -79.4), -0.5, &"kneel", &"burnt", 7)
	WLBodies.add(b, Vector3(-2.6, 0, -91.0), 1.9, &"down", &"burnt", 8)
	WLBodies.add(b, Vector3(3.0, 0, -101.0), -1.2, &"wall", &"rotten", 9)
	dead(Vector3(-0.3, 0, -46.5), 0.3, &"", BURNT, 15.0)
	dead(Vector3(2.4, 0, -58.5), -2.0, &"", Color.WHITE, 15.0, {"then": _play_dead})
	dead(Vector3(-2.3, 0, -77.5), 1.0, &"", BURNT, 15.0, {"then": _play_dead})
	dead(Vector3(1.0, 0, -92.0), 0.0, &"salute", Color.WHITE, 17.0)
	dead(Vector3(-1.4, 0, -103.0), 0.4, &"", BURNT, 16.0)
	var caller := dead(Vector3(3.9, 0, -68.0), -1.4, &"phone", Color.WHITE, 16.0, {"then": _give_phone})
	caller["keep"] = true
	creature("creatures/zombie_rat", Vector3(-4.4, 0, -69.5), 0.0, 9.0)
	creature("creatures/zombie_cat", Vector3(9.0, 3.0, -58.5), 0.0, 14.0)


func _play_dead(e: Enemy) -> void:
	if "playing_dead" in e:
		e.set("playing_dead", true)


func _give_phone(e: Enemy) -> void:
	var p := WLFixtures.Phone.new()
	p.level = self
	p.position = e.position + Vector3(0, 1.1, 0.3)
	p.freeze = true
	add_child(p)
	e.set_meta("phone", p)


## Everybody who used to live here. Only lightning shows them.
func _make_crowd() -> void:
	_crowd = Node3D.new()
	_crowd.visible = false
	add_child(_crowd)
	var c := WLBuild.new()
	for k in 14:
		WLBodies.add(c, Vector3((k % 5 - 2) * 1.25 + sin(k * 9.0) * 0.4, 0, -(k / 5) * 1.7 + cos(k * 5.0) * 0.5), sin(k * 3.0) * 0.3, &"stand", &"burnt", 30 + k)
	c.finish(_crowd)


func _place_crowd() -> bool:
	var me := Game.player.global_position
	if absf(me.x) > 6.0:
		return false
	var ahead := -Game.player.camera.global_basis.z
	var way := -1.0 if ahead.z < 0.0 else 1.0
	var z := me.z + way * 17.0
	if z > -28.0 or z < -112.0:
		return false
	_crowd.global_transform = Transform3D(Basis(Vector3.UP, 0.0 if way < 0.0 else PI), Vector3(0, 0, z))
	return true


# --- Houses -------------------------------------------------------------------

## They sealed themselves in, and one was already bitten.
func _boarded(h: WLHouse) -> void:
	_houses.append(h)
	var doors := h.cottage(&"siding", Color(0.72, 0.78, 0.8, 0.95), &"wallpaper", Color(1, 1, 1, 0.95), 1, 5, false, [], "pry")
	h.use(&"out")
	for k in 4:
		b.box(Vector3(-0.6, 0.5 + k * 0.42, 0.1), Vector3(1.35, 0.16, 0.03), &"siding", Color(0.72, 0.6, 0.48, 0.95), Basis(Vector3.BACK, sin(k * 5.0) * 0.16), false)
	h.words("3 INSIDE\nALL HEALTHY", Vector3(-2.15, 1.5, 0.1), 0.0, 60, Color(0.7, 0.68, 0.6))
	h.words("2", Vector3(-2.38, 1.56, 0.105), 0.0, 90, Color(0.45, 0.02, 0.02))
	var nails: WLOpenable = doors.front
	nails.strength = 10
	# The back window is the way in for anyone without a crowbar.
	h.use(&"in")
	WLFurniture.sofa(b, Vector3(-1.9, 0, -3.9), 0.0)
	WLFurniture.tv(b, Vector3(-1.4, 0, -0.55), 0.0)
	WLFurniture.shelf(b, Vector3(0.75, 0, -4.1), -PI / 2, 0.9)
	for k in 3:
		b.box(Vector3(-2.9 + k * 1.0, 0.05, -2.3), Vector3(0.75, 0.09, 1.7), &"cloth", Color(0.5 + k * 0.1, 0.5, 0.45, 1.0), Basis(Vector3.UP, 0.1 * k), false)
	h.body(Vector3(-0.9, 0.06, -2.9), 0.1, &"bed", &"rotten", 21)
	b.stain(Vector3(-1.9, 0.1, -2.6), Vector3.UP, 0.7, &"gore")
	b.stain(Vector3(-2.3, 1.2, -4.94), Vector3.BACK, 0.45, &"gore")
	h.kitchen([WLItems.make(&"can"), null, WLItems.make(&"water"), WLItems.make(&"can")],
		[WLItems.make(&"bandage"), null, WLItems.make(&"chalk"), null], [WLItems.make(&"dirty_water"), WLItems.make(&"soda")])
	h.weapon("kitchen_cleaver", Vector3(3.1, 0.95, -4.55), 0.4)
	h.use(&"in")
	WLFurniture.table(b, Vector3(2.7, 0, -1.5), 0.0, 1.1, 0.8)
	h.loot(WLItems.make(&"chair"), Vector3(2.7, 0.47, -2.35), 0.1)
	h.loot(WLItems.note("Day 2. Ray's hand is worse. He says it's from the fence. He says it's from the fence every time I ask.\n\nDay 3. Ray is sleeping in the back. Mia asked why we put the chair there."), Vector3(2.7, 0.78, -1.5), 0.2)
	h.bathroom([WLItems.make(&"painkillers"), null])
	h.use(&"in")
	h.bed(Vector3(-4.2, 0, -7.9), 0.0, [WLItems.make(&"chocolate"), WLItems.make(&"magazine")])
	h.dresser(Vector3(0.28, 0, -7.0), -PI / 2, [[WLItems.make(&"filter")], [find_any([&"bandage", &"soda", &"chocolate"])], []])
	h.words("MIA\nSTAY\nUPSTAIRS", Vector3(-3.35, 2.05, -4.93), 0.0, 48, Color(0.3, 0.02, 0.02))
	h.dead(Vector3(-2.1, 0, -7.3), 0.0, &"face_wall", Color.WHITE, 9.0)
	h.dead(Vector3(-0.4, 0, -6.2), 2.4, &"", PALE, 9.0)
	h.dead(Vector3(2.3, 0, -7.2), 0.0, &"", Color.WHITE, 9.0)
	# Attic: a child's hiding place, empty, and a tune.
	h.use(&"in")
	b.box(Vector3(1.2, 2.79, -4.3), Vector3(1.0, 0.12, 1.9), &"cloth", Color(0.75, 0.5, 0.55, 1.0), Basis(Vector3.UP, 0.2), false)
	WLFurniture.crate(b, Vector3(3.6, 2.72, -5.6), 0.3, 0.7)
	WLFurniture.crate(b, Vector3(3.9, 2.72, -4.3), 0.9, 0.55)
	var tune := WLFixtures.MusicBox.new()
	tune.transform = h.at(Vector3(3.6, 3.42, -5.6), 0.4)
	add_child(tune)
	h.weapon("hunting_rifle", Vector3(2.4, 2.8, -6.0), 1.2)
	h.loot(WLItems.make(&"water"), Vector3(0.5, 2.85, -3.6))
	h.loot(WLItems.make(&"treat"), Vector3(0.6, 2.75, -4.9))
	h.loot(WLItems.note("mom said count to a thousand and she will knock. i counted to a thousand nine times. someone is knocking now but its not how she knocks"), Vector3(1.3, 2.87, -3.9), 0.4)
	h.flies(self, h.base * Vector3(-0.9, 0.6, -2.9), true)


## A birthday for a grandfather. All the guests are still seated.
func _party(h: WLHouse) -> void:
	_houses.append(h)
	h.cottage(&"brick", Color(1.1, 1.05, 1.0, 0.95), &"plaster", Color(1.1, 1.0, 0.8, 0.95))
	h.use(&"in")
	WLFurniture.table(b, Vector3(-2.2, 0, -2.5), 0.0, 2.3, 1.05)
	for x: float in [-3.0, -2.2, -1.4]:
		for s: float in [-1.0, 1.0]:
			b.can(Vector3(x, 0.765, -2.5 + s * 0.36), 0.11, 0.012, &"tile", Color(1, 1, 0.95, 0.3), false)
			b.can(Vector3(x + 0.18, 0.765, -2.5 + s * 0.34), 0.028, 0.1, &"plain", Color(0.9, 0.25, 0.2, 0.6), false)
	for x: float in [-3.0, -2.2, -1.4]:
		for s: float in [-1.0, 1.0]:
			WLFurniture.chair(b, Vector3(x, 0, -2.5 + s * 0.95), PI if s > 0.0 else 0.0)
	cake = Node3D.new()
	cake.transform = h.at(Vector3(-2.2, 0.77, -2.5))
	add_child(cake)
	var icing := Props._mat(Color(0.75, 0.68, 0.6), 0.5)
	Props._add(cake, Props._can(0.17, 0.1), icing, Vector3(0, 0.05, 0))
	Props._add(cake, Props._can(0.12, 0.07), icing, Vector3(0, 0.135, 0))
	Props._add(cake, Props._can(0.173, 0.015), Props._mat(Color(0.5, 0.05, 0.06), 0.4), Vector3(0, 0.02, 0))
	for k in 8:
		Props._add(cake, Props._can(0.004, 0.06), Props._mat(Color(0.3, 0.45, 0.7)), Vector3(cos(k * TAU / 8) * 0.085, 0.2, sin(k * TAU / 8) * 0.085))
	h.words("HAPPY 80TH GRANDAD", Vector3(-2.2, 2.15, -4.93), 0.0, 90, Color(0.65, 0.2, 0.15))
	h.use(&"in")
	for k in 7:
		var x := -4.6 + k * 0.85
		b.tube([Vector3(x, 2.45, -4.85), Vector3(x + 0.42, 2.25, -4.85), Vector3(x + 0.85, 2.45, -4.85)], [0.012, 0.012, 0.012], &"plain", Color(0.7, 0.3 + 0.08 * k, 0.2, 0.9), 4, 0.0, false)
	for p: Array in [[-3.0, -3.45, 0.0], [-1.4, -3.45, 0.0], [-3.0, -1.55, PI], [-2.2, -1.55, PI]]:
		guests.append(h.dead(Vector3(p[0], 0, p[1]), p[2], &"sit", PALE if guests.size() % 2 else Color.WHITE, 11.0, {"dormant": true, "keep": true}))
	h.body(Vector3(-2.2, 0, -3.42), 0.0, &"table", &"rotten", 31)
	h.body(Vector3(-1.4, 0, -1.58), PI, &"table", &"rotten", 32)
	h.loot(WLItems.make(&"ration"), Vector3(-2.75, 0.8, -2.35))
	h.loot(WLItems.make(&"chocolate"), Vector3(-1.6, 0.79, -2.6))
	h.loot(WLItems.make(&"soda"), Vector3(-1.85, 0.83, -2.1))
	h.loot(WLItems.make(&"soda"), Vector3(-2.5, 0.83, -2.9))
	h.kitchen([WLItems.make(&"can"), WLItems.make(&"can"), WLItems.make(&"ration"), WLItems.make(&"can")],
		[WLItems.make(&"chalk"), null, null, null], [WLItems.make(&"soda"), WLItems.make(&"water"), WLItems.make(&"soda")])
	h.bathroom([WLItems.make(&"bandage"), WLItems.make(&"tablets")])
	h.use(&"in")
	h.bed(Vector3(-4.2, 0, -7.9), 0.0)
	h.weapon("baseball_bat", Vector3(-3.1, 0.3, -8.7), 0.3)
	h.dresser(Vector3(0.28, 0, -7.0), -PI / 2, [[], [find_any([&"painkillers", &"filter", &"magazine"])], [WLItems.make(&"bandage")]])
	h.loot(WLItems.note("Everyone is staying put until the all clear. We have cake, we have beer, nobody is going anywhere.\n\nDad says it tastes like pennies in here. It does."), Vector3(-3.35, 0.79, -2.7), 0.3)


## A cellar full of supplies, and somebody who did not want to share.
func _prepper(h: WLHouse) -> void:
	_houses.append(h)
	h.cottage(&"siding", Color(0.62, 0.66, 0.5, 0.95), &"siding", Color(0.9, 0.85, 0.75, 0.95), -1, 3)
	h.use(&"out")
	h.words("TURN AROUND", Vector3(-0.6, 2.25, 0.1), 0.0, 90, Color(0.6, 0.05, 0.03))
	h.use(&"in")
	WLFurniture.sofa(b, Vector3(-1.2, 0, -4.2), 0.0, Color(0.5, 0.55, 0.42, 0.95))
	WLFurniture.shelf(b, Vector3(0.75, 0, -4.0), -PI / 2, 1.2, 1.9, 5, &"metal", Color(1, 1, 1, 0.5), false)
	WLFurniture.table(b, Vector3(-1.5, 0, -0.75), 0.0, 1.4, 0.7)
	h.weapon("nail_gun", Vector3(-1.2, 0.85, -0.7), 0.6)
	h.body(Vector3(3.0, 0, -0.45), PI, &"wall", &"rotten", 41)
	b.stain(Vector3(3.0, 1.0, -0.09), Vector3.FORWARD, 0.4, &"gore")
	# Wires at ankle height. Cut them, step over, or hear about it.
	_wire(h, Vector3(-1.05, 0.22, -0.9), Vector3(-0.15, 0.22, -0.9), Vector3(-0.6, 1.1, -3.6))
	_wire(h, Vector3(1.0, 0.22, -1.75), Vector3(1.0, 0.22, -3.1), Vector3(4.4, 1.2, -2.4))
	_wire(h, Vector3(-4.95, -2.2, -5.0), Vector3(-3.9, -2.2, -5.0), Vector3(-4.4, -1.4, -8.6))
	h.kitchen([WLItems.make(&"water"), WLItems.make(&"can"), WLItems.make(&"can"), WLItems.make(&"ration")],
		[WLItems.make(&"magazine"), null, WLItems.make(&"bandage"), null], [WLItems.make(&"dirty_water"), WLItems.make(&"dirty_water")])
	h.bathroom([WLItems.make(&"tablets"), WLItems.make(&"painkillers")])
	h.use(&"in")
	h.bed(Vector3(-4.2, 0, -7.9), 0.0, [WLItems.make(&"magazine"), WLItems.make(&"filter")])
	h.weapon("claw_hammer", Vector3(-1.9, 0.85, -0.65), 1.0)
	# The cellar.
	h.use(&"out")
	var damp := Color(0.75, 0.78, 0.72, 0.9)
	for w: Array in [[Vector3(-5, -2.5, -1), Vector3(3, -2.5, -1)], [Vector3(3, -2.5, -1), Vector3(3, -2.5, -9)], [Vector3(3, -2.5, -9), Vector3(-5, -2.5, -9)], [Vector3(-5, -2.5, -9), Vector3(-5, -2.5, -1)]]:
		b.wall(w[0], w[1], 2.4, &"concrete", &"concrete", [], 0.14, damp, damp)
	b.wall(Vector3(-3.9, -2.5, -4.6), Vector3(-3.9, -2.5, -1), 2.4, &"concrete", &"concrete", [], 0.1, damp, damp)
	b.slab(Rect2(-5, -9, 8, 8), -2.5, 0.2, &"concrete", [], Color(0.7, 0.68, 0.64, 0.8))
	h.use(&"in")
	for k in 3:
		WLFurniture.shelf(b, Vector3(2.75, -2.5, -2.4 - k * 2.0), -PI / 2, 1.7, 1.9, 4, &"metal", Color(1, 1, 1, 0.5), false)
	var stock: Array[StringName] = [&"can", &"water", &"filter", &"can", &"ration", &"bandage", &"can", &"filter", &"tablets"]
	for k in stock.size():
		h.loot(WLItems.make(stock[k]), Vector3(2.72, -2.42 + 0.6 * (1 + k % 2) + 0.14, -1.9 - k * 0.55), PI / 2)
	WLFurniture.crate(b, Vector3(-2.9, -2.5, -8.2), 0.2)
	h.loot(WLItems.make(&"mask"), Vector3(-2.9, -1.58, -8.2), 0.4)
	h.loot(WLItems.make(&"flashlight"), Vector3(-2.6, -1.66, -8.0), 1.0)
	WLFurniture.table(b, Vector3(-0.4, -2.5, -8.3), 0.0, 1.6, 0.7)
	h.body(Vector3(-0.4, -2.5, -7.75), PI, &"table", &"rotten", 42)
	h.loot(WLItems.note("Nine years they laughed at the shelves. Nine years.\n\nWho's laughing. Nobody is laughing. I can hear them upstairs and not one of them is laughing."), Vector3(0.1, -1.72, -8.35), 0.1)
	h.words("IIII IIII IIII IIII IIII II", Vector3(-0.4, -1.1, -8.92), 0.0, 60, Color(0.75, 0.73, 0.65))
	lamp_light(h.base * Vector3(-0.3, -0.55, -5.0), Color(1.0, 0.75, 0.42), 1.5, 6.5)
	h.use(&"in")
	b.ball(Vector3(-0.3, -0.35, -5.0), Vector3.ONE * 0.05, &"plain", Color(1, 0.8, 0.5, 0.2), Basis.IDENTITY, 5, 8, 0.0, 3.0)
	h.dead(Vector3(-1.2, 0, -7.0), 1.0, &"", Color.WHITE, 9.0)
	h.dead(Vector3(1.2, -2.5, -4.2), -1.0, &"face_wall", PALE, 7.0)


func _wire(h: WLHouse, from: Vector3, to: Vector3, trap: Vector3) -> void:
	var a := h.base * from
	var c := h.base * to
	var line := Node3D.new()
	add_child(line)
	var run := a.distance_to(c)
	var m := Props._add(line, Props._can(0.0022, run), Props._mat(Color(0.5, 0.5, 0.48), 0.3, 0.8), Vector3.ZERO)
	m.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, (c - a).normalized())), (a + c) * 0.5)
	wires.append({"a": a, "b": c, "node": line, "trap": h.base * trap, "live": true})


## Perfectly clean. Someone is still cleaning it.
func _quiet(h: WLHouse) -> void:
	_houses.append(h)
	var doors := h.cottage(&"siding", Color(1.05, 1.03, 0.95, 0.8), &"plaster", Color(1.25, 1.22, 1.15, 0.9))
	h.words("PLEASE WIPE YOUR FEET", Vector3(-0.6, 2.22, 0.1), 0.0, 48, Color(0.15, 0.2, 0.3))
	h.use(&"in")
	WLFurniture.sofa(b, Vector3(-2.6, 0, -4.2), 0.0, Color(0.95, 0.95, 0.98, 0.95))
	WLFurniture.table(b, Vector3(-2.6, 0, -2.9), 0.0, 1.1, 0.55, 0.42)
	WLFurniture.shelf(b, Vector3(-4.75, 0, -3.9), PI / 2, 1.1)
	WLFurniture.lamp(b, Vector3(0.6, 0, -4.5))
	# A table laid for three, and the chairs do not stay where you left them.
	WLFurniture.table(b, Vector3(2.4, 0, -1.6), 0.0, 1.1, 1.1)
	for k in 3:
		var a := k * PI / 2
		b.can(Vector3(2.4 + sin(a) * 0.35, 0.765, -1.6 + cos(a) * 0.35), 0.1, 0.01, &"tile", Color(1.1, 1.1, 1.1, 0.2), false)
		var c := WLItems.chair()
		h.loot(c, Vector3(2.4 + sin(a) * 0.72, 0.46, -1.6 + cos(a) * 0.72), a + PI)
		table_chairs.append(c)
	h.kitchen([WLItems.make(&"water"), WLItems.make(&"can"), WLItems.make(&"tablets"), WLItems.make(&"bandage")],
		[WLItems.make(&"painkillers"), null, null, null], [WLItems.make(&"water")])
	h.bathroom([WLItems.make(&"tablets"), WLItems.make(&"painkillers"), WLItems.make(&"bandage")], &"tile")
	h.use(&"in")
	h.bed(Vector3(-4.2, 0, -7.9), 0.0)
	h.dresser(Vector3(0.28, 0, -7.0), -PI / 2, [[WLItems.make(&"bandage")], [WLItems.make(&"filter")], []])
	cleaner = h.dead(Vector3(-0.9, 0, -2.0), 0.0, &"mop", PALE, 15.0, {"dormant": true, "keep": true, "then": _give_mop})
	var hole := WLFixtures.Keyhole.new()
	hole.position = Vector3(0.72, 1.28, 0.026)
	(doors.bath as WLOpenable).panel.add_child(hole)
	# An answering machine with one message left on it.
	h.use(&"in")
	b.box(Vector3(-4.75, 0.45, -1.3), Vector3(0.4, 0.9, 0.5), &"floor", WLFurniture.WOOD)
	b.box(Vector3(-4.75, 0.93, -1.3), Vector3(0.2, 0.06, 0.26), &"plain", Color(0.14, 0.14, 0.15, 0.4), Basis.IDENTITY, false)
	b.box(Vector3(-4.68, 0.965, -1.22), Vector3(0.03, 0.01, 0.03), &"plain", Color(1, 0.1, 0.05, 0.4), Basis.IDENTITY, false, 1.6, 2.5)
	var button := WLFixtures.Press.new()
	button.transform = h.at(Vector3(-4.68, 0.97, -1.22))
	add_child(button)
	button.pressed.connect(func() -> void:
		Sfx.play(&"answering_beep", button.global_position, 2.0, 0.0)
		say("M07", "MESSAGE ONE", "Hi, honey. I'm outside. I don't know why you won't open the door.")
		Game.noise(button.global_position, 6.0))


func _give_mop(e: Enemy) -> void:
	var mop := Node3D.new()
	mop.name = "Mop"
	Props._add(mop, Props._can(0.014, 1.35), Props._mat(Color(0.45, 0.33, 0.2), 0.8), Vector3(0, 0.72, 0))
	Props._add(mop, Props._can(0.13, 0.08, 0.03), Props._mat(Color(0.4, 0.14, 0.12), 0.9), Vector3(0, 0.04, 0))
	mop.position = Vector3(0, 0, 0.42)
	mop.rotation.x = 0.25
	e.add_child(mop)


## Half collapsed, with the people who lived here burned onto the walls.
func _burnt_out(h: WLHouse) -> void:
	_houses.append(h)
	pit = Rect2(-2.6, -4.3, 2.6, 2.2)
	h.cottage(&"char", Color(1.6, 1.5, 1.45, 0.95), &"char", Color(2.0, 1.9, 1.85, 0.95), 0, 0, true, [pit])
	h.use(&"out")
	WLFurniture.rubble(b, Vector3(3.2, 0, -1.2), 1.1, 22, &"brick", 8)
	WLFurniture.rubble(b, Vector3(3.6, 0, -7.4), 1.2, 22, &"char", 9)
	for k in 6:
		b.tube([Vector3(-4.5 + k * 1.6, 2.55, -1.0), Vector3(-3.6 + k * 1.5, 0.05 if k % 2 else 1.2, -3.2 - k * 0.5)], [0.07, 0.05], &"char", Color(1.2, 1.1, 1.1, 0.95), 5, 0.1)
	for s: Array in [[Vector3(-3.9, 0, -4.94), Vector3.BACK, true], [Vector3(-0.9, 0, -4.94), Vector3.BACK, false], [Vector3(0.94, 0, -0.75), Vector3.LEFT, true]]:
		WLBodies.shadow(b, s[0], s[1], s[2])
	# Small, holding the hand of a bigger one.
	h.body(Vector3(-4.3, 0, -1.0), 0.9, &"wall", &"burnt", 51)
	h.body(Vector3(-4.2, 0, -7.6), 0.3, &"curled", &"burnt", 52)
	h.body(Vector3(2.6, 0, -3.9), 2.0, &"down", &"burnt", 53)
	h.loot(WLItems.key("Safe key"), Vector3(-4.05, 0.1, -0.72), 0.6)
	# What the floor is hiding.
	var ash := Color(1.3, 1.25, 1.2, 0.95)
	for w: Array in [[Vector3(-4.8, -2.5, -1.2), Vector3(1.5, -2.5, -1.2)], [Vector3(1.5, -2.5, -1.2), Vector3(1.5, -2.5, -8.4)], [Vector3(1.5, -2.5, -8.4), Vector3(-4.8, -2.5, -8.4)], [Vector3(-4.8, -2.5, -8.4), Vector3(-4.8, -2.5, -1.2)]]:
		b.wall(w[0], w[1], 2.4, &"brick", &"brick", [], 0.14, ash, ash)
	b.slab(Rect2(-4.8, -8.4, 6.3, 7.2), -2.5, 0.2, &"concrete", [], Color(0.6, 0.58, 0.55, 0.9))
	# Fallen joists make the way back up.
	b.stairs(Vector3(0.0, 0, -3.85), Vector3(-2.85, -2.5, -3.85), 0.9, &"char", Color(1.5, 1.4, 1.4, 0.95))
	WLFurniture.rubble(b, Vector3(-1.2, -2.5, -2.9), 1.0, 14, &"floor", 12)
	_make_pit(h)
	safe = _make_safe(h, Vector3(0.9, -2.5, -7.7), -PI / 2)
	h.loot(WLItems.make(&"dirty_water"), Vector3(-3.9, -2.37, -7.8))
	h.loot(WLItems.make(&"can"), Vector3(-3.5, -2.43, -7.9))
	h.flies(self, h.base * Vector3(2.6, 0.5, -3.9), true)
	hot.append({"at": h.base * Vector3(-2, 0, -4), "radius": 6.0, "rate": 0.35})
	h.dead(Vector3(-2.4, 0, -6.6), 0.0, &"", BURNT, 9.0, {"then": _play_dead})
	h.dead(Vector3(-3.6, -2.5, -7.2), 0.4, &"face_wall", BURNT, 7.0)
	creature("creatures/zombie_rat", h.base * Vector3(0.6, -2.45, -5.6), 0.0, 7.0)


## Boards that hold until you stand on them.
func _make_pit(h: WLHouse) -> void:
	pit_lid = StaticBody3D.new()
	pit_lid.transform = h.at(Vector3(pit.get_center().x, 0, pit.get_center().y))
	add_child(pit_lid)
	var lid := WLBuild.new()
	lid.rooms = [AABB(Vector3.ONE * -9, Vector3.ONE * 18)]
	for k in 10:
		lid.box(Vector3(0, -0.03, (k - 4.5) * 0.22), Vector3(pit.size.x + 0.04, 0.05, 0.205), &"char", Color(1.5, 1.4, 1.35, 0.95).darkened(fmod(k * 0.37, 0.3)), Basis.IDENTITY, false)
	lid.finish(pit_lid)
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(pit.size.x, 0.1, pit.size.y)
	c.shape = s
	c.position.y = -0.05
	pit_lid.add_child(c)


func _make_safe(h: WLHouse, at: Vector3, yaw: float) -> WLOpenable:
	h.use(&"in")
	WLFurniture.place(b, at, yaw, func() -> void:
		b.collide(Vector3(0, 0.35, 0), Vector3(0.6, 0.7, 0.5))
		for x: float in [-1.0, 1.0]:
			b.box(Vector3(x * 0.27, 0.35, 0), Vector3(0.06, 0.7, 0.5), &"metal", Color(0.5, 0.52, 0.5, 0.3), Basis.IDENTITY, false)
		for y: float in [0.03, 0.35, 0.67]:
			b.box(Vector3(0, y, 0), Vector3(0.6, 0.06 if y != 0.35 else 0.02, 0.5), &"metal", Color(0.5, 0.52, 0.5, 0.3), Basis.IDENTITY, false)
		b.box(Vector3(0, 0.35, -0.24), Vector3(0.6, 0.7, 0.03), &"metal", Color(0.4, 0.42, 0.4, 0.3), Basis.IDENTITY, false))
	var gun := _try_make("weapons/revolver") as Item
	var d := h.cupboard(at + Basis(Vector3.UP, yaw) * Vector3(0, 0.02, 0.27), yaw, 0.58, 0.64,
		[gun if gun else WLItems.make(&"magazine"), WLItems.make(&"tablets")], Color(0.4, 0.44, 0.4, 0.25), 0.4)
	d.locked = "key"
	return d


## A shepherd on a chain, a pitchfork, and an old woman upstairs.
func _garden(h: WLHouse) -> void:
	_houses.append(h)
	h.cottage(&"siding", Color(0.95, 0.85, 0.6, 0.95), &"wallpaper", Color(1.1, 0.95, 0.9, 0.95), 1)
	h.use(&"in")
	WLFurniture.sofa(b, Vector3(-1.9, 0, -4.2), 0.0, Color(0.75, 0.6, 0.35, 0.95))
	WLFurniture.tv(b, Vector3(-2.4, 0, -0.55), 0.0)
	WLFurniture.lamp(b, Vector3(0.5, 0, -4.4))
	h.kitchen([WLItems.make(&"treat"), WLItems.make(&"can"), WLItems.make(&"treat"), WLItems.make(&"can")],
		[WLItems.make(&"treat"), WLItems.make(&"chalk"), null, null], [WLItems.make(&"dirty_water"), WLItems.make(&"soda")])
	h.bathroom([WLItems.make(&"bandage"), null])
	h.use(&"in")
	h.bed(Vector3(-4.2, 0, -7.9), 0.0, [WLItems.make(&"painkillers")])
	h.dresser(Vector3(0.28, 0, -7.0), -PI / 2, [[WLItems.make(&"treat")], [], [find_any([&"filter", &"tablets"])]])
	h.loot(WLItems.note("Biscuit is on the chain out the side. I couldn't do it. I tried twice and I couldn't.\n\nHe knows a closed hand means you have something for him. Kneel down first.\n\nDon't bother Maggie in the attic. Don't touch her rats."), Vector3(-1.9, 0.53, -4.0), 0.2)
	h.dead(Vector3(-2.2, 0, -6.8), 0.5, &"face_wall", Color.WHITE, 9.0)
	creature("creatures/old_maggie", h.base * Vector3(3.2, 2.72, -4.5), -PI / 2 + h.base.basis.get_euler().y, 9.0)
	creature("creatures/zombie_rat", h.base * Vector3(1.6, 2.75, -3.9), 0.0, 8.0)
	h.use(&"in")
	WLFurniture.rubble(b, Vector3(3.2, 2.72, -4.5), 1.2, 26, &"cloth", 14)
	# The side garden, between here and the fort.
	h.use(&"yard")
	var g := Vector3(7.6, 0, -3.0)
	b.rooms = []
	WLFurniture.fence(b, Vector3(5.2, 0, 1.6), Vector3(7.0, 0, 1.6))
	WLFurniture.fence(b, Vector3(8.3, 0, 1.6), Vector3(10.6, 0, 1.6))
	WLFurniture.fence(b, Vector3(10.6, 0, 1.6), Vector3(10.6, 0, -8.0))
	WLFurniture.fence(b, Vector3(10.6, 0, -8.0), Vector3(5.2, 0, -8.0))
	WLFurniture.place(b, g + Vector3(1.6, 0, -2.6), -0.5, func() -> void:
		b.collide(Vector3(0, 0.45, -0.2), Vector3(1.0, 0.9, 1.1))
		for x: float in [-1.0, 1.0]:
			b.box(Vector3(x * 0.46, 0.35, -0.2), Vector3(0.04, 0.7, 1.1), &"siding", Color(0.8, 0.4, 0.3, 0.95), Basis.IDENTITY, false)
			b.box(Vector3(x * 0.28, 0.86, -0.2), Vector3(0.72, 0.035, 1.25), &"siding", Color(0.5, 0.4, 0.38, 0.95), Basis(Vector3.BACK, -x * 0.62), false)
		b.box(Vector3(0, 0.4, -0.74), Vector3(0.95, 0.8, 0.04), &"siding", Color(0.8, 0.4, 0.3, 0.95), Basis.IDENTITY, false))
	sign_text("BISCUIT", h.base * (g + Vector3(1.32, 0.78, -1.95)), h.base.basis.get_euler().y - 0.5, 50, Color(0.85, 0.8, 0.65))
	b.stain(g + Vector3(0.2, 0, -1.0), Vector3.UP, 1.3, &"ash", Color(0.55, 0.45, 0.4, 1.0))
	h.weapon("pitchfork", Vector3(6.1, 0.2, -6.8), 0.5)
	h.loot(WLItems.make(&"treat"), Vector3(7.2, 0.05, 1.1))
	# A shed at the back.
	WLFurniture.crate(b, Vector3(6.0, 0, -7.3), 0.1, 0.8)
	h.weapon("machete", Vector3(6.0, 0.86, -7.3), 0.8)
	h.weapon("chainsaw", Vector3(7.2, 0.2, -7.3), 0.2)
	creature("creatures/biscuit", h.base * (g + Vector3(0.6, 0, -1.2)), h.base.basis.get_euler().y, 22.0)["keep"] = true


# --- What happens -------------------------------------------------------------

func step(dt: float, feet: Vector3) -> void:
	survival.objective = "N  FORT HALDEN %dm" % maxi(0, roundi(feet.z + 108.0))
	if feet.z < -108.0 and absf(feet.x) < 6.0:
		WLHandle.drop_all(Game.player)
		set_physics_process(false)
		finished.emit(&"")
		return
	_party_step()
	_wire_step(feet)
	_quiet_step(dt, feet)
	_pit_step(feet)
	_safe_step()
	_phone_step()
	_shelter_step(feet)


func _party_step() -> void:
	if cake_touched:
		return
	var at := cake.global_position + Vector3(0, 0.12, 0)
	for h in Game.player.hands:
		if h.global_position.distance_to(at) < 0.2:
			cake_touched = true
			Sfx.play(&"organ_squish", at)
			for g in guests:
				if g.enemy and is_instance_valid(g.enemy):
					get_tree().create_timer(rng.randf_range(0.4, 2.4)).timeout.connect((g.enemy as WLTurned).wake)
			return


func _wire_step(feet: Vector3) -> void:
	for w in wires:
		if not w.live:
			continue
		for h in Game.player.hands:
			if h.item and h.item.has_blade():
				var near := Geometry3D.get_closest_points_between_segments(w.a, w.b, h.item.to_global(h.item.blade_base), h.item.to_global(h.item.blade_tip))
				if near[0].distance_to(near[1]) < 0.03:
					w.live = false
					w.node.visible = false
					Sfx.play(&"wire_snap", near[0])
					h.buzz(0.5, 0.05)
		if not w.live:
			continue
		var shin := feet + Vector3(0, 0.22, 0)
		var close := Geometry3D.get_closest_point_to_segment(shin, w.a, w.b)
		if close.distance_to(shin) < 0.19:
			w.live = false
			w.node.visible = false
			Sfx.play(&"wire_snap", close)
			Sfx.play(&"bang_trap", w.trap, 6.0)
			Game.noise(w.trap, 60.0)
			Game.player.hurt(32.0, w.trap)
			Gore.spray(Game.player.hip_position(), (shin - (w.trap as Vector3)).normalized(), 0.6)


func _quiet_step(dt: float, feet: Vector3) -> void:
	var h := _houses[3]
	var at := h.base.affine_inverse() * feet
	if at.z > 1.4 or absf(at.x) > 6.0:
		boots_dirty = true
	# Stand on the mat for a moment.
	if Vector2(at.x + 0.6, at.z - 0.7).length() < 0.55:
		_mat_time += dt
		if _mat_time > 1.4 and boots_dirty:
			boots_dirty = false
			Sfx.play(&"item_stow", feet, -6.0)
			for k in Game.player.hands:
				k.buzz(0.3, 0.1)
	else:
		_mat_time = 0.0
	var inside := at.z < -0.25 and at.z > -9.0 and absf(at.x) < 5.0
	if inside and boots_dirty and cleaner.enemy and is_instance_valid(cleaner.enemy):
		var z := cleaner.enemy as WLTurned
		if z and z.dormant:
			boots_dirty = false
			say("", "", "You left footprints on her floor.", 3.0)
			z.wake()
			z.find_child("Mop", false, false).queue_free()
	# The chairs are somewhere else when you come back.
	var near := Vector2(at.x - 2.4, at.z + 1.6).length()
	if near < 2.2:
		been_near_table = true
	elif near > 5.0 and been_near_table and not chairs_moved:
		chairs_moved = true
		for k in table_chairs.size():
			var c := table_chairs[k] as Item
			if is_instance_valid(c) and not c.held_by:
				# All three now face the door you come in by.
				c.global_transform = h.at(Vector3(1.9 + k * 0.6, 0.46, -2.6), -PI / 2)
				c.sleeping = true


func _pit_step(feet: Vector3) -> void:
	if pit_open:
		return
	var at := _houses[4].base.affine_inverse() * feet
	if absf(at.y) < 0.3 and pit.grow(-0.25).has_point(Vector2(at.x, at.z)):
		pit_open = true
		pit_lid.queue_free()
		Sfx.play(&"wood_crack", feet, 6.0)
		Sfx.play(&"door_bang", feet, 2.0)
		Game.noise(feet, 30.0)
		for h in Game.player.hands:
			h.buzz(1.0, 0.3)
		get_tree().create_timer(0.75).timeout.connect(func() -> void:
			if Game.player.global_position.y < -1.0:
				Game.player.hurt(9.0, Game.player.global_position))


func _safe_step() -> void:
	if safe.locked != "key":
		return
	for h in Game.player.hands:
		if h.item and h.item.title == "Safe key" and h.item.global_position.distance_to(safe.handle_position()) < 0.16:
			safe.locked = ""
			Sfx.play(&"metal_clank", safe.global_position)
			h.buzz(0.8, 0.1)


func _phone_step() -> void:
	for s in spots:
		if s.job == &"phone" and s.enemy and is_instance_valid(s.enemy):
			var z := s.enemy as Zombie
			if not z.has_meta("phone"):
				return
			var p: Item = z.get_meta("phone")
			if not is_instance_valid(p) or p.held_by:
				z.remove_meta("phone")
				# It did want that.
				z.wake()
			elif not z.sim.has(&"LeftHandEnd"):
				p.freeze = false
				z.remove_meta("phone")
			else:
				p.global_transform = Transform3D(z.global_basis * Basis(Vector3.RIGHT, 0.5), z.sim.pos[&"LeftHandEnd"] + Vector3(0, 0.03, 0))


## A cleared house with its front door shut is somewhere to come back to.
func _shelter_step(feet: Vector3) -> void:
	for h in _houses:
		var at := h.base.affine_inverse() * feet
		if absf(at.x) < 4.6 and at.z < -0.6 and at.z > -8.6 and absf(at.y) < 0.4:
			if occupied(AABB(Vector3(-5, -3, -9), Vector3(10, 6, 9)), h.base):
				return
			for d in guide.doors:
				if d.global_position.distance_to(h.base * Vector3(-1.05, 0, 0)) < 0.1 and not d.is_shut():
					return
			if _safe_spot.origin.distance_to(h.base.origin) > 9.0:
				say("", "", "Quiet in here. This will do as a safe house.", 3.0)
			_safe_spot = h.at(Vector3(-0.6, 0, -1.6), 0.0)
			return
