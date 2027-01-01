class_name Survivor
extends Zombie
## A living person in the wasteland. Armed, they hold you off. Caught
## without a weapon, or before they can aim, they freeze with their hands up.
## Metal bars make them a captive who follows, waits, carries, searches and
## distracts the dead. Fear makes them obey, trust makes them stay.

## Another body took a bite out of them while they lay there, dead or out cold.
signal eaten(by: Zombie)

enum Mood { ROAM, GUARD, YIELD, RUN, CAPTIVE, PARTNER, CHARGE }
## Loners keep you away. Violent ones come for you, and fake giving up. Sour ones
## needle you and drag their feet. Friendly ones mean it. Tricksters act friendly
## until your back is turned.
enum Temper { RANDOM = -1, LONER, VIOLENT, SOUR, FRIENDLY, TRICKSTER }

const TEMPER_ODDS: Array[float] = [0.25, 0.25, 0.2, 0.12, 0.18]
const GUN_ODDS: Array[float] = [0.5, 0.5, 0.25, 0.3, 0.25]
## Seconds a trickster plays along before looking for a chance.
const PATIENCE := 45.0

## One is picked when the game starts and kept. Missing files use the stand-in.
const BODIES: Array[String] = [
	"res://models/people/survivor_man.glb", "res://models/people/survivor_woman.glb"]
const WALK := 1.25
const RUN := 2.7
const SIGHT := 14.0
## Real seconds their hands stay up after you look away.
const NERVE := 3.0
const SACK_LIMIT := 15.0
const INFECTION_SECONDS := 600.0
## Seconds of work on one meal and drink.
const HUNGER_SECONDS := 600.0

## Who this is. The game remembers by it, so give each house its own.
@export var id: StringName = &""
@export var temper := Temper.RANDOM
## Set before adding. -1 picks at random, 0 unarmed, 1 armed.
@export var armed := -1

var mood := Mood.ROAM
var fear := 0.2
var trust := 0.0
var hunger := 0.0
## Follow, stay, fetch, search or bait.
var order: StringName = &"follow"
var gun: Item
## A knife or the like, held when there is no gun.
var blade_item: Item
var rounds := 7
var carried: Item
var sack: Array[Item] = []
## Seconds until a bite turns them, or -1.
var infected := -1.0
var saying: StringName

var _home := Vector3.ZERO
var _goal := Vector3.INF
var _pause := 1.0
var _yield_left := 0.0
var _aimed := 0.0
var _seen := 0.0
var _unseen := 99.0
var _warned := 0.0
var _angry := 0.0
var _reload := 0.0
var _gun_up := 0.0
var _winded := 0.0
var _alone := 0.0
var _hurt_wait := 0.0
var _way := Vector3.ZERO
var _dodge := 0.0
var _stoop := 0.0
var _stoop_at := Vector3.ZERO
var _work := 0.0
var _task_item: Item
var _task_at := Vector3.ZERO
var _returning := false
var _found := false
var _offer: Item
var _eating := 0.0
var _hold_out := 0.0
var _hands: Dictionary[String, Vector3] = {}
var _close_by := false
var _said: Dictionary[StringName, float] = {}
var _clock := 0.0
var _hate_check := 0.0
var _caption: Label3D
var _caption_left := 0.0
var _voice: AudioStreamPlayer3D
var _bag: Node3D
var _signals := HandSignals.new()
var _swing := 0.0
var _scheme := 0.0
var _greeted := false
var _sulk := 0.0
## You hurt or threatened them, so the smiling is over.
var _grudge := false
var _waiting_order: Array = []
var _hiding := false
var _daze := 0.0
var _out_left := 0.0
## Places already searched, shared so leaving and coming back finds nothing new.
static var _picked_clean: Dictionary[Vector3i, bool] = {}


func _ready() -> void:
	if id == &"":
		id = StringName("%s_%d_%d" % [Game.level.name if Game.level else &"", roundi(position.x), roundi(position.z)])
	# Whoever was taken, killed or left somewhere does not come back with the level.
	if state_of(id) in [&"captive", &"partner", &"dead", &"left"]:
		process_mode = Node.PROCESS_MODE_DISABLED
		queue_free()
		return
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([id, Game.flags.get_or_add(&"survivor_seed", randi())])
	if temper == Temper.RANDOM:
		temper = dice.rand_weighted(PackedFloat32Array(TEMPER_ODDS)) as Temper
	if armed < 0:
		armed = 1 if dice.randf() < GUN_ODDS[temper] else 0
	if body_glb == "":
		body_glb = BODIES[dice.randi() % BODIES.size()]
	wounds.mortal = true
	super._ready()
	add_to_group("people")
	mode = Mode.HUNTING
	_home = global_position
	_goal = _home
	_look_alive()
	_build_extras()
	if armed == 1:
		_arm.call_deferred()
	elif temper == Temper.VIOLENT:
		_take_blade.call_deferred(Knife.new())
	_note(&"free")
	Game.level_changed.connect(_on_level)


func _old_wounds() -> void:
	pass


## The shared body is drawn rotten and its eyes throw light back. This one is alive.
func _look_alive() -> void:
	for e in model.eyes:
		if e.material_override is StandardMaterial3D:
			var m: StandardMaterial3D = e.material_override.duplicate()
			m.emission_enabled = false
			e.material_override = m
		elif e.material_override is ShaderMaterial:
			e.material_override.set_shader_parameter("shine_strength", 0.0)
			e.material_override.set_shader_parameter("white", Color(0.85, 0.82, 0.78))
	for bone in model.skins:
		_living(model.skins[bone].material_override as ShaderMaterial)
	for s in model.whole.mesh.get_surface_count():
		_living(model.whole.get_surface_override_material(s) as ShaderMaterial)


static func _living(m: ShaderMaterial) -> void:
	if m == null:
		return
	m.set_shader_parameter("skin_a", Color(0.62, 0.45, 0.36))
	m.set_shader_parameter("skin_b", Color(0.50, 0.34, 0.27))
	m.set_shader_parameter("rot_glow", Color.BLACK)
	m.set_shader_parameter("corrosion", 0.0)


func _build_extras() -> void:
	_caption = Label3D.new()
	_caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_caption.font_size = 56
	_caption.pixel_size = 0.0011
	_caption.outline_size = 14
	_caption.modulate = Color(0.96, 0.93, 0.84)
	_caption.outline_modulate = Color(0.03, 0.03, 0.03, 0.9)
	_caption.width = 620.0
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_caption.render_priority = 20
	_caption.outline_render_priority = 19
	_caption.top_level = true
	_caption.visible = false
	add_child(_caption)
	_voice = AudioStreamPlayer3D.new()
	_voice.unit_size = 4.0
	_voice.top_level = true
	add_child(_voice)
	_bag = Node3D.new()
	_bag.top_level = true
	add_child(_bag)
	var canvas := Props._mat(Color(0.27, 0.25, 0.17), 0.95)
	Props._add(_bag, Props._box(0.27, 0.34, 0.13), canvas, Vector3.ZERO)
	Props._add(_bag, Props._box(0.28, 0.10, 0.145), Props._mat(Color(0.20, 0.18, 0.12), 0.95), Vector3(0, 0.13, 0))
	_signals.marker = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.10
	ring.outer_radius = 0.125
	ring.rings = 20
	ring.ring_segments = 5
	_signals.marker.mesh = ring
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.95, 0.62, 0.18)
	_signals.marker.material_override = glow
	_signals.marker.top_level = true
	_signals.marker.visible = false
	add_child(_signals.marker)


func _arm() -> void:
	var made := Game.make("weapons/m9_pistol") if ResourceLoader.exists("res://weapons/m9_pistol.gd") or ResourceLoader.exists("res://weapons/m9_pistol.tscn") else null
	take_gun(made if made is Item else StandinPistol.new())


func _take_blade(new_blade: Item) -> void:
	blade_item = new_blade
	_attach(blade_item)


