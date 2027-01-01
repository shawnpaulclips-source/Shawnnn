class_name Biscuit
extends Beast
## The shepherd chained up in the garden. Kneel and hold out a closed hand, feed
## it twice, reach behind its head and undo the chain. After that it is yours.
## It cannot die. It can be hurt, go hungry, and remember what you did.

signal befriended
signal left_you

enum Mode { CHAINED, FOLLOW, STAY, EAT, FETCH, BRING, FIGHT, GIFT, DOWN, LEAVING }

const CHAIN := 1.7
const LOW := 35.0
const HIGH := 70.0
## Used until a level keeps Game.flags[&"day"] up to date.
const DAY_SECONDS := 1200.0
const WEAPONS := ["weapon", "gun", "melee"]

var mode := Mode.CHAINED
## 0 hates you, 100 would do anything.
var trust := 0.0
var sniffed := false
var meals := 0
var times_hit := 0
var free := false
var gear: Dictionary[StringName, Node3D] = {}
## What it has in its mouth.
var carrying: Item
var ear_off := false
var prey: Enemy

var _stake := Vector3.ZERO
var _jaws := Node3D.new()
var _collar := Node3D.new()
var _links: MultiMeshInstance3D
var _clock := 0.0
var _meal: Node3D
var _chew := 0.0
var _calm_hand := 0.0
var _snap := 0.0
var _pet := 0.0
var _pet_bone := &""
var _pet_note := 0.0
var _voice := 0.0
var _quiet := 0.0
var _player_still := 0.0
var _hunger := 0.0
var _last_day := -1
var _gift_in := 260.0
var _warned := 0.0
var _toy: Item
var _seen_held: Dictionary[int, bool] = {}
var _dropped: Dictionary[int, float] = {}
var _ear_item: Item
var _ear_held := false
var _gear_near: Dictionary[int, bool] = {}
var _slap_ready := true
var _lost_for := 0.0


func _init() -> void:
	shape = &"biscuit"
	health = 100.0
	corrosion = 0.15


func _ready() -> void:
	super._ready()
	add_to_group("companion")
	_stake = global_position
	add_child(_jaws)
	_jaws.top_level = true
	_build_collar()
	_build_chain()
	if Game.player:
		Game.player.clapped.connect(func(_at: Vector3, _s: float) -> void: call_over())
	Game.level_changed.connect(_new_place)


func is_calm() -> bool:
	return true


func is_dead() -> bool:
	return false


func tier() -> int:
	return 0 if trust < LOW else 1 if trust < HIGH else 2


func add_trust(amount: float) -> void:
	trust = clampf(trust + amount, 0.0, 100.0)
	Game.flags[&"biscuit_trust"] = trust


func _set_mode(m: Mode) -> void:
	mode = m
	_clock = 0.0
	for w: StringName in [&"sit", &"lie", &"crouch", &"eat", &"beg", &"stretch", &"paw", &"growl"]:
		want[w] = 0.0


func _exit_tree() -> void:
	# Changing levels takes it out of the tree and back. Nothing may stay in its teeth.
	if prey and is_instance_valid(prey):
		prey.release(_jaws)
	prey = null


# --- Each step ----------------------------------------------------------------

func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	var mouth := mouth_position()
	_jaws.global_transform = Transform3D(global_basis.orthonormalized(), mouth - _place[&"Head"].basis.y * 0.035)
	if carrying:
		carrying.follow()
	_place_collar()
	if not free:
		_hang_chain()
	_watch_ear()


func _think(dt: float) -> void:
	_clock += dt
	_snap -= dt
	_warned -= dt
	if target == null:
		target = Game.player
	want[&"growl"] = 0.0
	want[&"jaw"] = 0.0
	want[&"tilt"] = 0.0
	_settle(dt)
	if target is not Player:
		halt(dt)
		return
	var p := target as Player
	var eye := p.camera.global_position
	look_at_point = eye
	_player_still = _player_still + dt if Vector2(p.velocity.x, p.velocity.z).length() < 0.25 else 0.0
	_listen(dt, p)
	_dress_up(p)
	if free:
		_get_hungry(dt)
		_hear_slap(p)
	match mode:
		Mode.CHAINED:
			_chained(p, dt)
		Mode.FOLLOW:
			_follow(p, dt)
		Mode.STAY:
			halt(dt)
			want[&"sit"] = 1.0
			if p.global_position.distance_to(global_position) > 14.0:
				_set_mode(Mode.FOLLOW)
			_look_for_food(p)
		Mode.EAT:
			_eat(dt)
		Mode.FETCH:
			_fetch(dt)
		Mode.BRING:
			_bring(p, dt)
		Mode.FIGHT:
			_fight(p, dt)
		Mode.GIFT:
			_find_gift(p, dt)
		Mode.DOWN:
			halt(dt)
			want[&"lie"] = 1.0
			want[&"ears_back"] = 1.0
			if _clock > 12.0:
				limp_time = 90.0
				health = 45.0
				_set_mode(Mode.FOLLOW if free else Mode.CHAINED)
		Mode.LEAVING:
			var away := (global_position - p.global_position).normalized()
			travel(global_position + away * 4.0, 1.4, 0.1, dt)
			want[&"ears_back"] = 1.0
			look_at_point = Vector3.INF if _clock > 2.0 else eye
			if _clock > 14.0:
				left_you.emit()
				queue_free()
	_be_petted(p, dt)


