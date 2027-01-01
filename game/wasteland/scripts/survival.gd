class_name WLSurvival
extends Node3D
## Hunger, thirst, stamina, blood and radiation. One of these rides with the
## player between levels. Get it with WLSurvival.ensure(player).

signal changed
signal ate(item: Item)

const HUNGER_SECONDS := 40.0 * 60.0
const THIRST_SECONDS := 25.0 * 60.0
const STAMINA_SECONDS := 20.0
const FILTER_SECONDS := 5.0 * 60.0
const HEAVY := 20.0

static var current: WLSurvival

var player: Player
## 100 is full, 0 is empty.
var hunger := 72.0
var thirst := 64.0
var stamina := 100.0
var blood := 100.0
## 0 is clean, 100 kills.
var radiation := 0.0
## Blood lost each second until it is bandaged.
var bleeding := 0.0
## Radiation per second where the player stands. The level sets this.
var hot := 0.0
var masked := false
var filter := 1.0
var mask_item: Item
var outdoors := true
var objective := ""
## Meters stand still while this is true, for cutscenes and endings.
var paused := false

var _haze: ShaderMaterial
var _watch: WLWatch
var _bandaging := 0.0
var _cook: Dictionary[Item, float] = {}
var _cough := 20.0
var _growl := 30.0
var _click := 0.0
var _drip := 0.0
var _meat := 0.0
var _flash := 0.0
var _mouthful := 0.0
var _mask_ready := false


static func ensure(to: Player) -> WLSurvival:
	if is_instance_valid(current) and current.player == to:
		return current
	current = WLSurvival.new()
	current.player = to
	current.name = "Survival"
	to.add_child(current)
	return current


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.5)
	_haze = ShaderMaterial.new()
	_haze.shader = load("res://wasteland/haze.gdshader")
	_haze.render_priority = 99
	quad.material = _haze
	var n := MeshInstance3D.new()
	n.mesh = quad
	n.position.z = -0.1
	n.extra_cull_margin = 100.0
	player.camera.add_child(n)
	_watch = WLWatch.new()
	_watch.survival = self
	player.wrist.add_child(_watch)
	player.was_hurt.connect(_hurt)
	player.fell.connect(_fell)
	_add_photo.call_deferred()


## Your bag always holds the photo of the two of you.
func _add_photo() -> void:
	if player.pack == null or player.pack.contents.any(func(i: Item) -> bool: return i is WLPhoto):
		return
	var p := WLPhoto.new()
	player.get_parent().add_child(p)
	p.global_position = player.pack.to_global(Vector3(0.05, 0.1, 0))
	if not player.pack.stow(p):
		p.queue_free()


func _hurt(amount: float) -> void:
	blood = maxf(0.0, blood - amount * 0.25)
	if amount >= 10.0:
		bleeding = minf(1.2, bleeding + amount * 0.02)


func _fell() -> void:
	Game.flags[&"deaths"] = int(Game.flags.get(&"deaths", 0)) + 1


## After dying you stand up patched, but hungry and thirsty.
func patch_up() -> void:
	blood = 100.0
	bleeding = 0.0
	stamina = 100.0
	radiation = minf(radiation, 40.0)
	hunger = maxf(hunger, 35.0)
	thirst = maxf(thirst, 35.0)
	for i: Item in player.find_children("*", "WLPhoto", true, false):
		(i as WLPhoto).stain()


func flash(strength: float) -> void:
	_flash = maxf(_flash, strength)


func load_kilograms() -> float:
	var kg := 0.0
	if player.pack and (player.pack.worn or player.pack.held_by):
		kg += player.pack.mass
		for i in player.pack.contents:
			kg += i.mass
	for h in player.hands:
		if h.item and not h.item is WLHandle and h.item != player.pack:
			kg += h.item.mass
	return kg


func _physics_process(dt: float) -> void:
	if not paused:
		_burn_down(dt)
		_suffer(dt)
	_mouth(dt)
	_dress_wound(dt)
	_mask(dt)
	_boil(dt)
	_noises(dt)
	_flash = move_toward(_flash, 0.0, dt * 3.0)
	_haze.set_shader_parameter("dry", clampf((30.0 - thirst) / 30.0, 0.0, 1.0))
	_haze.set_shader_parameter("pale", clampf((55.0 - blood) / 55.0, 0.0, 1.0))
	_haze.set_shader_parameter("sick", clampf((radiation - 30.0) / 70.0, 0.0, 1.0))
	_haze.set_shader_parameter("flash", _flash)


func _burn_down(dt: float) -> void:
	hunger = maxf(0.0, hunger - dt * 100.0 / HUNGER_SECONDS)
	thirst = maxf(0.0, thirst - dt * 100.0 / THIRST_SECONDS)
	var effort := 0.0
	for h in player.hands:
		effort = maxf(effort, h.velocity.length() - player.velocity.length())
		if h.gripping:
			effort = maxf(effort, 2.4)
	if effort > 2.0:
		stamina = maxf(0.0, stamina - dt * 100.0 / STAMINA_SECONDS)
	else:
		stamina = minf(100.0, stamina + dt * (14.0 if player.velocity.length() < 0.2 else 7.0))
	bleeding = maxf(0.0, bleeding - dt * 0.004)
	blood = clampf(blood - bleeding * dt + (0.25 * dt if bleeding <= 0.0 and hunger > 20.0 else 0.0), 0.0, 100.0)
	var gain := hot
	if masked and filter > 0.0:
		filter = maxf(0.0, filter - dt / FILTER_SECONDS)
		gain *= 0.12
	elif masked:
		gain *= 0.7
	radiation = clampf(radiation + gain * dt - (0.03 * dt if hot <= 0.0 else 0.0), 0.0, 100.0)


