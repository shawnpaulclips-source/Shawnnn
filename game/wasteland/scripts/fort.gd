class_name WLFort
extends WLLevel
## Fort Halden. The radio building has no power, the generator has no fuel, and
## the garrison is still on duty.

const BURNT := Color(0.16, 0.14, 0.13)
const PALE := Color(1.25, 1.2, 1.1)
const GREY := Color(0.86, 0.87, 0.82, 0.95)
const ARMY := Color(1, 1, 0.95, 0.7)

var fuel := 0.0
var power := false
var generator_at := Vector3(16.2, 0, -66.5)
var radio_door: WLOpenable
var armory_door: WLOpenable
var scanner_at := Vector3.ZERO
var battery := 1.0
var _gen: WLBuild
var _gen_sound: AudioStreamPlayer3D
var _pulls := 0
var _cord_was := 0.0
var _cord_out := false
var _hints: Dictionary[StringName, bool] = {}
var _ward_lights: Array[OmniLight3D] = []
var _power_lights: Array[OmniLight3D] = []
var _mast: OmniLight3D
var _mast_bulb: StandardMaterial3D
var _scan_mat: StandardMaterial3D
var _scan_wait := 0.0
var _reserve: Array[Dictionary] = []
var _safe_spot := Transform3D.IDENTITY


func _init() -> void:
	look = RadSky.Look.NIGHT


func build() -> void:
	here = "FORT HALDEN"
	storms = true
	_weather = 200.0
	ground_heat = 0.05
	area = Rect2(-31, -98, 62, 108)
	start = Transform3D(Basis.IDENTITY, Vector3(0, 0, 6))
	_safe_spot = start
	_grounds()
	_gate(WLHouse.new(self, &"gate", Vector3.ZERO, 0))
	_medical(WLHouse.new(self, &"medical", Vector3.ZERO, 0))
	_kennels(WLHouse.new(self, &"kennels", Vector3.ZERO, 0))
	_mess(WLHouse.new(self, &"mess", Vector3.ZERO, 0))
	_barracks(WLHouse.new(self, &"barracks", Vector3.ZERO, 0))
	_motor_pool(WLHouse.new(self, &"motor", Vector3.ZERO, 0))
	_chapel(WLHouse.new(self, &"chapel", Vector3.ZERO, 0))
	_radio(WLHouse.new(self, &"radio", Vector3.ZERO, 0))


func begin(player: Player) -> void:
	super.begin(player)
	survival.objective = "REACH THE RADIO ROOM"
	for s in _reserve:
		s["late"] = true


func safe_start() -> Transform3D:
	return _safe_spot


# --- Outside ------------------------------------------------------------------