## Ears, tail and wounds drift back to how it feels about you.
func _settle(dt: float) -> void:
	var mood := trust / 100.0
	want[&"wag"] = mood * 0.35 if mode != Mode.CHAINED else 0.0
	want[&"tail_up"] = lerpf(-0.35, 0.5, mood)
	want[&"ears_back"] = move_toward(want[&"ears_back"], 0.0 if times_hit < 3 else 0.35, dt * 0.25)
	if mode != Mode.DOWN:
		health = minf(100.0, health + dt * 1.5)


# --- Chained up ---------------------------------------------------------------

func _chained(p: Player, dt: float) -> void:
	var far := p.global_position.distance_to(global_position)
	var kneeling := is_kneeling(p)
	if _look_for_food(p):
		return
	if not sniffed:
		var hand := _offered_fist(p, 1.5)
		if kneeling and hand:
			# It leans in to smell you, a little closer the longer you hold still.
			_calm_hand = _calm_hand + dt if hand.velocity.length() < 0.5 else 0.0
			look_at_point = hand.global_position
			travel(hand.global_position, 0.5, 0.75 * size, dt)
			_keep_on_chain()
			want[&"growl"] = clampf(1.0 - _calm_hand * 0.6, 0.0, 1.0)
			want[&"ears_back"] = 0.5
			if _calm_hand > 2.6:
				sniffed = true
				add_trust(10.0)
				Sfx.play(&"zombie_dog_happy", head_position(), -8.0)
				hand.buzz(0.3, 0.2)
			return
		_calm_hand = 0.0
		if far < 5.0:
			face(p.global_position, dt)
			want[&"growl"] = 1.0 if far < 4.0 or not kneeling else 0.5
			want[&"ears_back"] = 1.0
			if _warned <= 0.0:
				_warned = randf_range(3.0, 5.0)
				Sfx.play(&"zombie_dog_growl", head_position())
			if far < 1.35 and not kneeling and _snap <= 0.0:
				_snap = 1.8
				want[&"jaw"] = 1.0
				Sfx.play(&"zombie_dog_bark", head_position(), 2.0)
				p.hurt(6.0, mouth_position())
		halt(dt)
		return
	# It has smelled you. Now it waits to see what you do next.
	halt(dt)
	if far < 5.0:
		face(p.global_position, dt)
	want[&"sit"] = 1.0
	want[&"wag"] = 0.25 * meals


func _keep_on_chain() -> void:
	var off := global_position - _stake
	off.y = 0.0
	if off.length() > CHAIN:
		global_position -= off.normalized() * (off.length() - CHAIN)


static func is_kneeling(p: Player) -> bool:
	return p.camera.global_position.y - p.global_position.y < 1.22


func _offered_fist(p: Player, reach: float) -> Hand:
	for h in p.hands:
		if h.item == null and h.gripping == null and h.is_fist() and h.global_position.distance_to(head_position()) < reach:
			return h
	return null


func unchain() -> void:
	if free:
		return
	free = true
	Sfx.play(&"item_grab", _collar.global_position, 2.0)
	Sfx.play(&"zombie_dog_happy", head_position())
	add_trust(12.0)
	_drop_chain()
	Game.flags[&"biscuit"] = &"free"
	_last_day = Game.flags.get(&"day", -1)
	_hunger = 0.0
	# It goes wherever you go, so it cannot belong to one place.
	if Game.main:
		reparent(Game.main)
	_set_mode(Mode.FOLLOW)
	befriended.emit()


## Puts a dog you already own into a level, chain gone.
func start_free(with_trust := 50.0) -> void:
	sniffed = true
	meals = 2
	trust = with_trust
	unchain()


# --- Eating -------------------------------------------------------------------