func _suffer(dt: float) -> void:
	var heavy := clampf((load_kilograms() - HEAVY) / 20.0, 0.0, 1.0)
	player.pace = lerpf(1.0, 0.55, heavy) * lerpf(0.8, 1.0, clampf(stamina / 30.0, 0.0, 1.0)) \
		* lerpf(0.7, 1.0, clampf(blood / 40.0, 0.0, 1.0))
	player.strength = lerpf(0.55, 1.0, clampf(hunger / 30.0, 0.0, 1.0)) * lerpf(0.5, 1.0, clampf(stamina / 40.0, 0.0, 1.0))
	# The player heals on their own. Running on empty holds that back.
	var hurting := 0.0
	if hunger <= 0.0:
		hurting += 0.5
	if thirst <= 0.0:
		hurting += 0.9
	if radiation > 75.0:
		hurting += (radiation - 75.0) * 0.06
	if blood < 25.0:
		hurting += (25.0 - blood) * 0.12
	if hurting > 0.0 and player.health > 0.0:
		player._since_hurt = 0.0
		player.health -= hurting * dt
		if player.health <= 0.0:
			player.hurt(1.0, player.camera.global_position)


## Anything edible held to the mouth goes down a little at a time.
func _mouth(dt: float) -> void:
	for h in player.hands:
		var i := h.item
		if i == null or i.global_position.distance_to(player.mouth_position()) > 0.17:
			continue
		var eat := _nutrition(i)
		if eat.is_empty() or (i is WLCan and not i.is_open):
			continue
		if eat.get("vessel", false) and i.get_meta("left", 1.0) <= 0.0:
			continue
		# Bottles have to be tipped.
		if eat.get("vessel", false) and i.global_basis.y.y > 0.55:
			continue
		var share := minf(dt / float(eat.time), i.get_meta("left", 1.0))
		hunger = clampf(hunger + eat.get("hunger", 0.0) * share, 0.0, 100.0)
		thirst = clampf(thirst + eat.get("thirst", 0.0) * share, 0.0, 100.0)
		radiation = clampf(radiation + eat.get("rad", 0.0) * share, 0.0, 100.0)
		blood = clampf(blood + eat.get("blood", 0.0) * share, 0.0, 100.0)
		i.set_meta("left", i.get_meta("left", 1.0) - share)
		_mouthful -= dt
		if _mouthful <= 0.0:
			_mouthful = 0.9
			Sfx.play(&"drink" if eat.get("vessel", false) or i.title == "Warm soda" else &"eat", player.mouth_position(), -2.0)
			h.buzz(0.2, 0.04)
		if i.get_meta("left") <= 0.001:
			ate.emit(i)
			if eat.get("vessel", false):
				i.title = "Empty bottle"
				i.set_meta("left", 0.0)
				i.mass = 0.1
			else:
				h.item = null
				i.queue_free()


func _nutrition(i: Item) -> Dictionary:
	if i.has_meta("eat"):
		return i.get_meta("eat")
	match i.get_meta("food_kind", ""):
		"water":
			return {"thirst": 50.0, "time": 4.0, "vessel": true}
		"ration":
			return {"hunger": 45.0, "thirst": -4.0, "time": 5.0}
		"treat":
			return {"hunger": 4.0, "time": 1.0}
		"meat":
			if i.has_meta("cooked"):
				return {"hunger": 35.0, "rad": 4.0, "time": 6.0}
			return {"hunger": 14.0, "rad": 22.0, "time": 7.0}
	return {}


## Hold a bandage against your other forearm and it winds on.
func _dress_wound(dt: float) -> void:
	for k in 2:
		var h := player.hands[k]
		if h.item == null or not h.item.title.to_lower().ends_with("bandage"):
			continue
		var arm := player.hands[1 - k]
		if h.item.global_position.distance_to(arm.to_global(Vector3(0, -0.14, 0))) > 0.14 or (bleeding <= 0.0 and blood > 95.0):
			_bandaging = 0.0
			return
		_bandaging += dt
		h.buzz(0.15, 0.02)
		if _bandaging > 1.6:
			_bandaging = 0.0
			var soaked := h.item.title.begins_with("Soaked")
			bleeding = bleeding * 0.5 if soaked else 0.0
			blood = minf(100.0, blood + (12.0 if soaked else 30.0))
			Sfx.play(&"item_stow", arm.global_position)
			var used := h.item
			h.item = null
			used.queue_free()
			Props._add(arm, Props._can(0.047, 0.07, 0.042), Props._mat(Color(0.66, 0.6, 0.48), 1.0),
				Vector3(-0.022 if arm.left else 0.022, -0.16, 0))
		return