func _grounds() -> void:
	b.xf = Transform3D.IDENTITY
	b.rooms = []
	b.chunk = &"ground"
	var halls: Array[Rect2] = [Rect2(-25, -40, 16, 24), Rect2(12, -28, 13, 11), Rect2(11, -50, 15, 16), Rect2(-25, -65, 14, 18),
		Rect2(12, -74, 14, 16), Rect2(-24, -84, 10, 13), Rect2(-6, -94, 12, 11), Rect2(4, -6, 5, 5)]
	b.slab(Rect2(-36, -102, 72, 116), 0.0, 0.3, &"ash", halls + ([Rect2(-4, -82, 8, 96)] as Array[Rect2]), Color(0.9, 0.9, 0.88, 1.0), 2.6, &"", 8.0)
	b.slab(Rect2(-4, -82, 8, 96), 0.0, 0.3, &"asphalt", [], Color(1, 1, 1, 0.8), 3.2, &"", 8.0)
	# The wall. Concrete panels with wire on top.
	b.chunk = &"wall"
	for s: Array in [[Vector3(-30, 0, 0), Vector3(-5, 0, 0)], [Vector3(5, 0, 0), Vector3(30, 0, 0)], [Vector3(30, 0, 0), Vector3(30, 0, -98)],
			[Vector3(30, 0, -98), Vector3(-30, 0, -98)], [Vector3(-30, 0, -98), Vector3(-30, 0, 0)]]:
		b.wall(s[0], s[1], 3.0, &"concrete", &"concrete", [], 0.25, GREY)
		var run: Vector3 = s[1] - s[0]
		var coil: Array[Vector3] = []
		for k in int(run.length() * 1.6):
			coil.append((s[0] as Vector3) + run * k / int(run.length() * 1.6) + Vector3(0, 3.2 + 0.22 * sin(k * 2.0), 0) + run.normalized().cross(Vector3.UP) * 0.22 * cos(k * 2.0))
		var n := coil.size()
		var bits: Array[float] = []
		bits.resize(n)
		bits.fill(0.012)
		b.tube(coil, bits, &"metal", Color(0.8, 0.8, 0.8, 0.4), 3, 0.0, false)
	for s: float in [-1.0, 1.0]:
		b.collide(Vector3(s * 9.0, 2, 7), Vector3(0.5, 4, 14))
	b.collide(Vector3(0, 2, 13.5), Vector3(20, 4, 0.5))
	b.chunk = &"yard"
	for s: float in [-1.0, 1.0]:
		WLFurniture.fence(b, Vector3(s * 8.5, 0, 13), Vector3(s * 8.5, 0, 0.3), 1.8, 0.4, Color(0.6, 0.6, 0.6, 0.9))
	WLFurniture.truck(b, Vector3(2.2, 0, -24), 0.5)
	WLFurniture.truck(b, Vector3(-2.4, 0, -55), 2.5, Color(0.7, 0.7, 0.65, 0.9))
	WLFurniture.sandbags(b, Vector3(-2.6, 0, -10), 0.0, 3.5, 5)
	WLFurniture.sandbags(b, Vector3(3.0, 0, -40), 0.3, 3.0, 4)
	WLFurniture.sandbags(b, Vector3(-3.5, 0, -78), -0.2, 3.0, 5)
	WLFurniture.sandbags(b, Vector3(3.5, 0, -78), 0.2, 3.0, 5)
	for p: Vector3 in [Vector3(7.6, 0, -33), Vector3(8.4, 0, -33.4), Vector3(7.9, 0, -32.2), Vector3(-7.5, 0, -44.5), Vector3(-7.2, 0, -68)]:
		WLFurniture.barrel(b, p, Color(0.95, 0.85, 0.2, 0.5), true)
	for p: Vector3 in [Vector3(9.0, 0, -52.0), Vector3(-9.3, 0, -42.0), Vector3(-9.0, 0, -12.0), Vector3(9.8, 0, -80.0)]:
		WLFurniture.crate(b, p, p.x, 0.9)
		WLFurniture.crate(b, p + Vector3(0.1, 0.9, 0.05), p.z, 0.7)
	# Graves dug in a hurry behind the medical wing.
	for k in 9:
		var at := Vector3(-27.8 + (k % 3) * 0.9, 0, -44.0 - (k / 3) * 2.2) if k < 0 else Vector3(-27.6, 0, -14.0 - k * 2.9)
		b.ball(at, Vector3(0.95, 0.2, 0.45), &"ash", Color(0.5, 0.42, 0.36, 1.0), Basis.IDENTITY, 5, 9, 0.06)
		b.box(at + Vector3(1.05, 0.35, 0), Vector3(0.04, 0.8, 0.07), &"floor", WLFurniture.DARK, Basis.IDENTITY, false)
		b.box(at + Vector3(1.05, 0.55, 0), Vector3(0.04, 0.07, 0.4), &"floor", WLFurniture.DARK, Basis.IDENTITY, false)
	loose(_try_make("weapons/shovel"), Vector3(-26.4, 0.15, -24.5), 0.5)
	for s: Array in [[Vector3(-0.8, 0, -15), 2.0, &"down"], [Vector3(1.5, 0, -17), 0.5, &"curled"], [Vector3(-3.2, 0, -29), 1.0, &"curled"], [Vector3(3.3, 0, -46), 2.8, &"down"],
			[Vector3(-0.5, 0, -62), 0.2, &"kneel"], [Vector3(0.4, 0, -63), -0.2, &"kneel"], [Vector3(-2.6, 0, -9.3), PI, &"wall"], [Vector3(6.5, 0, -58), 1.1, &"curled"], [Vector3(-3.4, 0, -77.3), 0.0, &"wall"]]:
		WLBodies.add(b, s[0], s[1], s[2], &"burnt", absi(int(s[0].z)))
	hot.append({"at": Vector3(8, 0.5, -33), "radius": 6.0, "rate": 1.8})
	hot.append({"at": Vector3(-7.4, 0.5, -44.5), "radius": 4.5, "rate": 1.4})
	hot.append({"at": Vector3(-7.2, 0.5, -68), "radius": 4.5, "rate": 1.4})
	hot.append({"at": Vector3(0, 0.5, -62), "radius": 7.0, "rate": 0.8})
	# On parade, and never dismissed.
	dead(Vector3(-1.6, 0, -33.0), 0.2, &"salute", Color.WHITE, 17.0)
	dead(Vector3(0.0, 0, -33.4), 0.0, &"salute", PALE, 17.0)
	dead(Vector3(-0.6, 0, -18.5), 0.0, &"", BURNT, 16.0)
	dead(Vector3(1.8, 0, -48.0), 2.0, &"", BURNT, 16.0)
	dead(Vector3(-1.5, 0, -70.0), 0.0, &"", Color.WHITE, 16.0)
	creature("creatures/sergeant_pike", Vector3(1.5, 0, -74.0), 0.0, 20.0)["keep"] = true
	for k in 3:
		creature("creatures/zombie_dog", Vector3(4.5 + k, 0, -60.0 - k * 1.5), 0.0, 15.0)
	creature("creatures/zombie_cat", Vector3(11.8, 3.4, -29.5), 0.0, 14.0)


func _gate(h: WLHouse) -> void:
	h.use(&"out")
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(s * 5.0, 1.9, 0), Vector3(0.9, 3.8, 0.9), &"concrete", GREY)
	b.box(Vector3(0, 4.0, 0), Vector3(11.0, 0.5, 0.7), &"concrete", GREY, Basis.IDENTITY, false)
	h.words("FORT HALDEN", Vector3(0, 4.0, 0.37), 0.0, 260, Color(0.72, 0.7, 0.6))
	h.words("WE LOCKED IT FROM THE INSIDE", Vector3(-7.6, 1.7, 0.14), 0.0, 90, Color(0.4, 0.015, 0.015))
	# A barrier, snapped, and half a gate.
	b.tube([Vector3(-4.4, 1.0, -1.4), Vector3(-0.6, 1.15, -1.4)], [0.05, 0.05], &"paint", Color(1.4, 0.7, 0.6, 0.5), 6)
	b.collide(Vector3(-2.5, 0.9, -1.4), Vector3(3.8, 0.4, 0.1))
	b.box(Vector3(-4.3, 0.55, -1.4), Vector3(0.35, 1.1, 0.35), &"metal", GREY)
	h.block(Rect2(4.2, -6, 4.6, 4.6), 2.5, &"concrete", GREY, &"paint", ARMY, {"w": [WLHouse.gap(2.2)], "s": [h.window(2.3, 1.8)], "n": [h.window(2.3, 1.4)]})
	h.use(&"in")
	WLFurniture.table(b, Vector3(6.6, 0, -2.0), 0.0, 1.9, 0.7)
	WLFurniture.chair(b, Vector3(6.0, 0, -2.9), PI, true)
	WLFurniture.locker(b, Vector3(8.5, 0, -4.4), -PI / 2, 2)
	h.body(Vector3(7.0, 0, -3.0), 0.0, &"table", &"rotten", 61)
	h.weapon("pump_shotgun", Vector3(6.2, 0.84, -2.0), 0.5)
	h.loot(WLItems.make(&"flashlight"), Vector3(5.5, 0.8, -1.9), 0.7)
	h.loot(WLItems.make(&"water"), Vector3(7.5, 0.88, -1.9))
	h.loot(WLItems.note("GATE LOG\n0349  civilians at the fence, asking in\n0355  Colonel says do not open\n0410  more civilians\n0422  they have stopped asking"), Vector3(6.6, 0.78, -1.85), 0.1)
	h.dead(Vector3(6.4, 0, -4.9), 0.0, &"face_wall", Color.WHITE, 8.0)