## Food held to its mouth, then food on the ground. True when it has found some.
func _look_for_food(p: Player) -> bool:
	for h in p.hands:
		if h.item == null or h.item.get_meta("food_kind", "") not in ["meat", "treat", "ration"]:
			continue
		var gap := h.item.global_position.distance_to(mouth_position())
		if gap > 1.6:
			continue
		look_at_point = h.item.global_position
		want[&"wag"] = 0.5
		if gap < 0.24:
			_take_bite(h)
			return true
		travel(h.item.global_position, 0.8, 0.62 * size, dt_step())
		if mode == Mode.CHAINED:
			_keep_on_chain()
		want[&"jaw"] = 0.25 if gap < 0.5 else 0.0
		return true
	var reach := 7.0 if free else CHAIN + 0.6
	var loose := find_food(["meat", "treat", "ration"], reach)
	if loose and loose != _ear_item and loose != _toy and (free or loose.global_position.distance_to(_stake) < CHAIN + 0.5):
		_meal = loose
		_set_mode(Mode.EAT)
		return true
	return false


func dt_step() -> float:
	return 1.0 / Engine.physics_ticks_per_second * _rate()


func _take_bite(h: Hand) -> void:
	var food := h.item
	h.item = null
	food.held_by = null
	h.buzz(0.5, 0.15)
	_swallow(food)


func _swallow(food: Node3D) -> void:
	var kind: String = food.get_meta("food_kind", "meat")
	Sfx.play(&"zombie_dog_eat", mouth_position())
	if kind == "meat":
		Gore.spray(mouth_position(), Vector3.DOWN, 0.2)
	meals += 1
	_hunger = 0.0
	_last_day = Game.flags.get(&"day", -1)
	sniffed = true
	add_trust(14.0 if kind == "treat" else 10.0)
	health = minf(100.0, health + 25.0)
	food.queue_free()
	_meal = null
	_chew = 1.6
	_set_mode(Mode.EAT)


func _eat(dt: float) -> void:
	if _chew > 0.0:
		# Chewing with its head up, pleased with itself.
		_chew -= dt
		halt(dt)
		want[&"jaw"] = 0.25 + 0.25 * sin(_time * 14.0)
		want[&"wag"] = 0.7
		if _chew <= 0.0:
			_set_mode(Mode.FOLLOW if free else Mode.CHAINED)
		return
	if not is_instance_valid(_meal) or (_meal is Item and _meal.held_by) or _clock > 12.0:
		_meal = null
		_set_mode(Mode.FOLLOW if free else Mode.CHAINED)
		return
	var at: Vector3 = _meal.sim.pos[&"Chest"] if _meal is Zombie else _meal.global_position
	look_at_point = at
	var near := travel(at, 2.0, 0.60 * size, dt) < 0.72 * size
	if not free:
		_keep_on_chain()
		near = near or global_position.distance_to(_stake) > CHAIN - 0.05
	want[&"eat"] = 1.0 if near else 0.0
	if not near:
		return
	_nip_at(dt, at)


var _bites := 0.0

func _nip_at(dt: float, at: Vector3) -> void:
	_bites += dt
	if _meal is Item:
		if _bites > 0.9:
			_bites = 0.0
			_swallow(_meal)
	elif _bites > 1.0:
		_bites = 0.0
		Sfx.play(&"zombie_dog_eat", at, -4.0)
		Gore.spray(at, Vector3.UP, 0.2)
		_hunger = 0.0
		if _clock > 9.0:
			meals += 1
			add_trust(2.0)
			_meal.set_meta("dog_ate", true)
			_meal = null
			_set_mode(Mode.FOLLOW)


func _get_hungry(dt: float) -> void:
	var day: int = Game.flags.get(&"day", -1)
	_hunger += dt
	var starving := _hunger > DAY_SECONDS * 2.0
	if day >= 0:
		if _last_day < 0:
			_last_day = day
		starving = day - _last_day >= 2
	if starving and mode in [Mode.FOLLOW, Mode.STAY]:
		leave()


func leave() -> void:
	_let_go_of_item()
	Game.flags[&"biscuit"] = &"left"
	Sfx.play(&"zombie_dog_hurt", head_position(), -6.0)
	_set_mode(Mode.LEAVING)


# --- Following ----------------------------------------------------------------

func _follow(p: Player, dt: float) -> void:
	if _look_for_food(p):
		return
	if _find_trouble(p) or _find_job(p, dt):
		return
	var level_of := tier()
	var gap: float = [3.6, 2.0, 1.25][level_of]
	var far := p.global_position.distance_to(global_position)
	var behind := p.global_position - p._ahead() * gap * 0.5 + p._ahead().cross(Vector3.UP) * gap * 0.6
	if is_kneeling(p) and level_of > 0 and far < 4.0:
		# Down at its height: it comes right up to you.
		behind = p.global_position
		gap = 0.62
	if far > gap + 0.5 or (speed > 0.1 and far > gap):
		var pace := 1.1 if far < gap + 1.2 else 2.4 if far < 6.0 else 5.2
		travel(behind, pace, 0.25, dt)
		want[&"sit"] = 0.0
		want[&"lie"] = 0.0
		_lost_for = _lost_for + dt if far > 9.0 else 0.0
		if _lost_for > 5.0:
			_catch_up(p)
	else:
		halt(dt)
		face(p.global_position, dt * 0.5)
		want[&"sit"] = 1.0 if _player_still > 2.5 and _player_still < 45.0 else 0.0
		# Trusts you enough to sleep while you work.
		want[&"lie"] = 1.0 if _player_still >= 45.0 and level_of == 2 else 0.0
		if level_of == 0 and _player_still > 3.0:
			_eat_what_you_killed(p)
	if level_of > 0:
		_gift_in -= dt
		if _gift_in <= 0.0 and not _danger(12.0):
			_gift_in = randf_range(300.0, 500.0)
			_set_mode(Mode.GIFT)