## Puts a gun in their right hand.
func take_gun(new_gun: Item) -> void:
	_drop_blade()
	gun = new_gun
	armed = 1
	_attach(gun)


# --- Every step ---------------------------------------------------------------

func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	_clock += dt
	_follow_gear()
	_show_caption(dt)
	if mode != Mode.DEAD:
		_body_needs(dt)


func is_calm() -> bool:
	return not mood in [Mood.GUARD, Mood.CHARGE] or mode == Mode.DEAD or is_out()


func is_armed() -> bool:
	return gun != null


func is_held_captive() -> bool:
	return mood == Mood.CAPTIVE


func _think(dt: float) -> void:
	if mode == Mode.DEAD:
		super._think(dt)
		_signals.marker.visible = false
		return
	if is_out():
		_lie_there(dt)
		return
	_daze = maxf(0.0, _daze - dt * 0.05)
	var real := dt / Engine.time_scale
	sim.muscle = move_toward(sim.muscle, clampf(0.35 + wounds.blood, 0.0, 1.0), dt * 0.9)
	_hurt_wait = maxf(0.0, _hurt_wait - dt)
	_angry = maxf(0.0, _angry - dt)
	_reload = maxf(0.0, _reload - dt)
	_eating = maxf(0.0, _eating - dt)
	_stoop = move_toward(_stoop, 0.0, dt * 1.5)
	_way = Vector3.ZERO
	if not _legs_work():
		mode = Mode.CRAWLING
	var player := Game.player
	if player == null:
		_move(0.0, dt)
		return
	_sense(player, real)
	_check_gear()
	match mood:
		Mood.ROAM: _roam(player, dt)
		Mood.GUARD: _guard(player, dt)
		Mood.YIELD: _yield(player, dt, real)
		Mood.RUN: _run(player, dt)
		Mood.CHARGE: _charge(player, dt)
		Mood.CAPTIVE, Mood.PARTNER: _serve(player, dt)


func _sense(player: Player, real: float) -> void:
	var far := global_position.distance_to(player.global_position)
	_close_by = far < 7.0
	_aimed = _aimed + real if _threatened(player) else 0.0
	var to := (player.camera.global_position - sim.pos[&"Head"])
	var front := to.normalized().dot(global_basis.z) > 0.1 or far < 2.0 or mood != Mood.ROAM
	if far < SIGHT and front and _clear(sim.pos[&"Head"], player.camera.global_position):
		_seen += real
		_unseen = 0.0
	else:
		_seen = 0.0
		_unseen += real


## True when a gun points at them, or a blade is raised at someone unarmed.
func _threatened(player: Player) -> bool:
	for h in player.hands:
		var it := h.item
		if it == null:
			continue
		if is_gun(it):
			if _points_at_me(it):
				return true
		elif gun == null and it.has_blade():
			var base := it.to_global(it.blade_base)
			var tip := it.to_global(it.blade_tip)
			var to := sim.pos[&"UpperChest"] - base
			var raised := base.y > player.camera.global_position.y - 0.25
			if to.length() < 3.0 and (raised or (tip - base).normalized().dot(to.normalized()) > 0.9):
				return true
	return false


static func is_gun(it: Item) -> bool:
	return it.is_in_group("guns") or it.get("muzzle_dir") != null


static func aim_of(it: Item) -> Array[Vector3]:
	var from: Variant = it.get("muzzle")
	var dir: Variant = it.get("muzzle_dir")
	return [it.to_global(from if from is Vector3 else Vector3.ZERO),
		(it.global_basis * (dir if dir is Vector3 else Vector3.FORWARD)).normalized()]


func _points_at_me(it: Item) -> bool:
	var ray := aim_of(it)
	for j: StringName in [&"Head", &"UpperChest", &"Hips"]:
		if not sim.has(j):
			continue
		var to := sim.pos[j] - ray[0]
		var along := to.dot(ray[1])
		# A little generous, and more so far away, because nobody aims like a laser.
		if along > -0.1 and along < 18.0 and (to - ray[1] * along).length() < 0.24 + along * 0.05:
			return _clear(ray[0], sim.pos[j])
	return false


func _clear(from: Vector3, to: Vector3) -> bool:
	return sim.space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()


# --- Free ---------------------------------------------------------------------

func _roam(player: Player, dt: float) -> void:
	# Caught before they could raise the gun: they give up, armed or not.
	if _aimed > 0.12:
		give_up()
		return
	if _seen > 0.35:
		if temper in [Temper.FRIENDLY, Temper.TRICKSTER] and not _grudge:
			_greet(player, dt)
			return
		if temper == Temper.SOUR and _angry == 0.0:
			_needle(player, dt)
			return
		if temper == Temper.VIOLENT:
			say(&"S27")
			mood = Mood.GUARD if gun else Mood.CHARGE
			_angry = 20.0
			_winded = 0.0
			return
		if gun:
			mood = Mood.GUARD
			_warned = 0.0
			say(&"S01")
			return
		if global_position.distance_to(player.global_position) < 6.0:
			say(&"S22")
			mood = Mood.RUN
			_winded = 0.0
			return
	if gun == null and _fetch_gun(player, dt):
		return
	_pause -= dt
	if _pause > 0.0:
		_move(0.0, dt)
		return
	if _go_to(_goal, WALK * 0.7, 0.4, dt):
		_pause = randf_range(1.5, 5.0)
		_goal = _home + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))


## Walks up smiling. The gift is real whether or not they are.
func _greet(player: Player, dt: float) -> void:
	say(&"S30" if temper == Temper.FRIENDLY else &"S31", 30.0)
	if not _go_to(player.global_position, WALK, 1.7, dt):
		return
	mood = Mood.PARTNER
	trust = maxf(trust, 0.6)
	order = &"follow"
	_scheme = 0.0
	_note(&"partner")
	if not _greeted and _can_carry():
		_greeted = true
		var gift := Props.ration() if randf() < 0.5 else Props.bottle()
		get_parent().add_child(gift)
		gift.global_position = hands_position()
		hold(gift)
		order = &"fetch"
		_hold_out = 0.0


## Stands there and makes remarks.
func _needle(player: Player, dt: float) -> void:
	_face(player.global_position, dt)
	_move(0.0, dt)
	if global_position.distance_to(player.global_position) < 8.0 and _clock - (_said.get(&"needle", -99.0) as float) > 13.0:
		_said[&"needle"] = _clock
		say([&"S34", &"S35", &"S36", &"S37"].pick_random(), 50.0)


## Comes at you with a blade or bare hands. A gun stops them only from far off.
func _charge(player: Player, dt: float) -> void:
	var far := (player.global_position - global_position).length()
	if _aimed > 0.25 and far > 3.0:
		give_up()
		return
	if not bound.is_empty() or _unseen > 8.0:
		mood = Mood.CAPTIVE if not bound.is_empty() else Mood.ROAM
		return
	_winded += dt
	if far > 1.0:
		_swing = maxf(0.0, _swing - dt)
		_go_to(player.global_position, RUN if _winded < 8.0 else WALK * 1.3, 0.85, dt)
		return
	_face(player.global_position, dt)
	_move(0.0, dt)
	if sim.muscle < 0.6 or not grips.is_empty() or not wounds.arm_works("Right"):
		_swing = 0.0
		return
	var before := _swing
	_swing += dt
	if before < 0.55 and _swing >= 0.55:
		player.hurt(16.0 if blade_item else 8.0, sim.pos[&"UpperChest"])
		Sfx.play(&"knife_stab" if blade_item else &"punch", player.camera.global_position)
	if _swing > 1.15:
		_swing = 0.0