## Beds in rows, and a battery that is about to run out.
func _medical(h: WLHouse) -> void:
	h.block(Rect2(-25, -40, 16, 24), 2.8, &"concrete", GREY, &"tile", Color(0.95, 1.0, 0.95, 0.5),
		{"e": [WLHouse.gap(4.0, 1.5), h.window(9.0), h.window(13.0), h.window(20.0)], "w": [WLHouse.gap(17.0), h.window(5.0), h.window(11.0)]}, &"tile")
	h.words("MEDICAL", Vector3(-8.88, 2.5, -20.0), PI / 2, 110, Color(0.6, 0.1, 0.08))
	h.use(&"out")
	var t := Color(0.95, 1.0, 0.95, 0.5)
	h.partition(Vector3(-14, 0, -40), Vector3(-14, 0, -16), 2.8, &"tile", t, [WLHouse.gap(6.0, 1.3), WLHouse.gap(20.0)])
	h.partition(Vector3(-25, 0, -30), Vector3(-14, 0, -30), 2.8, &"tile", t, [WLHouse.gap(8.0)])
	h.door(Vector3(-14, 0, -20.5), -PI / 2, 0.94, 1.0, &"plaster", Color(0.7, 0.85, 0.8, 0.5))
	h.door(Vector3(-17.5, 0, -30), 0.0, 0.94, 1.0, &"plaster", Color(0.7, 0.85, 0.8, 0.5))
	h.use(&"in")
	for k in 4:
		WLFurniture.hospital_bed(b, Vector3(-23.6, 0, -17.8 - k * 3.0), PI / 2)
		if k != 2:
			h.body(Vector3(-23.6, 0.65, -17.8 - k * 3.0), PI / 2, &"bed", &"burnt" if k == 1 else &"rotten", 70 + k)
		h.words(["Pte HALE", "UNKNOWN", "Cpl ORTEGA", "UNKNOWN"][k], Vector3(-24.88, 1.9, -17.8 - k * 3.0), PI / 2, 40, Color(0.12, 0.12, 0.12))
	WLFurniture.table(b, Vector3(-16.0, 0, -22.5), PI / 2, 1.6, 0.7, 0.85, Color(1.1, 1.1, 1.1, 0.3))
	h.loot(WLItems.make(&"bandage"), Vector3(-16.1, 0.92, -22.0))
	h.loot(WLItems.make(&"bandage"), Vector3(-15.9, 0.92, -22.3))
	h.loot(WLItems.make(&"tablets"), Vector3(-16.1, 0.92, -22.8))
	h.loot(WLItems.note("They come in with burns. They go quiet. We thought that was the burns.\n\nI have wired my jaw. If you are reading this and I am standing next to you, I will not hurt you. I promise I will not. Adeline"), Vector3(-15.9, 0.87, -23.0), 1.4)
	h.wall_cabinet(Vector3(-14.25, 1.3, -25.5), -PI / 2, [WLItems.make(&"painkillers"), WLItems.make(&"tablets")], 0.7)
	h.wall_cabinet(Vector3(-14.25, 1.3, -26.4), -PI / 2, [WLItems.make(&"filter"), WLItems.make(&"bandage")], 0.7)
	# The corridor.
	h.body(Vector3(-13.6, 0, -25.0), PI / 2, &"wall", &"rotten", 75)
	h.body(Vector3(-9.5, 0, -33.0), -PI / 2, &"wall", &"burnt", 76)
	b.stain(Vector3(-11.5, 0, -29.0), Vector3.UP, 0.9, &"gore")
	for k in 5:
		b.stain(Vector3(-11.3 + sin(k) * 0.2, 0, -30.0 - k * 0.8), Vector3.UP, 0.35, &"gore")
	# Operating theatre, where the stolen arms are.
	WLFurniture.hospital_bed(b, Vector3(-19.5, 0, -35.5), 0.0)
	h.body(Vector3(-19.5, 0.65, -35.3), 0.0, &"bed", &"rotten", 77)
	WLFurniture.shelf(b, Vector3(-24.6, 0, -34), PI / 2, 2.0, 1.9, 4, &"metal", Color(1, 1, 1, 0.4), false)
	h.fridge(Vector3(-15.0, 0, -39.5), 0.0, [WLItems.make(&"water"), WLItems.make(&"painkillers"), WLItems.make(&"water")])
	h.weapon("kitchen_cleaver", Vector3(-18.6, 0.75, -34.9))
	creature("creatures/nurse_adeline", Vector3(-17.5, 0, -25.0), 0.5, 15.0)["keep"] = true
	creature("creatures/surgeon", Vector3(-20.5, 0, -37.0), 0.0, 14.0)["keep"] = true
	h.dead(Vector3(-11.0, 0, -36.5), 0.0, &"", PALE, 11.0)
	h.dead(Vector3(-12.6, 0, -38.0), 0.6, &"face_wall", Color.WHITE, 11.0)
	h.dead(Vector3(-18.0, 0, -18.0), 1.0, &"", Color.WHITE, 9.0, {"then": _play_dead})
	for z: float in [-20.0, -34.0]:
		var l := lamp_light(Vector3(-11.5, 2.5, z), Color(1.0, 0.1, 0.06), 2.6, 8.0)
		var bad := HorrorLight.new()
		bad.mode = HorrorLight.Mode.EMERGENCY
		l.add_child(bad)
		_ward_lights.append(l)
	var ward := lamp_light(Vector3(-19.5, 2.5, -23.0), Color(0.75, 1.0, 0.85), 1.6, 8.0)
	var tube := HorrorLight.new()
	tube.mode = HorrorLight.Mode.FLICKER
	ward.add_child(tube)
	_ward_lights.append(ward)