## Out of sight, out of reach: it turns up behind you.
func _catch_up(p: Player) -> void:
	_lost_for = 0.0
	if (-p.camera.global_basis.z).dot((global_position - p.camera.global_position).normalized()) > 0.5:
		return
	global_position = p.global_position - p._ahead() * 1.8
	_floor = p.global_position.y


func _new_place(_id: StringName) -> void:
	if free and Game.player:
		prey = null
		_let_go_of_item()
		global_position = Game.player.global_position - Game.player._ahead() * 1.2
		_floor = global_position.y
		_set_mode(Mode.FOLLOW)


func _eat_what_you_killed(p: Player) -> void:
	for z: Enemy in get_tree().get_nodes_in_group("enemies"):
		if z is Zombie and z.is_dead() and not z.has_meta("dog_ate") and z.sim.pos[&"Chest"].distance_to(p.global_position) < 2.5:
			_meal = z
			_set_mode(Mode.EAT)
			return


## A slap on your own leg, or a clap, and it comes running.
func _hear_slap(p: Player) -> void:
	for h in p.hands:
		var thigh := p.hip_position() + Vector3(0, -0.15, 0)
		var off := h.global_position - p.camera.global_position
		var near := absf(h.global_position.y - thigh.y) < 0.18 and Vector2(off.x, off.z).length() < 0.34
		if near and _slap_ready and not h.is_fist() and h.item == null and h.velocity.length() > 1.3:
			_slap_ready = false
			Sfx.play(&"slap", h.global_position, -4.0)
			h.buzz(0.6, 0.06)
			call_over()
		elif not near and h == p.hands[1]:
			_slap_ready = true


func call_over() -> void:
	if free and trust >= LOW and mode in [Mode.STAY, Mode.EAT, Mode.GIFT, Mode.FETCH, Mode.FOLLOW]:
		_meal = null
		_set_mode(Mode.FOLLOW)
		want[&"ears_back"] = 0.0
		Sfx.play(&"zombie_dog_happy", head_position(), -6.0)


## An open palm held up at it means stay.
func _sees_palm(p: Player) -> bool:
	for h in p.hands:
		if h.item == null and not h.is_fist() and h.velocity.length() < 0.25:
			var to := (head_position() - p.camera.global_position)
			var out := h.global_position - p.camera.global_position
			if out.length() > 0.42 and out.normalized().dot(to.normalized()) > 0.85 and (-h.global_basis.y).dot(Vector3.UP) > 0.6:
				return true
	return false


# --- Jobs ---------------------------------------------------------------------

func _danger(reach: float) -> Enemy:
	var best: Enemy = null
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if e == self or e.is_dead() or e.is_calm() or e.is_in_group("rats"):
			continue
		var d := e.global_position.distance_to(global_position)
		if d < reach:
			reach = d
			best = e
	return best


func _find_trouble(p: Player) -> bool:
	if tier() == 0:
		return false
	var e := _danger(14.0)
	if e == null:
		return false
	var to := (e.head_position() - p.camera.global_position)
	if tier() == 2 and e.global_position.distance_to(p.global_position) < 2.6:
		prey = e
		_set_mode(Mode.FIGHT)
		return true
	if (-p.camera.global_basis.z).dot(to.normalized()) < 0.6 or to.length() > 8.0:
		# Something you have not noticed: it stops, points itself at it and growls.
		halt(dt_step())
		face(e.global_position, dt_step())
		look_at_point = e.head_position()
		want[&"growl"] = 1.0
		want[&"ears_back"] = 0.5
		want[&"sit"] = 0.0
		if _warned <= 0.0:
			_warned = randf_range(3.5, 6.0)
			Sfx.play(&"zombie_dog_growl", head_position(), 1.0)
		return p.global_position.distance_to(global_position) < 5.0
	return false