## Runs for a dropped gun nobody else is closer to.
func _fetch_gun(player: Player, dt: float) -> bool:
	if not _can_use_hands() or _aimed > 0.0:
		return false
	for i: Item in get_tree().get_nodes_in_group("items"):
		if i.held_by or i.pack or not is_gun(i):
			continue
		var far := i.global_position.distance_to(global_position)
		if far < 5.0 and far < i.global_position.distance_to(player.global_position):
			if _go_to(i.global_position, RUN, 0.55, dt):
				_stoop = 1.0
				_stoop_at = i.global_position
				take_gun(i)
			return true
	return false


func _guard(player: Player, dt: float) -> void:
	if gun == null:
		give_up()
		return
	var far := global_position.distance_to(player.global_position)
	if _unseen > 6.0:
		mood = Mood.ROAM
		return
	_face(player.global_position, dt)
	_gun_up = move_toward(_gun_up, 1.0, dt * 3.0)
	var hands_up := _player_hands_up(player)
	if hands_up and _angry == 0.0:
		_warned = 0.0
		say(&"S18", 12.0)
		_move(0.0, dt)
		return
	if far < 5.0:
		_warned += dt
		say(&"S17", 9.0)
	else:
		_warned = maxf(0.0, _warned - dt)
	var shoot := _angry > 0.0 or _aimed > 0.25 or _warned > 3.5
	if shoot and _gun_up >= 1.0 and _unseen < 0.3 and _reload == 0.0:
		_shoot(player.camera.global_position - Vector3(0, 0.3, 0), 0.05)
	# Back off, keeping the gun on you.
	_way = (global_position - player.global_position) * Vector3(1, 0, 1)
	_move(WALK * 0.7 if far < 4.5 else 0.0, dt, false)


func _player_hands_up(player: Player) -> bool:
	for h in player.hands:
		if h.item or h.global_position.y < player.camera.global_position.y - 0.05:
			return false
	return true


func _shoot(at: Vector3, spread: float) -> void:
	_reload = 1.2
	var from := aim_of(gun)[0]
	if rounds <= 0:
		Sfx.play(&"gun_empty", from)
		say(&"S19")
		_drop_gun(global_basis.z + Vector3.UP)
		mood = Mood.RUN
		return
	rounds -= 1
	var dir := ((at - from).normalized() + Vector3(randfn(0, spread), randfn(0, spread), randfn(0, spread))).normalized()
	var reach := 30.0
	var wall := sim.space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * reach, 1))
	if not wall.is_empty():
		reach = from.distance_to(wall.position)
	Sfx.play(&"gunshot_pistol", from)
	Game.noise(from, 60.0)
	_flash(from)
	var hit: Enemy = null
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if e == self or e.global_position.distance_to(from) > reach + 1.0:
			continue
		var to := e.head_position() - from
		var along := to.dot(dir)
		if along > 0.0 and along < reach and (to - dir * along).length() < 1.9:
			hit = e
			reach = along
	var player := Game.player
	var chest := player.camera.global_position - Vector3(0, 0.35, 0)
	var ahead := (chest - from).dot(dir)
	if mood == Mood.GUARD and ahead > 0.0 and ahead < reach and (chest - from - dir * ahead).length() < 0.3:
		player.hurt(18.0, from)
	elif hit:
		hit.shot(from, from + dir * (reach + 1.0), 0.5)


func _flash(at: Vector3) -> void:
	var ball := SphereMesh.new()
	ball.radius = 0.05
	ball.height = 0.1
	ball.radial_segments = 8
	ball.rings = 4
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(1.0, 0.8, 0.4)
	var n := Props._add(get_parent(), ball, hot, Vector3.ZERO)
	n.global_position = at
	get_tree().create_timer(0.05).timeout.connect(n.queue_free)


# --- Giving up ----------------------------------------------------------------

func give_up() -> void:
	if mood in [Mood.CAPTIVE, Mood.PARTNER] or mode == Mode.DEAD:
		return
	if mood != Mood.YIELD:
		Sfx.play(&"hands_up", sim.pos[&"UpperChest"])
		say(&"S25" if not bound.is_empty() else (&"S38" if temper == Temper.SOUR else &"S02"))
		fear = minf(1.0, fear + 0.25)
	mood = Mood.YIELD
	_yield_left = NERVE


func _yield(player: Player, dt: float, real: float) -> void:
	_face(player.global_position, dt)
	_move(0.0, dt)
	_gun_up = 0.0
	# The violent ones only wait for you to come close and stop aiming.
	if temper == Temper.VIOLENT and _aimed == 0.0 and bound.is_empty() and grips.is_empty() and _daze < 0.5 \
			and global_position.distance_to(player.global_position) < 1.3 and not _bar_near():
		say(&"S28")
		mood = Mood.CHARGE
		_winded = 0.0
		return
	# A bar going on, or a hand holding them, keeps them still as well as a gun.
	if _aimed > 0.0 or not grips.is_empty() or _bar_near():
		_yield_left = NERVE
		return
	_yield_left -= real
	if _yield_left < NERVE - 1.0:
		say(&"S04", 20.0)
	if _yield_left > 0.0:
		return
	if not bound.is_empty():
		mood = Mood.CAPTIVE
	elif gun:
		mood = Mood.GUARD
		_warned = 1.0
	elif temper == Temper.VIOLENT:
		mood = Mood.CHARGE
		_winded = 0.0
	else:
		mood = Mood.RUN
		_winded = 0.0


## True while someone holds a metal bar within reach of them.
func _bar_near() -> bool:
	for h in Game.player.hands:
		if h.item is MetalBar and h.item.global_position.distance_to(sim.pos[&"Chest"]) < 1.1:
			return true
	return false


## A bar only goes on someone who has given up, is held, or is knocked down.
func resists_bar() -> bool:
	return mode != Mode.DEAD and not is_out() and bound.is_empty() and mood != Mood.YIELD and mood != Mood.PARTNER \
		and sim.muscle > 0.5 and grips.is_empty()


func tied(zone: StringName) -> void:
	if mode == Mode.DEAD:
		return
	_drop_gun(Vector3.UP)
	_drop_blade()
	if is_out():
		mood = Mood.CAPTIVE
		order = &"follow"
		_note(&"captive")
		return
	say(&"S05" if bound.size() == 1 else &"S06")
	Sfx.play(&"captive_struggle", sim.pos[&"Chest"])
	fear = minf(1.0, fear + 0.15)
	trust = maxf(0.0, trust - 0.1)
	if mood != Mood.CAPTIVE:
		mood = Mood.CAPTIVE
		order = &"follow"
	if zone != &"ankles" and carried:
		_let_go_item()
	_note(&"captive")


func untied(_zone: StringName) -> void:
	if mode == Mode.DEAD:
		return
	trust = minf(1.0, trust + 0.3)
	fear = maxf(0.0, fear - 0.15)
	if not bound.is_empty():
		return
	# Let loose, they stay if you have been decent, or if they are too scared to run.
	if trust >= 0.6:
		mood = Mood.PARTNER
		order = &"follow"
		say(&"S24")
		_note(&"partner")
	elif mood == Mood.CAPTIVE:
		say(&"S11")


func _run(player: Player, dt: float) -> void:
	if _aimed > 0.12 and gun == null:
		give_up()
		return
	if not grips.is_empty() and not bound.is_empty():
		give_up()
		return
	if gun and _seen > 0.3:
		mood = Mood.GUARD
		return
	_winded += dt
	if gun == null and _seen == 0.0 and _fetch_gun(player, dt):
		return
	var away := (global_position - player.global_position) * Vector3(1, 0, 1)
	if away.length() > SIGHT + 2.0 or (_unseen > 8.0 and away.length() > 8.0):
		mood = Mood.ROAM
		_home = global_position
		_goal = _home
		return
	_way = away.normalized()
	_move(RUN if _winded < 7.0 else WALK, dt)


# --- Working for you ----------------------------------------------------------

func _can_use_hands() -> bool:
	return not bound.has(&"wrists") and not bound.has(&"torso") and wounds.arm_works("Right")


