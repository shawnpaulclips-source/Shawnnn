class_name CreatureRoom
extends Level
## Test yard for every creature. Press a name on the board and it appears in the
## middle. The bench has what they want: meat, treats, water, tags, eyes.

const W := 15.0
const NAMES := ["biscuit", "dog_pack", "zombie_cat", "rat_swarm", "cook", "nurse_adeline", "radio_man",
	"sergeant_pike", "the_twins", "collector", "choir", "burnt_man", "surgeon", "old_maggie", "listener"]
const BENCH := Vector3(2.4, 0.9, 4.6)
const BOARD := Vector3(-2.6, 1.25, 4.4)
const SPOT := Vector3(0, 0, -2.0)

var creature: Enemy
var _keys: Array[Node3D] = []
var _down := -1


func _ready() -> void:
	start = Transform3D(Basis.IDENTITY, Vector3(0, 0, 5.2))
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.045, 0.05, 0.035)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.66, 0.70)
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.85, 0.5, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.3
	add_child(sun)
	var ground := Props._mat(Color(0.17, 0.155, 0.125), 0.95)
	var wall := Props._mat(Color(0.25, 0.25, 0.21), 0.9)
	var wood := Props._mat(Color(0.24, 0.16, 0.09), 0.85)
	var steel := Props._mat(Color(0.16, 0.17, 0.16), 0.5, 0.6)
	solid(Vector3(W, 0.2, W), Vector3(0, -0.1, 0), ground)
	for s in [-1.0, 1.0]:
		solid(Vector3(0.3, 2.6, W), Vector3(s * W / 2, 1.3, 0), wall)
		solid(Vector3(W, 2.6, 0.3), Vector3(0, 1.3, s * W / 2), wall)
	# A high shelf: where the cat sits.
	solid(Vector3(2.4, 0.12, 0.8), Vector3(3.6, 1.9, -5.6), wood)
	solid(Vector3(0.12, 1.84, 0.7), Vector3(4.7, 0.92, -5.6), wood)
	solid(Vector3(0.12, 1.84, 0.7), Vector3(2.5, 0.92, -5.6), wood)
	solid(Vector3(1.9, 0.06, 0.7), BENCH - Vector3(0, 0.03, 0), wood)
	for x in [-0.85, 0.85]:
		solid(Vector3(0.08, 0.84, 0.6), BENCH + Vector3(x, -0.48, 0), wood)
	_build_board(steel)


func solid(size: Vector3, at: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b
	body.add_child(c)
	Props._add(body, Props._box(size.x, size.y, size.z), mat, Vector3.ZERO)
	add_child(body)


func _build_board(steel: Material) -> void:
	var board := Node3D.new()
	board.position = BOARD
	board.rotation.y = 0.9
	add_child(board)
	Props._add(board, Props._box(0.86, 1.02, 0.04), steel, Vector3(0, 0, -0.03))
	for i in NAMES.size():
		var key := Node3D.new()
		key.position = Vector3((i % 2) * 0.41 - 0.2, 0.42 - (i / 2) * 0.12, 0.0)
		board.add_child(key)
		Props._add(key, Props._box(0.38, 0.095, 0.03), Props._mat(Color(0.34, 0.07, 0.05) if i > 3 else Color(0.28, 0.24, 0.11), 0.6), Vector3.ZERO)
		var l := Label3D.new()
		l.text = String(NAMES[i]).capitalize().to_upper()
		l.font_size = 44
		l.pixel_size = 0.0009
		l.outline_size = 0
		l.modulate = Color(0.95, 0.9, 0.75)
		l.position.z = 0.017
		key.add_child(l)
		_keys.append(key)


func begin(_player: Player) -> void:
	var things: Array[Item] = [DogTreat.new(), DogTreat.new(), DogTreat.new(), ChewBone.new(), Props.bottle(),
		Props.bottle(), Props.bandage(), Props.ration(), DogTags.new(), DogGear.make(&"helmet"), DogGear.make(&"vest"), DogGear.make(&"bandana")]
	for i in things.size():
		add_child(things[i])
		things[i].global_position = BENCH + Vector3(-0.8 + (i % 6) * 0.32, 0.12, -0.17 + (i / 6) * 0.34)


func retry(_player: Player) -> void:
	clear()


func clear() -> void:
	if creature and is_instance_valid(creature):
		for h in Game.player.hands:
			if h.gripping:
				h.gripping = null
		creature.queue_free()
	creature = null


func summon(title: String) -> Enemy:
	clear()
	creature = Game.make("creatures/" + title)
	if creature == null:
		return null
	var at := SPOT
	if title == "zombie_cat":
		at = Vector3(3.4, 1.96, -5.5)
	return spawn(creature, at)


func _physics_process(_dt: float) -> void:
	var now := -1
	for i in _keys.size():
		for h in Game.player.hands:
			var local := _keys[i].global_transform.affine_inverse() * h.global_position
			if absf(local.x) < 0.18 and absf(local.y) < 0.045 and absf(local.z) < 0.09:
				now = i
	if now != _down and now >= 0:
		summon(NAMES[now])
		Sfx.play(&"item_grab", _keys[now].global_position)
	if now >= 0 or _down >= 0:
		for i in _keys.size():
			_keys[i].position.z = -0.012 if i == now else 0.0
	_down = now