func _find_job(p: Player, dt: float) -> bool:
	if _sees_palm(p):
		_quiet += dt
		if _quiet > 0.8 and p.global_position.distance_to(global_position) < 4.0:
			_quiet = 0.0
			_set_mode(Mode.STAY)
			return true
	else:
		_quiet = 0.0
	for i: Node in get_tree().get_nodes_in_group("items"):
		if i is not Item or i is Backpack or not i.is_inside_tree():
			continue
		var it := i as Item
		var key := it.get_instance_id()
		if it.held_by is Hand:
			_seen_held[key] = true
			_dropped.erase(key)
			continue
		if it.pack or it.held_by or it.has_meta("sheathed") or not _seen_held.has(key):
			continue
		var far := it.global_position.distance_to(p.global_position)
		_dropped[key] = _dropped.get(key, 0.0) + dt
		if it.is_in_group("fetch") and far > 1.8 and _dropped[key] > 0.3:
			_toy = it
		elif tier() == 2 and _is_weapon(it) and far > 2.0 and _dropped[key] > 4.0 and not _danger(4.0):
			_toy = it
		else:
			continue
		_seen_held.erase(key)
		_set_mode(Mode.FETCH)
		return true
	return false


static func _is_weapon(i: Item) -> bool:
	return i.has_blade() or i.has_method("fire") or WEAPONS.any(func(g: String) -> bool: return i.is_in_group(g))


func _fetch(dt: float) -> void:
	if not is_instance_valid(_toy) or _toy.held_by or _toy.pack or _clock > 15.0:
		_toy = null
		_set_mode(Mode.FOLLOW)
		return
	look_at_point = _toy.global_position
	want[&"wag"] = 0.6
	var far := travel(_toy.global_position, 5.0, 0.55 * size, dt)
	want[&"eat"] = 1.0 if far < 0.9 else 0.0
	if far < 0.72 * size and now[&"eat"] > 0.7:
		_pick_up(_toy)
		_toy = null
		_set_mode(Mode.BRING)


func _pick_up(i: Item) -> void:
	carrying = i
	i.grabbed(_jaws)
	# Held crossways, by the middle.
	var long := i.size.max_axis_index()
	i._grip = Transform3D(Basis(Vector3.UP, PI / 2 if long == Vector3.AXIS_Z else 0.0), Vector3.ZERO)
	i.follow()
	Sfx.play(&"item_grab", i.global_position, -6.0)


func _let_go_of_item() -> void:
	if carrying and is_instance_valid(carrying):
		carrying.released(Vector3(0, 0.3, 0), Vector3.ZERO)
	carrying = null


func _bring(p: Player, dt: float) -> void:
	if carrying == null or not is_instance_valid(carrying):
		carrying = null
		_set_mode(Mode.FOLLOW)
		return
	want[&"wag"] = 0.9
	want[&"jaw"] = 0.25
	var far := travel(p.global_position, 3.2, 0.85, dt)
	if far < 1.05:
		want[&"sit"] = 1.0
		if _clock > 0.2 and now[&"sit"] > 0.9:
			_quiet += dt
			if _quiet > 6.0:
				_quiet = 0.0
				_handed_over()
				_let_go_of_item()
	elif _clock > 25.0:
		_let_go_of_item()


func _handed_over() -> void:
	add_trust(3.0 if carrying and carrying.is_in_group("fetch") else 1.0)
	if carrying:
		_seen_held.erase(carrying.get_instance_id())
	Sfx.play(&"zombie_dog_happy", head_position(), -4.0)


## Wanders off and comes back with something it thinks you want.
func _find_gift(p: Player, dt: float) -> void:
	look_at_point = Vector3.INF
	var side := p._ahead().rotated(Vector3.UP, 2.4)
	travel(p.global_position + side * 7.0, 2.4, 0.5, dt)
	if _clock > 4.0:
		want[&"eat"] = 1.0
		halt(dt)
	if _clock > 6.0:
		var gift: Item = GiftHand.new() if randf() < 0.6 or not Game.flags.has(&"biscuit_gift") else ChewBone.new()
		Game.flags[&"biscuit_gift"] = true
		(Game.level if Game.level else get_parent()).add_child(gift)
		gift.global_position = mouth_position()
		_pick_up(gift)
		_set_mode(Mode.BRING)


# --- Fighting for you ---------------------------------------------------------