func _play_dead(e: Enemy) -> void:
	if "playing_dead" in e:
		e.set("playing_dead", true)


## The fuel is in here, behind what is left of the dogs.
func _kennels(h: WLHouse) -> void:
	h.block(Rect2(12, -28, 13, 11), 2.6, &"concrete", GREY, &"concrete", Color(1, 1, 1, 0.8), {"w": [WLHouse.gap(5.0, 1.1)], "n": [h.window(3.0), h.window(9.0)], "e": [h.window(5.5)]})
	h.words("K-9", Vector3(11.88, 2.35, -22.0), -PI / 2, 150, Color(0.5, 0.5, 0.42))
	h.door(Vector3(12, 0, -22.55), -PI / 2, 1.05, -1.0, &"metal", Color(0.9, 0.95, 0.85, 0.5))
	h.use(&"in")
	for k in 4:
		var x := 14.0 + k * 2.9
		for z: float in [-27.9, -25.6]:
			b.tube([Vector3(x - 1.2, 2.1, z), Vector3(x + 1.2, 2.1, z)], [0.02, 0.02], &"metal", GREY, 5)
		b.collide(Vector3(x - 1.3, 1, -26.7), Vector3(0.06, 2, 2.4))
		b.collide(Vector3(x - 0.5, 1, -25.6), Vector3(1.5, 2, 0.06))
		for i in 9:
			b.can(Vector3(x - 1.2 + i * 0.18, 0, -25.6), 0.009, 2.1, &"metal", GREY, false, -1.0, 4)
			b.can(Vector3(x - 1.3, 0, -25.6 - i * 0.27), 0.009, 2.1, &"metal", GREY, false, -1.0, 4)
		b.stain(Vector3(x, 0, -26.8), Vector3.UP, 0.5, &"gore")
		h.words(["REX", "DUCHESS", "MAJOR", "BISCUIT"][k], Vector3(x, 2.25, -25.55), 0.0, 44, Color(0.7, 0.68, 0.55))
	h.loot(WLItems.make(&"fuel"), Vector3(22.9, 0.22, -27.0), 0.3)
	h.loot(WLItems.make(&"treat"), Vector3(17.0, 0.03, -26.5))
	WLFurniture.table(b, Vector3(23.6, 0, -19.5), PI / 2, 1.8, 0.7)
	h.loot(WLItems.make(&"treat"), Vector3(23.6, 0.79, -19.2))
	h.loot(WLItems.make(&"treat"), Vector3(23.5, 0.79, -19.6))
	h.loot(WLItems.make(&"bandage"), Vector3(23.7, 0.8, -20.0))
	h.loot(WLItems.note("Generator fuel goes in the end kennel until the fuel store is fixed. Duchess guards it better than you lot do.\n\nBiscuit went home with the sergeant. Kids, apparently."), Vector3(23.5, 0.78, -18.9), 1.3)
	h.body(Vector3(19.6, 0, -18.0), PI, &"curled", &"burnt", 81)
	# In the way, and hurting. Water gets you past without a fight.
	creature("creatures/burnt_man", Vector3(20.5, 0, -23.5), -PI / 2, 15.0)["keep"] = true
	for k in 2:
		creature("creatures/zombie_dog", Vector3(15.5 + k * 3.0, 0, -23.8), 0.0, 11.0)
	h.dead(Vector3(18.0, 0, -22.0), -1.2, &"", BURNT, 10.0)


func _mess(h: WLHouse) -> void:
	h.block(Rect2(11, -50, 15, 16), 2.9, &"concrete", GREY, &"paint", ARMY, {"w": [WLHouse.gap(5.0, 1.5), h.window(10.0), h.window(13.0)], "e": [h.window(5.0), h.window(11.0)]}, &"tile")
	h.words("MESS", Vector3(10.88, 2.55, -39.0), -PI / 2, 130, Color(0.5, 0.5, 0.42))
	h.use(&"out")
	h.partition(Vector3(11, 0, -45), Vector3(26, 0, -45), 2.9, &"paint", ARMY, [WLHouse.gap(3.0, 1.1), {"at": 9.0, "w": 4.0, "low": 1.0, "high": 2.0}])
	h.use(&"in")
	for k in 4:
		var at := Vector3(15.0 + (k % 2) * 6.0, 0, -37.0 - (k / 2) * 4.0)
		WLFurniture.table(b, at, 0.0, 3.4, 0.85)
		for s: float in [-1.0, 1.0]:
			b.box(at + Vector3(0, 0.44, s * 0.75), Vector3(3.2, 0.05, 0.28), &"floor", WLFurniture.WOOD, Basis.IDENTITY, false)
	h.body(Vector3(14.2, -0.05, -37.75), 0.0, &"table", &"rotten", 91)
	h.body(Vector3(15.6, -0.05, -36.25), PI, &"table", &"rotten", 92)
	h.body(Vector3(21.4, -0.05, -41.75), 0.0, &"table", &"burnt", 93)
	for p: Vector3 in [Vector3(14.3, 0.77, -36.9), Vector3(16.0, 0.77, -37.2), Vector3(20.2, 0.77, -36.8), Vector3(21.3, 0.77, -40.9)]:
		b.can(p, 0.13, 0.015, &"metal", Color(1, 1, 1, 0.3), false)
		b.ball(p + Vector3(0, 0.02, 0), Vector3(0.07, 0.03, 0.06), &"gore", Color(1, 1, 1, 0.1), Basis.IDENTITY, 4, 7)
	WLFurniture.stove(b, Vector3(18.0, 0, -49.6), 0.0)
	WLFurniture.counter(b, Vector3(20.5, 0, -49.6), 0.0, 3.0, true)
	WLFixtures.Tap.make(self, Transform3D(Basis.IDENTITY, Vector3(20.5, 0.93, -49.8)), 0.16)
	var fire := WLFixtures.Campfire.new()
	fire.position = Vector3(17.85, 0.93, -49.45)
	add_child(fire)
	h.loot(WLItems.make(&"pot"), Vector3(18.3, 1.0, -49.4))
	h.fridge(Vector3(12.0, 0, -49.5), 0.0, [WLItems.make(&"water"), WLItems.make(&"dirty_water"), WLItems.make(&"soda")])
	for k in 3:
		h.wall_cabinet(Vector3(22.6 + k * 0.72, 1.4, -49.72), 0.0, [WLItems.make([&"ration", &"can", &"can"][k]), WLItems.make([&"can", &"ration", &"water"][k])], 0.7)
	h.weapon("meat_hook", Vector3(24.6, 0.9, -47.0))
	h.loot(WLItems.note("MENU, DAY 2\nMeat.\n\nMENU, DAY 3\nMeat.\n\nEverybody said thank you."), Vector3(15.2, 0.78, -37.2), 0.3)
	creature("creatures/cook", Vector3(19.0, 0, -47.5), 0.0, 15.0)["keep"] = true
	h.dead(Vector3(21.2, 0, -37.75), 0.0, &"sit", Color.WHITE, 11.0, {"dormant": false})
	h.dead(Vector3(24.0, 0, -43.0), -1.0, &"", PALE, 11.0)
	var l := lamp_light(Vector3(18.5, 2.5, -40.0), Color(1.0, 0.8, 0.5), 1.4, 9.0)
	var bad := HorrorLight.new()
	l.add_child(bad)