## A mask pulled onto the face stays on. Grab at your chin to take it off.
func _mask(dt: float) -> void:
	var face := player.camera.global_transform * Vector3(0, -0.04, -0.08)
	for h in player.hands:
		if h.item and h.item.title == "Gas mask" and not masked:
			if h.item.global_position.distance_to(face) < 0.13 and _mask_ready:
				mask_item = h.item
				h.item = null
				mask_item.held_by = null
				mask_item.freeze = true
				mask_item.visible = false
				mask_item.collision_layer = 0
				mask_item.remove_from_group("items")
				mask_item.reparent(self)
				masked = true
				_mask_ready = false
				Sfx.play(&"item_stow", face)
			elif h.item and h.item.global_position.distance_to(face) > 0.22:
				_mask_ready = true
		elif h.item and h.item.title == "Mask filter" and h.item.global_position.distance_to(face) < 0.15:
			if masked and filter < 0.95:
				var used := h.item
				h.item = null
				used.queue_free()
				filter = 1.0
				Sfx.play(&"item_grab", face)
		elif masked and h.item == null and h.is_fist() and _mask_ready and h.global_position.distance_to(face) < 0.12:
			mask_item.visible = true
			mask_item.collision_layer = 2
			mask_item.add_to_group("items")
			mask_item.reparent(Game.level)
			masked = false
			_mask_ready = false
			h.take(mask_item)
	if masked and not _mask_ready:
		_mask_ready = player.hands.all(func(h: Hand) -> bool: return h.global_position.distance_to(face) > 0.25)


## Fire cooks meat and boils cloudy water.
func _boil(dt: float) -> void:
	for fire: Node3D in get_tree().get_nodes_in_group("fire"):
		for i: Item in get_tree().get_nodes_in_group("food"):
			if i.pack or not i.is_inside_tree():
				continue
			var off := i.global_position - fire.global_position
			if off.y < -0.1 or off.y > 0.9 or Vector2(off.x, off.z).length() > 0.45:
				continue
			_cook[i] = _cook.get(i, 0.0) + dt
			if fmod(_cook[i], 1.0) < dt:
				Sfx.play(&"sizzle", i.global_position, -10.0)
			if _cook[i] > 6.0:
				_cook.erase(i)
				_cooked(i)


func _cooked(i: Item) -> void:
	if i.get_meta("food_kind") == "meat" and not i.has_meta("cooked"):
		i.set_meta("cooked", true)
		if not i is WLCan:
			i.title = "Cooked meat"
		for m: MeshInstance3D in i.find_children("*", "MeshInstance3D", true, false):
			var dark := Props._mat(Color(0.13, 0.06, 0.03), 0.6)
			m.material_overlay = null
			m.material_override = dark
	elif i.get_meta("eat", {}).get("dirty", false):
		i.set_meta("eat", {"thirst": 45.0, "time": 4.0, "vessel": true})
		i.title = "Boiled water"


func _noises(dt: float) -> void:
	var at := player.camera.global_position
	# The counter on your wrist clicks faster the hotter it gets.
	_click -= dt * (0.25 + hot * 6.0)
	if _click <= 0.0:
		_click = randf_range(0.4, 1.6)
		if hot > 0.02:
			Sfx.play(&"geiger_click", player.wrist.global_position, -8.0, 0.02)
	if bleeding > 0.05:
		_drip -= dt
		if _drip <= 0.0:
			_drip = lerpf(1.6, 0.4, clampf(bleeding, 0.0, 1.0))
			Gore.drip(player.global_position + Vector3(0, 1.0, 0))
	if paused:
		return
	if radiation > 30.0:
		_cough -= dt * (1.0 + (radiation - 30.0) / 25.0)
		if _cough <= 0.0:
			_cough = randf_range(14.0, 30.0)
			var covered := covering_mouth()
			Sfx.play(&"cough", at, -16.0 if covered else -2.0)
			Game.noise(at, 2.5 if covered else 15.0)
			if radiation > 55.0:
				Gore.drip(player.mouth_position())
	if hunger < 25.0:
		_growl -= dt
		if _growl <= 0.0:
			_growl = randf_range(25.0, 50.0)
			Sfx.play(&"stomach_growl", player.hip_position(), -3.0)
			Game.noise(at, 7.0)
	# Raw meat on you leaves a trail they follow.
	_meat -= dt
	if _meat <= 0.0:
		_meat = 7.0
		if smells():
			Game.noise(at, 18.0)


func covering_mouth() -> bool:
	return player.hands.any(func(h: Hand) -> bool:
		return h.item == null and h.global_position.distance_to(player.mouth_position()) < 0.15)


func smells() -> bool:
	if player.pack == null or not player.pack.worn:
		return false
	return player.pack.contents.any(func(i: Item) -> bool:
		return i.get_meta("food_kind", "") == "meat" and not i.has_meta("cooked") and not i is WLCan)


## Clean running water takes some of the dust off.
func wash(dt: float) -> void:
	radiation = maxf(0.0, radiation - dt * 4.0)