## Jaws close on an arm or leg and it backs away, dragging the thing off you.
func _fight(p: Player, dt: float) -> void:
	if prey == null or not is_instance_valid(prey) or prey.is_dead() or _clock > 9.0 or limp_time > 60.0:
		_release_prey()
		_set_mode(Mode.FOLLOW)
		return
	look_at_point = prey.head_position()
	want[&"growl"] = 1.0
	want[&"ears_back"] = 1.0
	var gripped := prey is Zombie and (prey as Zombie).grips.has(_jaws)
	if gripped:
		want[&"shake"] = 0.5
		want[&"crouch"] = 0.6
		var away := (global_position - p.global_position) * Vector3(1, 0, 1)
		global_position += away.normalized() * dt * 0.9
		_stand(dt)
		face(prey.global_position, dt)
		var z := prey as Zombie
		z.sim.muscle = minf(z.sim.muscle, 0.35)
		if _clock > 4.0:
			_release_prey()
			_clock = 0.0
		return
	want[&"shake"] = 0.0
	if travel(prey.global_position, 5.0, 0.7, dt) > 1.0:
		return
	want[&"jaw"] = 1.0
	if _snap > 0.0:
		return
	_snap = 1.0
	Sfx.play(&"zombie_dog_bark", head_position())
	if prey is Zombie:
		var z := prey as Zombie
		var best := &"LeftLowerLeg"
		var gap := 9.0
		for j: StringName in [&"LeftLowerArm", &"RightLowerArm", &"LeftLowerLeg", &"RightLowerLeg"]:
			if z.sim.has(j) and z.sim.pos[j].distance_to(mouth_position()) < gap:
				gap = z.sim.pos[j].distance_to(mouth_position())
				best = j
		if z.sim.has(best) and gap < 1.0:
			_jaws.global_position = z.sim.pos[best]
			z.grab(_jaws, _jaws.global_position)
			Sfx.play(&"flesh_tear", _jaws.global_position)
			Gore.spray(_jaws.global_position, Vector3.UP, 0.3)
			_clock = 0.0
	elif prey is Beast:
		(prey as Beast)._damage(22.0, false)
		Gore.spray(prey.head_position(), Vector3.UP, 0.4)
	else:
		prey.blunt(get_instance_id(), mouth_position(), prey.head_position(), 0.2, 1.5, false, 0.05)


func _release_prey() -> void:
	want[&"shake"] = 0.0
	if prey and is_instance_valid(prey):
		prey.release(_jaws)
	prey = null


# --- Your hands on it ---------------------------------------------------------

## Nudging it with a treat or a closed hand is not a punch.
func blunt(source: int, was: Vector3, at: Vector3, radius: float, heaviness: float, open_hand: bool, dt: float) -> float:
	if not open_hand and (at - was).length() / dt < 2.6:
		return 0.0
	return super.blunt(source, was, at, radius, heaviness, open_hand, dt)


## Called every step an open hand rests on it.
func touched(bone: StringName, _source: int, at: Vector3, swing: Vector3, dt: float) -> bool:
	if swing.length() > 2.2:
		return false
	if not sniffed and trust < 8.0:
		return true
	_pet = minf(1.0, _pet + dt * (1.5 + minf(swing.length(), 1.0) * 3.0))
	_pet_bone = bone
	_pet_side = signf((global_transform.affine_inverse() * at).x)
	if swing.length() > 0.08:
		add_trust(dt * 1.1)
	return true


var _pet_side := 1.0

func _be_petted(p: Player, dt: float) -> void:
	_pet = maxf(0.0, _pet - dt * 1.2)
	want[&"lean"] = _pet * _pet_side if _pet > 0.1 else 0.0
	want[&"scratch"] = 0.0
	if _pet <= 0.1:
		return
	halt(dt)
	want[&"wag"] = maxf(want[&"wag"], _pet)
	want[&"ears_back"] = 0.3
	want[&"growl"] = 0.0
	_pet_note -= dt
	if _pet_note <= 0.0:
		_pet_note = randf_range(2.5, 4.0)
		Sfx.play(&"zombie_dog_happy", head_position(), -6.0)
		for h in p.hands:
			if h.global_position.distance_to(head_position()) < 0.5:
				h.buzz(0.15, 0.3)
	if _pet_bone in [&"LeftEar", &"Head", &"Neck"] and _pet_side > 0.0:
		# The good ear. Its back leg goes without asking.
		want[&"scratch"] = _pet
		want[&"sit"] = 1.0
		want[&"tilt"] = _pet
	elif _pet_bone in [&"Chest", &"Spine", &"Hips"]:
		want[&"stretch"] = _pet * 0.25


func grab(hand: Object, at: Vector3) -> bool:
	if carrying and at.distance_to(_jaws.global_position) < 0.2 and hand is Hand:
		var it := carrying
		_handed_over()
		carrying = null
		it.held_by = null
		hand.take(it)
		_set_mode(Mode.FOLLOW)
		return true
	for kind in gear:
		if kind != &"bandana" and hand is Hand and gear[kind].global_position.distance_to(at) < (0.13 if kind == &"helmet" else 0.17) and hand.trigger > 0.5:
			take_gear_off(kind, hand)
			return true
	if not ear_off and sniffed and at.distance_to(_place[&"RightEar"] * rest[&"RightEar"].lerp(_caps[&"RightEar"][1], 0.6)) < 0.07:
		_pull_ear(hand)
		return true
	if not free and meals >= 2 and at.distance_to(_collar.global_position) < 0.17:
		unchain()
		return true
	return false