func _barracks(h: WLHouse) -> void:
	h.block(Rect2(-25, -65, 14, 18), 2.8, &"concrete", GREY, &"paint", ARMY, {"e": [WLHouse.gap(4.0, 1.2), h.window(9.0), h.window(13.5)], "w": [h.window(4.0), h.window(9.0)]})
	h.words("B COMPANY", Vector3(-10.88, 2.5, -51.0), PI / 2, 110, Color(0.5, 0.5, 0.42))
	h.use(&"out")
	h.partition(Vector3(-25, 0, -60), Vector3(-11, 0, -60), 2.8, &"concrete", Color(1, 1, 1, 0.7), [WLHouse.gap(10.5)])
	armory_door = h.door(Vector3(-15.0, 0, -60), 0.0, 0.96, 1.0, &"metal", Color(0.75, 0.8, 0.72, 0.4), "print")
	armory_door.strength = 60
	h.words("ARMORY\nAUTHORIZED PRINTS ONLY", Vector3(-16.1, 1.85, -59.9), 0.0, 48, Color(0.75, 0.7, 0.3))
	scanner_at = Vector3(-15.55, 1.25, -59.88)
	h.use(&"in")
	b.box(scanner_at, Vector3(0.14, 0.2, 0.06), &"plain", Color(0.13, 0.14, 0.13, 0.4), Basis.IDENTITY, false)
	_scan_mat = Props._mat(Color(0.4, 0.05, 0.03), 0.1)
	_scan_mat.emission_enabled = true
	_scan_mat.emission = Color(0.9, 0.08, 0.03)
	Props._add(self, Props._box(0.07, 0.09, 0.01), _scan_mat, scanner_at + Vector3(0, 0.01, 0.034))
	for k in 6:
		var at := Vector3(-23.6 if k % 2 else -17.2, 0, -49.0 - (k / 2) * 3.4)
		WLFurniture.bed(b, at, PI / 2 if k % 2 else -PI / 2, 0.95, true, Color(0.6, 0.66, 0.5, 0.95))
		b.box(at + Vector3(0, 1.45, 0), Vector3(2.0, 0.18, 0.9), &"cloth", Color(0.5, 0.55, 0.42, 0.95), Basis.IDENTITY, false)
		for c: Vector3 in [Vector3(1, 0, .45), Vector3(-1, 0, .45), Vector3(1, 0, -.45), Vector3(-1, 0, -.45)]:
			b.can(at + c, 0.022, 1.85, &"metal", Color(0.7, 0.75, 0.65, 0.4), false, -1.0, 5)
		if k in [1, 2, 5]:
			h.body(at + Vector3(0, 0.5, 0), PI / 2 if k % 2 else -PI / 2, &"bed", &"burnt" if k == 2 else &"rotten", 100 + k)
	WLFurniture.locker(b, Vector3(-20.3, 0, -47.4), PI, 4)
	WLFurniture.locker(b, Vector3(-20.3, 0, -59.6), 0.0, 4)
	h.weapon("fire_axe", Vector3(-11.3, 1.3, -56.5), PI / 2)
	h.bed(Vector3(-13.3, 0, -58.4), 0.0, [WLItems.make(&"magazine"), WLItems.make(&"chocolate")], 0.95)
	h.dresser(Vector3(-11.4, 0, -54.5), -PI / 2, [[WLItems.make(&"filter")], [WLItems.make(&"bandage")], [WLItems.make(&"soda")]])
	h.loot(WLItems.note("Whoever takes this bunk next: the third locker sticks, Ortega snores, and if Marsh tells you it's a drill, it isn't a drill."), Vector3(-17.2, 0.6, -48.9), 0.2)
	# The armory itself.
	for k in 2:
		WLFurniture.shelf(b, Vector3(-24.7, 0, -61.4 - k * 2.3), PI / 2, 2.0, 1.9, 4, &"metal", Color(0.8, 0.85, 0.75, 0.4), false)
	for k in 7:
		h.loot(WLItems.make(&"magazine"), Vector3(-24.62, 0.78 + 0.62 * (k % 2) + 0.02, -60.7 - k * 0.5), 0.1)
	WLFurniture.crate(b, Vector3(-13.0, 0, -64.0), 0.1, 0.8)
	h.weapon("m4_rifle", Vector3(-13.0, 0.9, -64.0), 0.5)
	h.weapon("pump_shotgun", Vector3(-17.0, 0.1, -64.4), 1.5)
	h.loot(WLItems.make(&"mask"), Vector3(-14.1, 0.12, -64.3))
	h.loot(WLItems.make(&"filter"), Vector3(-14.6, 0.05, -64.2))
	creature("creatures/collector", Vector3(-20.0, 0, -56.5), 0.5, 14.0)["keep"] = true
	h.dead(Vector3(-20.4, 0, -51.0), 0.0, &"", Color.WHITE, 11.0)
	h.dead(Vector3(-13.0, 0, -51.0), -1.0, &"salute", PALE, 12.0)
	h.dead(Vector3(-20.4, 0, -58.0), 2.0, &"", BURNT, 11.0, {"then": _play_dead})