## Bound wrists can still hold something in front of them. A pinned chest cannot.
func _can_carry() -> bool:
	return not bound.has(&"torso") and (wounds.arm_works("Right") or wounds.arm_works("Left"))


func _can_walk() -> bool:
	return not bound.has(&"ankles") and sim.muscle > 0.5 and grips.is_empty()


func _legs_work() -> bool:
	return wounds.leg_works("Left") and wounds.leg_works("Right")


func give_order(what: StringName, at := Vector3.ZERO, item: Item = null) -> void:
	if not mood in [Mood.CAPTIVE, Mood.PARTNER]:
		return
	if what in [&"fetch", &"search"] and not _can_carry():
		say(&"S26")
		return
	if what == &"bait" and mood == Mood.CAPTIVE and fear < 0.5:
		say(&"S14")
		return
	# Sour ones make you wait for it.
	if temper == Temper.SOUR and _sulk == 0.0 and what != &"stay":
		say(&"S39", 15.0)
		_sulk = 2.5
		_waiting_order = [what, at, item]
		return
	order = what
	_task_at = at
	_task_item = item
	_returning = false
	_found = false
	_hiding = what == &"search" and (temper == Temper.TRICKSTER or (temper == Temper.SOUR and randf() < 0.5))
	_work = 0.0
	if what == &"bait":
		say(&"S14")
		trust = maxf(0.0, trust - 0.35)
		fear = minf(1.0, fear + 0.1)
	elif what != &"stay":
		say(&"S08" if trust >= 0.5 else &"S07", 6.0)


func _serve(player: Player, dt: float) -> void:
	var far := global_position.distance_to(player.global_position)
	if far < 15.0:
		var heard := _signals.read(player, self, dt / Engine.time_scale)
		if not heard.is_empty() and (heard.order in [&"stay", &"follow"] or _nearest_helper(player)):
			give_order(heard.order, heard.get("at", Vector3.ZERO), heard.get("item"))
	else:
		_signals.marker.visible = false
	_take_offers(player)
	_think_escape(player, far, dt)
	if mood == Mood.PARTNER:
		_think_partner(player, far, dt)
	if not mood in [Mood.CAPTIVE, Mood.PARTNER]:
		return
	if _sulk > 0.0:
		_sulk -= dt
		_wait(player, dt)
		if _sulk <= 0.0 and not _waiting_order.is_empty():
			_sulk = -1.0
			give_order(_waiting_order[0], _waiting_order[1], _waiting_order[2])
			_waiting_order.clear()
			_sulk = 0.0
		return
	_sulk = 0.0
	if _aimed > 0.0 or _eating > 0.0:
		_face(player.global_position, dt)
		_move(0.0, dt)
		return
	if mood == Mood.PARTNER and gun and _cover_you(dt):
		return
	match order:
		&"follow": _follow(player, far, dt)
		&"stay": _wait(player, dt)
		&"fetch": _fetch(player, dt)
		&"search": _search(player, dt)
		&"bait": _bait(dt)


## One pointed order goes to one person, whoever is closest to you.
func _nearest_helper(player: Player) -> bool:
	var mine := global_position.distance_to(player.global_position)
	for p in get_tree().get_nodes_in_group("people"):
		if p is Survivor and p != self and p.mood in [Mood.CAPTIVE, Mood.PARTNER] and p._can_carry() and not p.is_out() \
				and not p.is_dead() and p.global_position.distance_to(player.global_position) < mine:
			return false
	return true


func _think_partner(player: Player, far: float, dt: float) -> void:
	# Keep a gun on a friend and you will not have one.
	if _aimed > 0.0:
		say(&"S32", 12.0)
		trust = maxf(0.0, trust - dt * 0.12)
		if trust < 0.3:
			give_up_as_friend()
		return
	if temper != Temper.TRICKSTER:
		return
	_scheme += dt
	if _scheme < PATIENCE or far > 2.6 or carried or not _can_use_hands():
		return
	var eye := player.camera
	if (-eye.global_basis.z).dot((sim.pos[&"Chest"] - eye.global_position).normalized()) < 0.2:
		_rob(player)


func give_up_as_friend() -> void:
	mood = Mood.ROAM
	trust = 0.0
	_grudge = true
	_note(&"free")
	give_up()


## Lifts what they can out of your pack and goes. Catch them to get it back.
func _rob(player: Player) -> void:
	_scheme = 0.0
	var got := 0
	if player.pack:
		var loot := player.pack.contents.duplicate()
		loot.sort_custom(func(a: Item, b: Item) -> bool: return a.is_in_group("food") and not b.is_in_group("food"))
		for i: Item in loot:
			if got < 2 and load_mass() + i.mass <= SACK_LIMIT:
				player.pack.remove(i)
				_stow(i)
				got += 1
	if got == 0:
		return
	Sfx.play(&"backpack_zip", player.back_position(), -6.0)
	trust = 0.0
	_grudge = true
	temper = Temper.LONER
	_note(&"free")
	mood = Mood.RUN
	_winded = 0.0
	get_tree().create_timer(2.0).timeout.connect(func() -> void:
		if is_instance_valid(self) and mood == Mood.RUN:
			say(&"S33"))


func _follow(player: Player, far: float, dt: float) -> void:
	if carried:
		_put_away(dt)
	if far < (1.7 if _speed < 0.1 else 1.35):
		_wait(player, dt)
		return
	_go_to(player.global_position, clampf((far - 1.0) * 1.4, WALK * 0.6, RUN * 0.9), 1.3, dt)


func _wait(player: Player, dt: float) -> void:
	_face(player.global_position, dt)
	_move(0.0, dt)


func _fetch(player: Player, dt: float) -> void:
	if carried:
		if _go_to(player.global_position, WALK * 1.3, 1.0, dt):
			_face(player.global_position, dt)
			if _hold_out == 0.0:
				say(&"S20", 8.0)
			_hold_out += dt
			if _hold_out > 6.0:
				_stow(carried)
				order = &"follow"
		return
	if not _is_loose(_task_item):
		order = &"follow"
		return
	if _go_to(_task_item.global_position, WALK * 1.3, 0.5, dt) and _pick_up(_task_item, dt):
		_hold_out = 0.0


func _search(player: Player, dt: float) -> void:
	if _returning:
		if _go_to(player.global_position, WALK * 1.3, 1.5, dt):
			say(&"S09" if _found and not _hiding else &"S21")
			order = &"follow"
		return
	if carried:
		_put_away(dt)
	# Loose things first, then drawers, pockets and rubble.
	if not _is_loose(_task_item):
		_task_item = _nearest_loose(_task_at)
	if _task_item:
		if _go_to(_task_item.global_position, WALK * 1.2, 0.5, dt) and _pick_up(_task_item, dt):
			_found = true
			_stow(carried)
			_task_item = null
		return
	if not _go_to(_task_at, WALK * 1.2, 0.6, dt):
		# Stuck against a wall or cupboard counts as being there.
		_work += dt * 0.3
		if _work < 6.0:
			return
	_work += dt
	_stoop = 0.8
	_stoop_at = _task_at if _task_at.distance_to(global_position) < 1.2 else global_position + global_basis.z * 0.4
	if _work < 7.0:
		return
	_returning = true
	var place := Vector3i((_task_at / 6.0).round())
	if _picked_clean.has(place):
		return
	_picked_clean[place] = true
	var thing := _rummage()
	if thing:
		get_parent().add_child(thing)
		thing.global_position = sim.pos[&"Hips"]
		_found = true
		_stow(thing)


func _rummage() -> Item:
	var luck := randf()
	if luck < 0.30:
		return null
	if luck < 0.48:
		return Props.ration()
	if luck < 0.66:
		return Props.bottle()
	if luck < 0.80:
		return Props.bandage()
	if luck < 0.90:
		return Props.magazine()
	return MetalBar.new()


