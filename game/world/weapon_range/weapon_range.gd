class_name WeaponRange
extends HoldingRoom
## Test room for everything in weapons/: racks along the left wall, ammunition on
## the tables, and the same bell for another zombie.

const WALL: Array[Array] = [
	["fire_axe", "sledgehammer", "shovel", "pitchfork", "baseball_bat"],
	["m4_rifle", "pump_shotgun", "hunting_rifle", "crowbar", "machete"],
]
const TABLE: Array[String] = ["m9_pistol", "revolver", "flare_gun", "nail_gun", "hatchet", "claw_hammer", "cleaver",
	"kitchen_knife", "meat_hook", "screwdriver", "chainsaw", "fuel_can", "petrol_bottle", "petrol_bottle", "severed_arm", "rib", "rock", "rock"]
const SUPPLIES: Array[String] = ["mag_m9", "mag_m9", "mag_m4", "mag_m4", "box_9mm", "box_556", "box_12g", "box_357", "box_308",
	"shell_flare", "shell_flare", "nail_strip", "nails", "pencil", "pencil", "whetstone", "flashlight"]

var bench := Vector3(-1.1, 0.82, 3.25)
var made: Array[Node3D] = []


func _ready() -> void:
	super()
	var steel := grime(Color(0.30, 0.31, 0.31), Color(0.19, 0.085, 0.035), Color.BLACK, -1.0, 0.0, 0.45, 0.7, 1.6)
	block(Vector3(3.6, 0.04, 0.8), bench - Vector3(0, 0.02, 0), steel)
	for x: float in [-1.7, 1.7]:
		block(Vector3(0.05, 0.78, 0.7), Vector3(bench.x + x, 0.39, bench.z), steel)
	# Work lamps, so the racks can be read.
	for at: Vector3 in [Vector3(-1.4, 2.3, 1.8), Vector3(1.6, 2.3, 0.4)]:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.88, 0.72)
		lamp.light_energy = 1.6
		lamp.omni_range = 5.0
		add_child(lamp)
		lamp.position = at
	# Something wooden to nail boards and hands to.
	block(Vector3(1.6, 2.2, 0.06), Vector3(1.9, 1.1, -D / 2 + 0.06), Props._mat(Color(0.33, 0.21, 0.11), 0.85))


func begin(player: Player) -> void:
	super.begin(player)
	stock()


func put(id: String, at: Vector3, turn: Basis) -> Node3D:
	var n := Game.make("weapons/" + id)
	if n == null:
		return null
	add_child(n)
	n.global_transform = Transform3D(turn, at)
	made.append(n)
	return n


func stock() -> void:
	# Long things hang on the left wall, flat against it.
	for row in WALL.size():
		for i in WALL[row].size():
			var z := 2.6 - i * 0.18 if row == 0 else 0.9
			var n := put(WALL[row][i], Vector3(-W / 2 + 0.09, 1.05, z), Basis(Vector3.RIGHT, PI / 2)) if row == 0 \
				else put(WALL[row][i], Vector3(-W / 2 + 0.07, 1.95 - i * 0.22, z), Basis.IDENTITY)
			if n is RigidBody3D:
				n.freeze = true
	for i in TABLE.size():
		var at := bench + Vector3(-1.6 + (i % 9) * 0.40, 0.09, -0.19 + 0.38 * floorf(i / 9.0))
		put(TABLE[i], at, Basis(Vector3.FORWARD, PI / 2))
	for i in SUPPLIES.size():
		put(SUPPLIES[i], table_top + Vector3(-0.24 + (i % 3) * 0.2, 0.07, -0.68 + floorf(i / 3.0) * 0.17), Basis.IDENTITY)
	for i in 3:
		put("board", Vector3(2.7, 0.3, 2.2 + i * 0.2), Basis.IDENTITY)