func _motor_pool(h: WLHouse) -> void:
	h.block(Rect2(12, -74, 14, 16), 3.6, &"metal", Color(0.85, 0.9, 0.8, 0.6), &"metal", Color(0.8, 0.85, 0.75, 0.6), {"w": [WLHouse.gap(5.5, 3.6, 3.1)], "e": [h.window(5.0), h.window(11.0)]})
	h.words("MOTOR POOL", Vector3(11.88, 3.4, -63.5), -PI / 2, 120, Color(0.5, 0.5, 0.42))
	h.use(&"in")
	WLFurniture.truck(b, Vector3(21.5, 0, -68.5), PI, Color(0.8, 0.9, 0.7, 0.7))
	WLFurniture.table(b, Vector3(18.0, 0, -58.6), 0.0, 3.0, 0.8, 0.9)
	h.weapon("crowbar", Vector3(17.2, 0.95, -58.6), 0.4)
	h.weapon("sledgehammer", Vector3(19.0, 0.98, -58.6), 1.4)
	h.weapon("screwdriver", Vector3(18.1, 0.95, -58.5), 0.9)
	h.loot(WLItems.note("GENERATOR\n1. Fill it. Tip the can over the red cap and hold it there.\n2. Pull the cord. Hard. All the way.\n3. Again.\n4. It is LOUD. You will wake the whole base."), Vector3(18.5, 0.92, -58.45), 0.1)
	for p: Vector3 in [Vector3(13.0, 0, -73.2), Vector3(13.8, 0, -73.3), Vector3(25.2, 0, -59.0)]:
		WLFurniture.barrel(b, p, Color(0.6, 0.3, 0.2, 0.6))
	h.body(Vector3(14.4, 0, -72.5), 0.4, &"wall", &"burnt", 111)
	# The generator: fill it, then pull the cord.
	var g := generator_at
	b.box(g + Vector3(0, 0.55, 0), Vector3(1.7, 0.75, 0.9), &"paint", Color(1.2, 1.0, 0.5, 0.5))
	b.box(g + Vector3(0, 0.1, 0), Vector3(1.9, 0.2, 1.0), &"rust", Color(0.8, 0.8, 0.8, 0.6), Basis.IDENTITY, false)
	b.can(g + Vector3(-0.5, 0.92, 0), 0.07, 0.07, &"plain", Color(0.9, 0.08, 0.05, 0.3), false)
	b.can(g + Vector3(0.55, 0.92, -0.2), 0.05, 0.7, &"rust", Color.WHITE, false)
	for k in 6:
		b.box(g + Vector3(-0.2 + k * 0.12, 0.6, 0.455), Vector3(0.05, 0.5, 0.02), &"char", Color.WHITE, Basis.IDENTITY, false)
	h.words("FUEL", g + Vector3(-0.5, 0.97, 0.2), 0.0, 36, Color(0.9, 0.85, 0.7))
	var cord := WLHandle.new()
	cord.position = g + Vector3(0.62, 0.75, 0.5)
	cord.reach = Vector3(0.14, 0.1, 0.1)
	cord.moved = _cord
	cord.taken = func(_h: Node3D) -> void: _cord_out = false
	add_child(cord)
	cord.set_meta("home", cord.position)
	cord.name = "Cord"
	Props._add(cord, Props._can(0.012, 0.13), Props._mat(Color(0.6, 0.08, 0.05), 0.5), Vector3.ZERO, Vector3(0, 0, PI / 2))
	_gen_sound = WLSounds.at(&"generator_loop", self, 4.0, 45.0, false)
	_gen_sound.position = g + Vector3(0, 0.6, 0)
	creature("creatures/twin_cal", Vector3(18.5, 0, -62.5), -1.0, 14.0)["keep"] = true
	h.dead(Vector3(17.0, 0, -71.5), 0.0, &"", Color.WHITE, 11.0)
	h.dead(Vector3(14.0, 0, -60.5), 0.5, &"", BURNT, 11.0)
	# They come when the engine starts.
	for p: Vector3 in [Vector3(4, 0, -52), Vector3(-5, 0, -60), Vector3(7, 0, -77), Vector3(-6, 0, -74), Vector3(9, 0, -56)]:
		dead(p, 0.0, &"", PALE if p.x > 5 else Color.WHITE, 60.0, {"when": func() -> bool: return power, "then": _hunt})


func _hunt(e: Enemy) -> void:
	e.set_meta("hunts", true)