func _bait(dt: float) -> void:
	var dead := _nearest_zombie(25.0)
	if dead == null:
		order = &"follow"
		return
	if _go_to(dead.global_position, WALK * 1.4, 3.0, dt) or global_position.distance_to(dead.global_position) < 3.0:
		_work += dt
		_face(dead.global_position, dt)
		if _work > 1.5:
			_work = 0.0
			Sfx.play(&"survivor_scared", sim.pos[&"Head"], 3.0)
			Game.noise(global_position, 20.0)
			_draw_the_dead(20.0)
	if global_position.distance_to(dead.global_position) < 1.8:
		# Lead them away at a walk they can almost match.
		_way = (global_position - dead.global_position) * Vector3(1, 0, 1)
		_move(WALK, dt)


## A partner with a gun shoots what gets close to either of you.
func _cover_you(dt: float) -> bool:
	var dead := _nearest_zombie(9.0)
	if dead == null or not _clear(sim.pos[&"Head"], dead.head_position()):
		_gun_up = move_toward(_gun_up, 0.0, dt * 2.0)
		return false
	_face(dead.global_position, dt)
	_gun_up = move_toward(_gun_up, 1.0, dt * 3.0)
	_move(0.0, dt)
	var at := dead.head_position()
	if dead is Zombie:
		at = dead._part_transform(&"Head") * dead.model.brain_centre
	if _gun_up >= 1.0 and _reload == 0.0 and global_basis.z.dot((dead.global_position - global_position).normalized()) > 0.9:
		_shoot(at, 0.012)
	return true


func _nearest_zombie(reach: float) -> Enemy:
	var best: Enemy = null
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if e == self or e.is_dead() or not e is Zombie or (e.is_calm() and order != &"bait"):
			continue
		var d := e.global_position.distance_to(global_position)
		if d < reach:
			reach = d
			best = e
	return best


## Makes the dead come for them instead of you, and gives the dead back to you after.
func _draw_the_dead(reach: float) -> void:
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if e is Zombie and not e is Survivor and e.global_position.distance_to(global_position) < reach:
			e.target = self


func _update_hunters() -> void:
	var player := Game.player
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if not e is Zombie or e is Survivor or e.target == null:
			continue
		var mine := e.global_position.distance_to(global_position)
		var yours := e.global_position.distance_to(player.global_position)
		if e.target == self:
			if mode == Mode.DEAD or (order != &"bait" and yours < mine * 0.7) or mine > 22.0:
				e.target = player
		elif e.target == player and mode != Mode.DEAD and not e.is_calm() and mine < yours * 0.6:
			e.target = self


func _think_escape(player: Player, far: float, dt: float) -> void:
	if mood != Mood.CAPTIVE or not _can_walk() or trust >= 0.6:
		_alone = 0.0
		return
	# The longer nobody is watching, the better running looks. Kindness buys time.
	var eye := player.camera
	var watched := (-eye.global_basis.z).dot((sim.pos[&"Chest"] - eye.global_position).normalized()) > 0.3
	if far < 6.0 or (watched and far < 14.0):
		_alone = maxf(0.0, _alone - dt * 2.0)
		return
	if order in [&"fetch", &"search", &"bait"]:
		return
	_alone += dt
	if _alone > 45.0 + 120.0 * trust - 15.0 * hunger:
		_alone = 0.0
		say(&"S12")
		mood = Mood.RUN
		_winded = 0.0


# --- Things in hands and sack -------------------------------------------------

## The point between their hands.
func hands_position() -> Vector3:
	var l := sim.pos.get(&"LeftHand", sim.pos[&"Chest"]) as Vector3
	var r := sim.pos.get(&"RightHand", l) as Vector3
	return l.lerp(r, 0.5) if sim.has(&"LeftHand") else r


func _is_loose(i: Item) -> bool:
	return i != null and is_instance_valid(i) and i.is_inside_tree() and i.is_in_group("items") \
		and i.held_by == null and i.pack == null and not i is Backpack and not i.has_meta("sheathed") \
		and i != carried and i != gun and i != blade_item and not sack.has(i) and i.mass <= 12.0


func _nearest_loose(at: Vector3) -> Item:
	var best: Item = null
	var near := 4.0
	for i: Item in get_tree().get_nodes_in_group("items"):
		if not _is_loose(i) or i is LimbItem or i is BitItem or load_mass() + i.mass > SACK_LIMIT:
			continue
		var d := i.global_position.distance_to(at)
		if d < near and absf(i.global_position.y - global_position.y) < 1.8:
			near = d
			best = i
	return best


func load_mass() -> float:
	var kg := 0.0
	for i in sack:
		kg += i.mass
	return kg


func _pick_up(i: Item, dt: float) -> bool:
	_stoop = 1.0
	_stoop_at = i.global_position
	_work += dt
	if _work < 0.7:
		return false
	_work = 0.0
	hold(i)
	return true


## Takes something in both hands.
func hold(i: Item) -> void:
	carried = i
	_attach(i)
	Sfx.play(&"item_grab", i.global_position, -4.0)


## Things they hold travel with them but stay free to be grabbed.
func _attach(i: Item) -> void:
	i.held_by = null
	i.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	i.freeze = true
	i.collision_layer = 0
	i.collision_mask = 0
	if i.get_parent():
		i.reparent(self)
	else:
		add_child(i)
	i.top_level = true


## Gives a held thing back to the world. Someone else's hand may already have it.
func _detach(i: Item) -> void:
	i.top_level = false
	i.visible = true
	i.collision_layer = 2
	i.collision_mask = 3
	if not i.is_in_group("items"):
		i.add_to_group("items")
	i.reparent(get_parent())
	if i.held_by == null:
		i.freeze = false


func _let_go_item() -> void:
	if carried:
		var i := carried
		carried = null
		_detach(i)


func _put_away(dt: float) -> void:
	_hold_out += dt
	if _hold_out > 2.5:
		_stow(carried)


func _stow(i: Item) -> void:
	carried = null
	_hold_out = 0.0
	if load_mass() + i.mass > SACK_LIMIT:
		_detach(i)
		return
	_attach(i)
	i.visible = false
	i.remove_from_group("items")
	sack.append(i)
	Sfx.play(&"item_stow", sim.pos[&"Chest"], -4.0)


## Gives back the last thing that went into the sack.
func unpack() -> Item:
	if sack.is_empty():
		return null
	var i: Item = sack.pop_back()
	i.global_position = _bag.global_position
	_detach(i)
	return i


func _follow_gear() -> void:
	if gun and gun.held_by == null:
		gun.global_transform = _gun_seat()
	if blade_item and blade_item.held_by == null:
		blade_item.global_transform = _blade_seat()
	if carried and carried.held_by == null:
		carried.global_transform = Transform3D(global_basis, hands_position() + global_basis.z * 0.06 + Vector3(0, 0.03, 0))
	var turn: Basis = _turns.get(&"UpperChest", global_basis)
	_bag.global_transform = Transform3D(turn, sim.pos[&"Chest"].lerp(sim.pos[&"UpperChest"], 0.6) - turn.z * 0.19)
	for i in sack:
		i.global_position = _bag.global_position


func _blade_seat() -> Transform3D:
	var fist := sim.pos.get(&"RightHandEnd", sim.pos[&"Chest"]) as Vector3
	var wrist := sim.pos.get(&"RightHand", fist) as Vector3
	var dir := (global_basis.z + Vector3(0, -0.5 if _swing > 0.0 else 0.4, 0)).normalized()
	return Transform3D(Basis.looking_at(dir, Vector3.UP), wrist.lerp(fist, 0.6))