func _dress_up(p: Player) -> void:
	for g: Node in get_tree().get_nodes_in_group("dog_gear"):
		var item := g as DogGear
		if item == null or gear.has(item.kind) or not item.is_inside_tree():
			continue
		var key := item.get_instance_id()
		var on: bool = item.held_by in p.hands and item.global_position.distance_to(_gear_spot(item.kind).origin) < 0.24
		if on:
			_gear_near[key] = true
		elif _gear_near.has(key):
			_gear_near.erase(key)
			if item.held_by == null and trust >= 15.0:
				put_on(item)


func put_on(item: DogGear) -> void:
	var n := DogGear.look(item.kind)
	add_child(n)
	n.top_level = true
	gear[item.kind] = n
	item.queue_free()
	armour = 0.45 if gear.has(&"vest") or gear.has(&"helmet") else 1.0
	add_trust(3.0)
	want[&"shake"] = 0.5
	get_tree().create_timer(0.7).timeout.connect(func() -> void: want[&"shake"] = 0.0)
	Sfx.play(&"item_stow", head_position())


func take_gear_off(kind: StringName, hand: Hand) -> void:
	gear[kind].queue_free()
	gear.erase(kind)
	var item := DogGear.make(kind)
	(Game.level if Game.level else get_parent()).add_child(item)
	item.global_position = hand.global_position
	hand.take(item)


func _gear_spot(kind: StringName) -> Transform3D:
	match kind:
		&"helmet":
			return _place[&"Head"] * Transform3D(Basis(Vector3.RIGHT, 0.1), Vector3(0, 0.824, 0.425))
		&"vest":
			return _place[&"Chest"] * Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3(0, 0.575, 0.11))
	return _place[&"Neck"] * Transform3D(Basis(Vector3.RIGHT, 0.9), rest[&"Neck"].lerp(rest[&"Head"], 0.28))


# --- The loose ear ------------------------------------------------------------

func _pull_ear(hand: Object) -> void:
	ear_off = true
	Sfx.play(&"flesh_tear", head_position(), -6.0)
	Sfx.play(&"zombie_dog_hurt", head_position(), -10.0)
	var at: Vector3 = _place[&"RightEar"] * rest[&"RightEar"]
	Gore.spray(at, Vector3.UP, 0.25)
	_ear_item = Scrap.from_part(self, &"RightEar")
	_ear_item.remove_from_group("food")
	_ear_item.title = "Biscuit's ear"
	gone[&"RightEar"] = true
	skins[&"RightEar"].visible = false
	_cap(&"RightEar", true)
	want[&"tilt"] = 1.0
	if hand.has_method("take"):
		hand.take(_ear_item)


func _cap(part: StringName, on: bool) -> void:
	var cap: MeshInstance3D = skeleton.find_child("Cap_" + part, true, false)
	if cap:
		cap.visible = on


## Press the ear back where it goes and let go: it is sewn on for good.
func _watch_ear() -> void:
	if not ear_off or _ear_item == null or not is_instance_valid(_ear_item):
		return
	var near := _ear_item.global_position.distance_to(_place[&"Head"] * rest[&"RightEar"]) < 0.14
	if _ear_item.held_by:
		_ear_held = near
	elif _ear_held:
		_ear_held = false
		_ear_item.queue_free()
		_ear_item = null
		gone.erase(&"RightEar")
		skins[&"RightEar"].visible = true
		_cap(&"RightEar", false)
		_stitches()
		Sfx.play(&"knife_stab", head_position(), -14.0)
		Sfx.play(&"zombie_dog_happy", head_position())
		add_trust(8.0)


func _stitches() -> void:
	var thread := Props._mat(Color(0.04, 0.035, 0.03), 0.8)
	var b := BoneAttachment3D.new()
	b.bone_name = "Head"
	skeleton.add_child(b)
	for i in 6:
		var a := TAU * i / 6.0
		var at := rest[&"RightEar"] - rest[&"Head"] + Vector3(cos(a) * 0.021, 0.008, sin(a) * 0.014)
		Props._add(b, Props._box(0.003, 0.018, 0.003), thread, at, Vector3(0.4 * sin(a), 0, 0.5 * cos(a)))


# --- Being hurt ---------------------------------------------------------------

func _damage(amount: float, by_blade: bool) -> void:
	if amount <= 0.0 or mode == Mode.DOWN:
		return
	health -= amount * armour
	was_hit.emit(by_blade)
	limp_time = maxf(limp_time, minf(40.0, amount * 2.0))
	want[&"ears_back"] = 1.0
	var p := target as Player
	if p and _warned <= 2.0 and p.hands.any(func(h: Hand) -> bool: return h.global_position.distance_to(global_position + Vector3(0, 0.5, 0)) < 1.0):
		# That was you.
		_warned = 4.0
		times_hit += 1
		add_trust(-22.0)
		Sfx.play(&"zombie_dog_hurt", head_position())
		if free and trust <= 0.0 and times_hit >= 4:
			leave()
			return
	if health <= 0.0:
		die()