func _chapel(h: WLHouse) -> void:
	h.block(Rect2(-24, -84, 10, 13), 3.4, &"brick", Color(0.8, 0.85, 0.9, 0.95), &"plaster", Color(1.1, 1.05, 1.0, 0.95), {"e": [WLHouse.gap(6.0, 1.3)], "s": [h.window(2.5, 0.8, 1.2, 2.9), h.window(7.5, 0.8, 1.2, 2.9)], "n": [h.window(2.5, 0.8, 1.2, 2.9), h.window(7.5, 0.8, 1.2, 2.9)]}, &"floor")
	h.words("CHAPEL", Vector3(-13.88, 2.7, -77.0), PI / 2, 100, Color(0.6, 0.58, 0.5))
	h.use(&"in")
	for k in 4:
		for s: float in [-1.0, 1.0]:
			var at := Vector3(-21.0 + k * 1.5, 0, -77.5 + s * 2.6)
			b.box(at + Vector3(0, 0.44, 0), Vector3(0.4, 0.05, 3.0), &"floor", WLFurniture.DARK)
			b.box(at + Vector3(0.2, 0.7, 0), Vector3(0.05, 0.6, 3.0), &"floor", WLFurniture.DARK, Basis.IDENTITY, false)
	b.box(Vector3(-23.3, 0.5, -77.5), Vector3(0.7, 1.0, 1.8), &"cloth", Color(1.1, 1.0, 0.95, 0.9))
	b.box(Vector3(-23.85, 2.1, -77.5), Vector3(0.08, 1.5, 0.12), &"floor", WLFurniture.DARK, Basis.IDENTITY, false)
	b.box(Vector3(-23.85, 2.4, -77.5), Vector3(0.08, 0.12, 0.8), &"floor", WLFurniture.DARK, Basis.IDENTITY, false)
	for k in 5:
		b.can(Vector3(-23.2, 1.0, -78.2 + k * 0.35), 0.02, 0.08 + 0.05 * (k % 3), &"plain", Color(0.9, 0.85, 0.7, 0.5), false)
	h.words("ONE VOICE", Vector3(-19.0, 2.4, -71.15), PI, 130, Color(0.35, 0.012, 0.012))
	h.loot(WLItems.make(&"water"), Vector3(-23.2, 1.1, -76.9))
	h.loot(WLItems.make(&"ration"), Vector3(-23.1, 1.03, -78.0))
	lamp_light(Vector3(-22.3, 1.5, -77.5), Color(1.0, 0.6, 0.25), 1.3, 6.0).add_child(HorrorLight.new())
	creature("creatures/choir", Vector3(-20.5, 0, -77.5), PI / 2, 15.0)["keep"] = true


func _radio(h: WLHouse) -> void:
	h.block(Rect2(-6, -94, 12, 11), 3.0, &"concrete", GREY, &"paint", ARMY, {"s": [WLHouse.gap(6.0), h.window(2.2, 1.2, 1.4), h.window(9.8, 1.2, 1.4)]})
	h.words("SIGNALS", Vector3(0, 2.6, -82.86), 0.0, 130, Color(0.55, 0.55, 0.45))
	radio_door = h.door(Vector3(-0.48, 0, -83), 0.0, 0.96, 1.0, &"metal", Color(0.8, 0.85, 0.75, 0.4), "power")
	radio_door.strength = 500
	h.words("NO POWER\nMAIN GENERATOR: MOTOR POOL", Vector3(1.4, 1.6, -82.86), 0.0, 50, Color(0.85, 0.75, 0.3))
	h.use(&"out")
	# The mast. One red light, once it has something to run on.
	var top := Vector3(0, 22, -90)
	for s: Vector3 in [Vector3(-1, 3.3, -89), Vector3(1, 3.3, -89), Vector3(0, 3.3, -91)]:
		b.tube([s, top], [0.06, 0.04], &"metal", Color(1.3, 0.7, 0.6, 0.5), 5)
	for k in 9:
		var t := k / 9.0
		for c: Array in [[Vector3(-1, 3.3, -89), Vector3(1, 3.3, -89)], [Vector3(1, 3.3, -89), Vector3(0, 3.3, -91)], [Vector3(0, 3.3, -91), Vector3(-1, 3.3, -89)]]:
			b.tube([(c[0] as Vector3).lerp(top, t), (c[1] as Vector3).lerp(top, t + 0.08)], [0.025, 0.025], &"metal", Color(1.1, 1.0, 0.95, 0.5), 4, 0.0, false)
	_mast_bulb = Props._mat(Color(0.3, 0.02, 0.02), 0.2)
	_mast_bulb.emission_enabled = true
	_mast_bulb.emission = Color(1, 0.05, 0.02)
	_mast_bulb.emission_energy_multiplier = 0.0
	Props._add(self, Props._can(0.14, 0.3, 0.1), _mast_bulb, top)
	_mast = lamp_light(Vector3(0, 3.0, -81.8), Color(1, 0.12, 0.05), 0.0, 9.0)
	_power_lights.append(lamp_light(Vector3(0, 2.6, -81.6), Color(1.0, 0.85, 0.6), 0.0, 8.0))
	_power_lights.append(lamp_light(generator_at + Vector3(0, 2.6, 0), Color(1.0, 0.85, 0.6), 0.0, 8.0))
	_power_lights.append(lamp_light(Vector3(0, 4.0, -52), Color(1.0, 0.85, 0.6), 0.0, 12.0))
	creature("creatures/listener", Vector3(0, 0, -87.5), 0.0, 10.0)["when"] = func() -> bool: return power


# --- What happens -------------------------------------------------------------