func _gun_seat() -> Transform3D:
	var fist := sim.pos.get(&"RightHandEnd", sim.pos[&"Chest"]) as Vector3
	var wrist := sim.pos.get(&"RightHand", fist) as Vector3
	var dir := (fist - wrist).normalized()
	if mood == Mood.YIELD:
		dir = Vector3.UP
	elif _gun_up > 0.5 and Game.player:
		dir = (Game.player.camera.global_position - Vector3(0, 0.3, 0) - fist).normalized() if mood == Mood.GUARD else global_basis.z
	elif _gun_up < 0.1:
		dir = (Vector3.DOWN + global_basis.z * 0.5).normalized()
	if dir.is_zero_approx():
		dir = global_basis.z
	var barrel: Variant = gun.get("muzzle_dir")
	var fix := Basis(Quaternion(barrel if barrel is Vector3 else Vector3.FORWARD, Vector3.FORWARD))
	return Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else -global_basis.z) * fix, wrist.lerp(fist, 0.6))


## Notices when you have taken something out of their hands.
func _check_gear() -> void:
	if carried and carried.held_by:
		_let_go_item()
		if order == &"fetch":
			order = &"follow"
	if blade_item:
		if blade_item.held_by:
			var theirs := blade_item
			blade_item = null
			_detach(theirs)
			say(&"S03")
			if mood == Mood.CHARGE:
				mood = Mood.YIELD
				_yield_left = NERVE
		elif not wounds.arm_works("Right") or sim.muscle < 0.3:
			_drop_blade()
	if gun == null:
		return
	if gun.held_by:
		var taken := gun
		gun = null
		_detach(taken)
		say(&"S03")
		mood = Mood.YIELD if not mood in [Mood.CAPTIVE, Mood.PARTNER] else mood
		_yield_left = NERVE
		_gun_up = 0.0
	elif not wounds.arm_works("Right") or sim.muscle < 0.3:
		_drop_gun(Vector3.UP)


func _drop_gun(push: Vector3) -> void:
	if gun == null:
		return
	var i := gun
	gun = null
	_gun_up = 0.0
	_detach(i)
	if i.held_by == null:
		i.linear_velocity = push * 1.2
		i.angular_velocity = Vector3(3, 1, 4)
	Sfx.play(&"weapon_drop", i.global_position)


func _drop_blade() -> void:
	if blade_item:
		var i := blade_item
		blade_item = null
		_detach(i)
		Sfx.play(&"weapon_drop", i.global_position)


## Anything you hold out to their hands and let go of, they take.
func _take_offers(player: Player) -> void:
	var at := hands_position()
	if _offer:
		if not is_instance_valid(_offer):
			_offer = null
		elif _offer.held_by == null:
			var i := _offer
			_offer = null
			if _is_loose(i) and i.global_position.distance_to(at) < 0.6:
				receive(i)
		elif _offer.global_position.distance_to(at) > 0.45:
			_offer = null
		return
	for h in player.hands:
		var i := h.item
		if i and not i is Backpack and not (i is MetalBar and i.bend > 0.0) and i.global_position.distance_to(at) < 0.4:
			_offer = i


func receive(i: Item) -> void:
	if i.is_in_group("food"):
		var kind: String = i.get_meta("food_kind", "")
		if kind == "meat":
			say(&"S23")
			return
		i.queue_free()
		Sfx.play(&"drink" if kind == "water" else &"eat", sim.pos[&"Head"])
		hunger = maxf(0.0, hunger - 0.6)
		trust = minf(1.0, trust + 0.15)
		fear = maxf(0.0, fear - 0.05)
		_eating = 2.0
	elif i.title == "Bandage":
		i.queue_free()
		_bleeds.clear()
		wounds.blood = minf(1.0, wounds.blood + 0.5)
		bandaged(&"UpperChest")
	elif is_gun(i) and mood == Mood.PARTNER and gun == null and _can_use_hands():
		rounds = 7
		take_gun(i)
	elif _can_carry() and carried == null and load_mass() + i.mass <= SACK_LIMIT:
		_hold_out = 0.0
		hold(i)
	elif not _can_carry():
		say(&"S26")


# --- Being hurt ---------------------------------------------------------------

## The dead call this when they reach them instead of you. Someone who cannot
## fight back is eaten where they lie, and so is a corpse.
func hurt(amount: float, from: Vector3) -> void:
	var helpless := mode == Mode.DEAD or is_out()
	if helpless:
		_bite()
		var eater := _eater_near(from)
		if eater:
			eaten.emit(eater)
		if mode == Mode.DEAD:
			return
	wounds.blood -= amount * (0.02 if helpless else 0.008)
	Gore.spray(sim.pos[&"UpperChest"], (from - sim.pos[&"UpperChest"]).normalized(), 0.4)
	if not helpless:
		_cry()
	if infected < 0.0 and randf() < 0.35:
		infected = INFECTION_SECONDS
		say(&"S13")
	if wounds.dead():
		_die()
	elif order == &"stay" or order == &"bait":
		order = &"follow"


## Takes a mouthful out of whatever is nearest the teeth.
func _bite() -> void:
	var joint: StringName = [&"Chest", &"Spine", &"UpperChest", &"LeftUpperArm", &"RightUpperLeg", &"LeftUpperLeg"].pick_random()
	if not sim.has(joint) or wounds.is_gone(joint):
		joint = &"Chest"
	var plan := BodyPlan.PARTS[joint]
	var at := model.rest[joint].lerp(model.rest[plan[0]], randf_range(0.2, 0.8)) \
		+ Vector3(randf_range(-0.7, 0.7), 0, 1).normalized() * (plan[1] as float)
	_add_wound(joint, at, at + Vector3(randfn(0, 0.02), randfn(0, 0.02), 0), randf_range(0.02, 0.035), 0.9)
	var world := _part_transform(joint) * at
	Gore.spray(world, Vector3.UP, 0.5)
	Sfx.play(&"flesh_tear", world, -3.0)


func _eater_near(from: Vector3) -> Zombie:
	var best: Zombie = null
	var near := 1.5
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Zombie and e != self and not e.is_dead() and e.head_position().distance_to(from) < near:
			near = e.head_position().distance_to(from)
			best = e
	return best


# --- Out cold -----------------------------------------------------------------

## True while unconscious. The injury system keeps the time once it has one.
func is_out() -> bool:
	var shared: Variant = get("out_cold")
	return _out_left > 0.0 or (shared is float and shared > 0.0)


func go_out(seconds: float) -> void:
	if mode == Mode.DEAD:
		return
	_out_left = maxf(_out_left, seconds)
	_daze = 0.0
	sim.muscle = 0.0
	_speed = 0.0
	_caption_left = 0.0
	_signals.marker.visible = false
	_drop_gun(Vector3.UP)
	_drop_blade()
	_let_go_item()


func _lie_there(dt: float) -> void:
	sim.muscle = 0.0
	_way = Vector3.ZERO
	_speed = 0.0
	var drift := (sim.pos[&"Hips"] - global_position) * Vector3(1, 0, 1)
	global_position += drift * minf(1.0, dt * 6.0)
	_out_left -= dt
	if is_out():
		return
	# Comes round slowly, and remembers who did it.
	_out_left = 0.0
	sim.muscle = 0.05
	_angry = 0.0
	if not bound.is_empty():
		mood = Mood.CAPTIVE
		say(&"S29")
	else:
		mood = Mood.YIELD if temper != Temper.VIOLENT else Mood.CHARGE
		_yield_left = NERVE * 2.0
		_winded = 0.0


## Called when someone dresses a wound of theirs.
func bandaged(_joint: StringName) -> void:
	trust = minf(1.0, trust + 0.2)
	_grudge = false
	fear = maxf(0.0, fear - 0.1)
	_angry = 0.0
	say(&"S40", 20.0)


func _cry() -> void:
	if _hurt_wait > 0.0:
		return
	_hurt_wait = 0.8
	Sfx.play(&"survivor_hurt", sim.pos[&"Head"])