## It goes down. It gets back up.
func die() -> void:
	health = 5.0
	_brain = 0.0
	if mode == Mode.DOWN or mode == Mode.LEAVING:
		return
	_release_prey()
	_let_go_of_item()
	Sfx.play(&"zombie_dog_hurt", head_position(), 2.0)
	_set_mode(Mode.DOWN)


func sever(_part: StringName) -> Item:
	return null


# --- Listening ----------------------------------------------------------------

## Tilts its head, one way and then the other, when you really talk to it.
func _listen(dt: float, p: Player) -> void:
	var loud := MicEar.level(get_tree()) if sniffed and p.global_position.distance_to(global_position) < 5.0 else 0.0
	_voice = minf(2.5, _voice + dt * 3.0) if loud > 0.05 else maxf(0.0, _voice - dt)
	if _voice > 0.4:
		want[&"tilt"] = 1.0 if fposmod(_time, 5.0) < 2.5 else -1.0
		want[&"ears_back"] = 0.0
		look_at_point = p.camera.global_position
		add_trust(dt * 0.15)


# --- Collar and chain ---------------------------------------------------------

func _build_collar() -> void:
	add_child(_collar)
	_collar.top_level = true
	var ring := TorusMesh.new()
	ring.inner_radius = 0.066
	ring.outer_radius = 0.080
	ring.rings = 24
	ring.ring_segments = 8
	Props._add(_collar, ring, Props._mat(Color(0.20, 0.09, 0.05), 0.8), Vector3.ZERO)
	var tag := Props._can(0.016, 0.002)
	Props._add(_collar, tag, Props._mat(Color(0.62, 0.48, 0.18), 0.35, 0.8), Vector3(0, -0.016, 0.080), Vector3(PI / 2, 0, 0))
	var l := Label3D.new()
	l.text = "BISCUIT"
	l.font_size = 32
	l.pixel_size = 0.00018
	l.outline_size = 0
	l.modulate = Color(0.08, 0.05, 0.02)
	l.position = Vector3(0, -0.016, 0.0815)
	_collar.add_child(l)


func _place_collar() -> void:
	_collar.global_transform = _place[&"Neck"] * Transform3D(Basis(Vector3.RIGHT, 0.95), rest[&"Neck"].lerp(rest[&"Head"], 0.42))
	for kind in gear:
		gear[kind].global_transform = _gear_spot(kind)


func _build_chain() -> void:
	var link := TorusMesh.new()
	link.inner_radius = 0.007
	link.outer_radius = 0.012
	link.rings = 8
	link.ring_segments = 5
	link.material = Props._mat(Color(0.25, 0.20, 0.16), 0.5, 0.7)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = link
	mm.instance_count = 84
	_links = MultiMeshInstance3D.new()
	_links.multimesh = mm
	_links.top_level = true
	_links.custom_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 3, 6))
	add_child(_links)
	_links.global_transform = Transform3D(Basis.IDENTITY, _stake)
	Props._add(_links, Props._can(0.018, 0.30, 0.022), link.material, Vector3(0, 0.10, 0), Vector3(0.1, 0, 0.06))


## The slack lies on the ground, so a short pull lifts only the near end.
func _hang_chain() -> void:
	_lay_chain(_collar.global_position - _stake)


func _lay_chain(to: Vector3) -> void:
	var n := _links.multimesh.instance_count
	var from := Vector3(0, 0.20, 0)
	var spare := maxf(0.05, CHAIN + 0.35 - from.distance_to(to))
	var side := to.cross(Vector3.UP).normalized() * 0.35 * minf(1.0, spare)
	var was := from
	for i in n:
		var f := float(i) / (n - 1)
		var at := from.lerp(to, f) + side * sin(f * PI * 2.0) * sin(f * PI)
		at.y = maxf(0.012, lerpf(from.y, to.y, f) - spare * 2.4 * f * (1.0 - f))
		var dir := (at - was).normalized() if i > 0 else Vector3.DOWN
		if dir.is_zero_approx():
			dir = Vector3.DOWN
		var b := Basis(Quaternion(Vector3.RIGHT, dir)) * Basis(Vector3.RIGHT, PI / 2 * (i % 2)) * Basis.from_scale(Vector3(1.35, 1, 1))
		_links.multimesh.set_instance_transform(i, Transform3D(b, at))
		was = at


## Left behind in the garden when the dog goes.
func _drop_chain() -> void:
	_lay_chain((_collar.global_position - _stake) * Vector3(1, 0, 1) + Vector3(0, 0.012, 0))
	if get_parent():
		_links.reparent(get_parent())