func step(dt: float, feet: Vector3) -> void:
	_hint(&"door", feet, Vector3(0, 0, -81.5), 3.5, "The radio room. No power. The sign says the generator is in the motor pool.", "FUEL THE GENERATOR", func() -> bool: return not power)
	_hint(&"gen", feet, generator_at, 3.0, "Empty. There has to be a fuel can somewhere. The dog handlers kept everything.", "FUEL: K-9 KENNELS", func() -> bool: return fuel < 1.0)
	_battery_step(feet)
	_fuel_step(dt)
	_scan_step(dt)
	_hunters()
	if power:
		var blink := 1.0 if fmod(Time.get_ticks_msec() * 0.001, 1.6) < 0.8 else 0.0
		_mast.light_energy = 2.0 * blink
		_mast_bulb.emission_energy_multiplier = 6.0 * blink
		if feet.z < -84.2 and absf(feet.x) < 5.5:
			WLHandle.drop_all(Game.player)
			set_physics_process(false)
			finished.emit(&"")
			return
	if not occupied(AABB(Vector3(4.2, -1, -6), Vector3(4.6, 4, 4.6))) and Rect2(4.4, -5.8, 4.2, 4.2).has_point(Vector2(feet.x, feet.z)):
		_safe_spot = Transform3D(Basis.IDENTITY, Vector3(5.2, 0, -3.8))
	elif feet.z < -45.0 and absf(feet.x) < 4.0 and _safe_spot.origin.z > -40.0:
		_safe_spot = Transform3D(Basis.IDENTITY, Vector3(0, 0, -44.0))


func _hint(key: StringName, feet: Vector3, at: Vector3, reach: float, words: String, goal: String, still: Callable) -> void:
	if _hints.has(key) or feet.distance_to(at) > reach:
		return
	_hints[key] = true
	if still.call():
		say("", "", words)
		survival.objective = goal


## The ward runs on a battery. It lasts until you are well inside.
func _battery_step(feet: Vector3) -> void:
	if battery <= 0.0 or not (feet.x < -10.0 and feet.x > -25.0 and feet.z < -27.0 and feet.z > -40.0):
		return
	battery = 0.0
	Sfx.play(&"generator_die", Vector3(-12, 1.5, -30), 4.0, 0.0)
	for l in _ward_lights:
		for c in l.get_children():
			c.queue_free()
		var t := l.create_tween()
		t.tween_property(l, "light_energy", 0.0, 1.4)
	# Now you hear how many of them there are.
	get_tree().create_timer(2.6).timeout.connect(func() -> void:
		for k in 7:
			var where := Vector3(rng.randf_range(-24, -10), 1.4, rng.randf_range(-39, -18))
			get_tree().create_timer(k * 0.55 + rng.randf() * 0.3).timeout.connect(func() -> void: Sfx.play(&"zombie_idle", where, 1.0, 0.25))
		for e: Enemy in get_tree().get_nodes_in_group("enemies"):
			if e.global_position.x < -9.0 and e is WLTurned:
				e.hear(Game.player.global_position))


func _fuel_step(dt: float) -> void:
	if fuel >= 1.0:
		return
	var cap := generator_at + Vector3(-0.5, 1.0, 0)
	for h in Game.player.hands:
		if h.item == null or h.item.title != "Fuel can":
			continue
		var spout := h.item.to_global(Vector3(0, 0.2, -0.15))
		if spout.distance_to(cap) < 0.42 and h.item.global_basis.y.y < 0.6:
			var was := fuel
			fuel = minf(1.0, fuel + dt / 3.5)
			h.buzz(0.2, 0.02)
			if int(was * 5.0) != int(fuel * 5.0):
				Sfx.play(&"can_slosh", cap, 2.0)
			if fuel >= 1.0:
				h.item.mass = 1.2
				h.item.title = "Empty fuel can"
				survival.objective = "PULL THE CORD"
				say("", "", "Full. Now the cord. Pull it hard.", 3.0)


## Each hard pull turns it over once. The third one catches.
func _cord(at: Vector3) -> void:
	var cord := get_node("Cord") as WLHandle
	var home: Vector3 = cord.get_meta("home")
	var out := minf(at.distance_to(home), 0.85)
	var speed := (out - _cord_was) / get_physics_process_delta_time()
	_cord_was = out
	cord.position = home + (at - home).normalized() * out
	if out < 0.15:
		_cord_out = false
	if out > 0.5 and speed > 0.6 and not _cord_out:
		_cord_out = true
		if power:
			return
		Sfx.play(&"generator_start", generator_at, 0.0)
		Game.noise(generator_at, 25.0)
		for h in Game.player.hands:
			h.buzz(0.9, 0.2)
		if fuel >= 1.0:
			_pulls += 1
			if _pulls >= 3:
				start_power()


func start_power() -> void:
	if power:
		return
	power = true
	_gen_sound.play()
	radio_door.locked = ""
	for l in _power_lights:
		l.light_energy = 1.8
	Game.noise(generator_at, 80.0)
	survival.objective = "RADIO ROOM  GO NOW"
	say("", "", "It's running. And everything on this base just heard it.")


## Whoever came for the engine keeps coming.
func _hunters() -> void:
	if not power:
		return
	for e: Node in get_tree().get_nodes_in_group("enemies"):
		if e.has_meta("hunts") and e is WLTurned and e.mode == Zombie.Mode.WAITING:
			e.hear(Game.player.global_position)


## Takes a finger. It does not ask whose.
func _scan_step(dt: float) -> void:
	_scan_wait -= dt
	if armory_door.locked != "print" or _scan_wait > 0.0:
		return
	for h in Game.player.hands:
		var near := h.global_position.distance_to(scanner_at)
		if h.item:
			near = minf(near, h.item.global_position.distance_to(scanner_at))
		if near > 0.15:
			continue
		_scan_wait = 1.5
		if has_print(h.item):
			armory_door.locked = ""
			_scan_mat.emission = Color(0.1, 0.9, 0.15)
			Sfx.play(&"answering_beep", scanner_at, 2.0, 0.0)
			say("", "ARMORY", "Welcome back, Corporal.", 3.0)
			h.buzz(0.6, 0.1)
		else:
			Sfx.play(&"gun_empty", scanner_at)
			if not _hints.has(&"print"):
				_hints[&"print"] = true
				say("", "ARMORY", "Print not recognized. Present a registered finger.", 4.0)
		return


static func has_print(i: Item) -> bool:
	if i is BitItem:
		return i.kind == &"finger"
	if i is LimbItem:
		return String(i.part).ends_with("Arm") or String(i.part).ends_with("Hand")
	return false