func _harmed(how_much: float) -> void:
	if mode == Mode.DEAD:
		return
	_cry()
	fear = minf(1.0, fear + 0.15 * how_much)
	trust = maxf(0.0, trust - 0.2 * how_much)
	_angry = 6.0
	_grudge = true
	if mood == Mood.PARTNER and trust < 0.3:
		mood = Mood.RUN
		_winded = 0.0
	elif mood == Mood.ROAM:
		mood = Mood.GUARD if gun else (Mood.CHARGE if temper in [Temper.VIOLENT, Temper.SOUR] else Mood.RUN)
		_winded = 0.0


func blade(source: int, base_was: Vector3, tip_was: Vector3, base: Vector3, tip: Vector3, dt: float) -> float:
	var deep := super.blade(source, base_was, tip_was, base, tip, dt)
	if deep > 0.0:
		_harmed(0.3)
	return deep


func blunt(source: int, was: Vector3, now: Vector3, radius: float, heaviness: float, open_hand: bool, dt: float) -> float:
	var speed := super.blunt(source, was, now, radius, heaviness, open_hand, dt)
	if speed > 0.0:
		_harmed(clampf(speed * 0.2, 0.2, 1.0))
		_swing = 0.0
		if sim.has(&"HeadTop") and mode != Mode.DEAD and not is_out():
			var on := Geometry3D.get_closest_point_to_segment(now, sim.pos[&"Head"], sim.pos[&"HeadTop"])
			if on.distance_to(now) < 0.1 + radius + 0.06 and speed > 2.0:
				_daze += speed * heaviness * (0.06 if open_hand else 0.16)
				if _daze >= 1.0:
					go_out(randf_range(45.0, 80.0))
		# A good knock near the gun sends it flying.
		if gun and speed > 2.5 and now.distance_to(gun.global_position) < 0.28:
			_drop_gun((now - was).normalized() + Vector3.UP)
	return speed


func shot(from: Vector3, to: Vector3, power: float) -> Vector3:
	var hit := super.shot(from, to, power)
	if hit != Vector3.INF:
		_harmed(1.0)
		wounds.blood -= 0.25 * power
		if gun and (power >= 0.5 or hit.distance_to(gun.global_position) < 0.3):
			_drop_gun((to - from).normalized() + Vector3.UP)
	return hit


## Noise makes them look, not attack.
func hear(at: Vector3) -> void:
	if mood == Mood.ROAM and mode != Mode.DEAD:
		_goal = global_position
		_pause = 1.5
		_face(at, 0.5)


func wake() -> void:
	pass


## An empty fist in the sack brings out what went in last.
func grab(hand: Object, at: Vector3) -> bool:
	if not sack.is_empty() and mode != Mode.DEAD and _bag_gap(at) < 0.09 and hand.has_method("take"):
		hand.take(unpack())
		return false
	return super.grab(hand, at)


func _bag_gap(at: Vector3) -> float:
	var local := (_bag.global_transform.affine_inverse() * at).abs() - Vector3(0.14, 0.18, 0.07)
	return local.max(Vector3.ZERO).length()


func _die() -> void:
	if mode == Mode.DEAD:
		return
	super._die()
	_drop_gun(Vector3.UP)
	_drop_blade()
	_let_go_item()
	while not sack.is_empty():
		unpack()
	_caption.visible = false
	_signals.marker.visible = false
	_update_hunters()
	_note(&"dead")


func _death_sound() -> void:
	Sfx.play(&"survivor_death", sim.pos[&"Neck"])


func _footstep() -> void:
	Sfx.play(&"survivor_footstep", global_position, -10.0)


func _body_needs(dt: float) -> void:
	_hate_check -= dt
	if _hate_check <= 0.0:
		_hate_check = 0.5
		_update_hunters()
	if _bleeds.is_empty():
		wounds.blood = minf(1.0, wounds.blood + dt * 0.004)
	if mood in [Mood.CAPTIVE, Mood.PARTNER]:
		hunger = minf(1.0, hunger + dt / HUNGER_SECONDS)
		if hunger > 0.75:
			say(&"S10", 60.0)
	if infected >= 0.0:
		infected -= dt
		if infected < 0.0:
			_turn()


## Dies and gets up as one of them, still wearing whatever bars are on.
func _turn() -> void:
	var bars: Array[MetalBar] = []
	for c in get_children():
		if c is MetalBar and c.is_wrapped():
			bars.append(c)
	_die()
	var risen := Zombie.new()
	risen.body_glb = body_glb
	risen.target = Game.player
	risen.position = position
	risen.rotation = rotation
	get_parent().add_child(risen)
	risen.wake()
	for b in bars:
		var zone := b.zone
		b.unwrap()
		b.wrap_on(risen, zone)
	for h in grips.keys():
		if h is Hand:
			h.gripping = null
	queue_free()


# --- Moving -------------------------------------------------------------------

func _face(at: Vector3, dt: float) -> void:
	var to := at - global_position
	if Vector2(to.x, to.z).length() > 0.05:
		_heading = rotate_toward(_heading, atan2(to.x, to.z), dt * 5.0)


## Walks toward a point. True once within `near` metres of it.
func _go_to(at: Vector3, speed: float, near: float, dt: float) -> bool:
	var to := (at - global_position) * Vector3(1, 0, 1)
	if to.length() <= near:
		_move(0.0, dt)
		return true
	_way = to.normalized()
	_move(speed, dt)
	return false


## Moves along _way, sliding around whatever is in front.
func _move(speed: float, dt: float, turn := true) -> void:
	if not _can_walk():
		speed = 0.0
	if mode == Mode.CRAWLING:
		speed = minf(speed, CRAWL_SPEED)
	speed *= clampf(wounds.blood * 1.3, 0.3, 1.0) * lerpf(1.0, 0.8, hunger) * (1.0 - 0.6 * minf(1.0, _daze))
	if mood == Mood.CAPTIVE and (bound.has(&"torso") or temper == Temper.SOUR):
		speed *= 0.8
	_speed = move_toward(_speed, speed, dt * 5.0)
	if speed > 0.0 and not _way.is_zero_approx():
		var dir := _way.normalized()
		_dodge = move_toward(_dodge, 0.0, dt * 0.8)
		for a: float in [_dodge, _dodge + 0.5, _dodge - 0.5, 1.1, -1.1, 1.7, -1.7, 2.4, -2.4]:
			var d := dir.rotated(Vector3.UP, a)
			if _open(d, 0.45):
				_dodge = a
				dir = d
				break
		_way = dir
		if turn:
			_heading = rotate_toward(_heading, atan2(dir.x, dir.z), dt * 6.0)
		if _open(dir, 0.28):
			global_position += dir * _speed * dt
	global_rotation = Vector3(0, _heading, 0)
	var drift := (sim.pos[&"Hips"] - global_position) * Vector3(1, 0, 1)
	global_position += drift * minf(1.0, dt * 3.0) * (1.0 if not grips.is_empty() or sim.muscle < 0.7 else 0.1)


func _open(dir: Vector3, reach: float) -> bool:
	for h: float in [0.35, 1.0]:
		var from := global_position + Vector3(0, h, 0)
		if not _clear(from, from + dir * reach):
			return false
	return true


# --- Looks --------------------------------------------------------------------

func _animate(dt: float) -> void:
	# Longer strides at speed, so a run is not a patter.
	_gait -= dt * _speed * 1.3 * (1.0 - 1.0 / (1.0 + _speed * 0.5))
	super._animate(dt)


func _animate_stand() -> void:
	var t := _clock
	var rest := model.rest
	var kneel := bound.has(&"ankles")
	var stride := 0.23 * (1.0 + _speed * 0.5) * clampf(_speed / 0.5, 0.0, 1.0)
	var go := global_basis.inverse() * _way if not _way.is_zero_approx() else Vector3.BACK
	var run := clampf((_speed - 1.4) / 1.2, 0.0, 1.0)
	var shake := (sin(t * 23.0) + sin(t * 17.0)) * 0.0025 * (fear if mood in [Mood.YIELD, Mood.CAPTIVE] else 0.0)
	var drop := 0.02 + run * 0.04 + _stoop * 0.38 + absf(sin(_gait * TAU)) * 0.02 * clampf(_speed, 0.0, 1.0)
	var hips := Vector3(shake + sin(_gait * TAU) * 0.012, rest[&"Hips"].y - drop, -_stoop * 0.12)
	if kneel:
		hips = Vector3(shake, rest[&"LeftUpperLeg"].y - rest[&"LeftLowerLeg"].y + 0.12, 0.0)
	var breath := sin(t * (1.6 + fear * 2.0)) * 0.008
	var lean := Basis(Vector3.RIGHT, 0.02 + run * 0.16 + _stoop * 0.75 + breath)
	_torso_targets(hips, lean, 0.02 + _stoop * 0.2)
	for side in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		var hip: Vector3 = hips + lean * (rest[StringName(side + "UpperLeg")] - rest[&"Hips"])
		var foot := rest[StringName(side + "Foot")]
		if kneel:
			_leg_targets(side, hip, Vector3(0.055 * s, 0.10, -0.36))
		else:
			var p := fposmod(_gait + (0.0 if s > 0.0 else 0.5), 1.0)
			var z := lerpf(1.0, -1.0, p / 0.6) if p < 0.6 else lerpf(-1.0, 1.0, (p - 0.6) / 0.4)
			var lift := 0.0 if p < 0.6 else sin((p - 0.6) / 0.4 * PI) * (0.08 + run * 0.12) * clampf(_speed * 2.0, 0.0, 1.0)
			_leg_targets(side, hip, Vector3(foot.x + go.x * z * stride, foot.y + lift, go.z * z * stride + 0.02 * s))
		var shoulder: Vector3 = hips + lean * (rest[StringName(side + "UpperArm")] - rest[&"Hips"])
		var pole := Vector3(0.5 * s, -1.0, -0.3)
		var want := shoulder + Vector3(0.06 * s, -0.5, 0.06 - sin(_gait * TAU) * s * (0.13 + run * 0.1) * clampf(_speed, 0.0, 1.0))
		if run > 0.3:
			want = shoulder + Vector3(-0.02 * s, -0.24, 0.2 - sin(_gait * TAU) * s * 0.2)
		if bound.has(&"torso"):
			want = shoulder + lean * Vector3(0.02 * s, -0.5, 0.0)
		elif bound.has(&"wrists"):
			want = hips + lean * Vector3(0.037 * s, 0.30, 0.36)
			if _aimed > 0.0:
				want = hips + lean * Vector3(0.037 * s, 0.62, 0.34)
		elif _bar_near() and mood == Mood.YIELD:
			# They see the bar coming and hold their wrists out.
			want = hips + lean * Vector3(0.037 * s, 0.30, 0.40)
		elif mood == Mood.YIELD or (_aimed > 0.0 and mood in [Mood.CAPTIVE, Mood.PARTNER]):
			want = shoulder + Vector3(0.17 * s, 0.33, 0.10)
			pole = Vector3(s, -0.4, 0.0)
		elif _stoop > 0.3 and s < 0.0:
			want = global_transform.affine_inverse() * _stoop_at
		elif carried:
			want = hips + lean * Vector3(0.10 * s, 0.24, 0.36)
		elif _swing > 0.0 and s < 0.0:
			var wind := smoothstep(0.0, 0.4, _swing)
			var hit := smoothstep(0.42, 0.55, _swing)
			want = shoulder + Vector3(0.02, 0.18 * wind - 0.28 * hit, 0.12 - 0.08 * wind + 0.48 * hit)
		elif mood == Mood.CHARGE:
			want = shoulder + Vector3(0.0, -0.12, 0.28)
		elif gun and _gun_up > 0.0:
			var aim := Vector3(-0.03 * s + 0.0, shoulder.y + 0.02, 0.50)
			want = want.lerp(aim, _gun_up)
		elif _eating > 0.0 and s < 0.0:
			want = hips + lean * Vector3(-0.05, 0.60, 0.17)
		_hands[side] = (_hands.get(side, want) as Vector3).lerp(want, 1.0 - exp(-_step() * (10.0 + _speed * 6.0)))
		_arm_targets(side, shoulder, _hands[side], pole)
		if gun and _gun_up > 0.5 and mood != Mood.YIELD:
			# Straight wrists behind the barrel.
			_aim(StringName(side + "HandEnd"), _hands[side] + Vector3(0, -0.01, 0.09))
		elif mood == Mood.YIELD and bound.is_empty() and not _bar_near() and sim.has(StringName(side + "HandEnd")):
			# Open palms, fingers up.
			_aim(StringName(side + "HandEnd"), _hands[side] + Vector3(0.01 * s, 0.09, 0.0))


# --- Talking ------------------------------------------------------------------

## Says a line, unless it was said in the last `wait` seconds.
func say(line: StringName, wait := 4.0) -> void:
	if mode == Mode.DEAD or is_out() or _clock - _said.get(line, -999.0) < wait:
		return
	_said[line] = _clock
	saying = line
	_caption.text = SurvivorLines.TEXT[line]
	_caption_left = 1.6 + _caption.text.length() * 0.055
	# One take for each voice, or a shared one, or just the words.
	for end: String in ["_f" if body_glb.contains("woman") else "_m", ""]:
		var path := "res://audio/voice/%s%s.wav" % [line, end]
		if ResourceLoader.exists(path):
			_voice.stream = load(path)
			_voice.play()
			return
	Sfx.play(&"survivor_scared", sim.pos[&"Head"], -8.0)


func _show_caption(dt: float) -> void:
	_caption_left -= dt / Engine.time_scale
	_caption.visible = _caption_left > 0.0 and mode != Mode.DEAD
	if sim.has(&"HeadTop"):
		_caption.global_position = sim.pos[&"HeadTop"] + Vector3(0, 0.16, 0)
		_voice.global_position = sim.pos[&"Head"]


# --- From level to level ------------------------------------------------------

## What became of someone: free, captive, partner, dead, left, or nothing yet.
static func state_of(who: StringName) -> StringName:
	return (Game.flags.get(&"survivors", {}) as Dictionary).get(who, &"")


static func count(what: StringName) -> int:
	return (Game.flags.get(&"survivors", {}) as Dictionary).values().count(what)


## How many already arrived with the player.
func _arrived_before() -> int:
	return Game.level.get_children().filter(func(n: Node) -> bool: return n is Survivor and n.mood in [Mood.CAPTIVE, Mood.PARTNER]).size()


func _note(what: StringName) -> void:
	(Game.flags.get_or_add(&"survivors", {}) as Dictionary)[id] = what


## Whoever was following close when you left comes along: same wounds, same
## bars, same sack. Anyone told to stay, or tied at the ankles, is left behind.
func _on_level(place: StringName) -> void:
	if is_inside_tree() or mode == Mode.DEAD:
		return
	if not mood in [Mood.CAPTIVE, Mood.PARTNER]:
		return
	if not _close_by or order == &"stay" or bound.has(&"ankles"):
		_note(&"left")
		return
	get_parent().remove_child(self)
	# Several can come along, so they spread out around you.
	var turn := 1.6 + 0.7 * _arrived_before()
	var beside := Game.player.global_position + Game.player._ahead().rotated(Vector3.UP, turn) * 1.1
	var was := global_transform if is_inside_tree() else transform
	grips.clear()
	_picks.clear()
	order = &"follow"
	_task_item = null
	_offer = null
	Game.level.add_child(self)
	global_transform = Transform3D(Basis(Vector3.UP, _heading), beside)
	var shift := global_transform * was.affine_inverse()
	for j in sim.pos:
		sim.pos[j] = shift * sim.pos[j]
		sim.prev[j] = sim.pos[j]
	target = Game.player
	if place == &"radio_room":
		get_tree().create_timer(6.0).timeout.connect(func() -> void: say(&"S15" if trust >= 0.5 else &"S16"))
