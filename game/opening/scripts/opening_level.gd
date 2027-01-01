class_name OpeningLevel
extends Level
## Shared tools for the base, the flight and the crash: waiting, talking,
## people, props with plain stand-ins, sky and light.

## Comes once per physics step. Story code waits on this and nothing else, so it
## stops by itself when the level is thrown away.
signal tick(dt: float)

var talk: Talk
var player: Player


func _enter_tree() -> void:
	if talk == null:
		talk = Talk.new()
		add_child(talk)


func _exit_tree() -> void:
	if player and is_instance_valid(player):
		player.camera.far = 60.0
		player.rooted = false


func _physics_process(dt: float) -> void:
	_step(dt)
	if not indoors.is_empty() and Engine.get_physics_frames() % 18 == 0:
		_shade_movers()
	tick.emit(dt)


## Override for things that happen every step.
func _step(_dt: float) -> void:
	pass


func wait(seconds: float) -> void:
	while seconds > 0.0:
		seconds -= await tick


## Waits for something to become true. Returns false if it took too long.
func until(ready: Callable, patience := 1e9) -> bool:
	while not ready.call():
		if patience <= 0.0:
			return false
		patience -= await tick
	return true


func say(id: String, pause := 0.25) -> void:
	await wait(talk.start(id) + pause)


func person(kind: String, at: Vector3, yaw := 0.0, title := "") -> Person:
	var p := Person.make(kind)
	p.position = at
	p.rotation.y = yaw
	add_child(p)
	if title != "":
		talk.speakers[title] = p
	return p


func walk_to(p: Person, points: Array[Vector3], face := INF) -> void:
	p.walk(points, face)
	await until(func() -> bool: return not p.is_walking(), 40.0)


## A model from the props library, or a plain box of this size until it exists.
func prop(title: String, at: Vector3, yaw := 0.0, size := Vector3.ONE, color := Color(0.2, 0.21, 0.15)) -> Node3D:
	var n: Node3D = null
	if ResourceLoader.exists("res://props/%s.tscn" % title) or ResourceLoader.exists("res://props/%s.gd" % title):
		n = Game.make("props/" + title)
	if n == null:
		var body := StaticBody3D.new()
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = size
		c.shape = b
		c.position.y = size.y * 0.5
		body.add_child(c)
		Props._add(body, Props._box(size.x, size.y, size.z), SetKit.surface("steel", color * 2.0, 0.8, 0.8), Vector3(0, size.y * 0.5, 0))
		n = body
	n.position = at
	n.rotation.y = yaw
	add_child(n)
	if is_indoors(at + Vector3.UP * 0.5):
		shade(n, true)
		for v: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
			v.visibility_range_end = 19.0
	return n


## The first item that exists out of these paths, or the stand-in.
func item(paths: Array[String], stand_in: Callable) -> Item:
	for p in paths:
		if ResourceLoader.exists("res://%s.gd" % p) or ResourceLoader.exists("res://%s.tscn" % p):
			var made := Game.make(p)
			if made is Item:
				return made
			if made:
				made.free()
	return stand_in.call()


static func plain_item(title: String, size: Vector3, mass: float, color: Color) -> Item:
	var i := Item.new()
	i.title = title
	i.size = size
	i.mass = mass
	Props._add(i, Props._box(size.x, size.y, size.z), Props._mat(color, 0.6, 0.2), Vector3.ZERO)
	i.box(size)
	return i


func sky(material: Material, ambient: Color, energy: float, fog: Color, fog_density: float) -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = material
	e.sky.radiance_size = Sky.RADIANCE_SIZE_32
	e.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = ambient
	e.ambient_light_energy = energy
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.fog_enabled = true
	e.fog_light_color = fog
	e.fog_density = fog_density
	e.fog_sky_affect = 0.0
	var w := WorldEnvironment.new()
	w.environment = e
	add_child(w)
	return e


func sky_look(values: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://opening/sky.gdshader")
	m.set_shader_parameter("noise_tex", ZombieModel.noise())
	for v: String in values:
		m.set_shader_parameter(v, values[v])
	return m


## Boxes the sun cannot reach. There are no real shadows, so anything indoors is
## kept on a layer the sun ignores.
var indoors: Array[AABB] = []
const SHADE := 2


func is_indoors(at: Vector3) -> bool:
	for b in indoors:
		if b.has_point(at):
			return true
	return false


func shade(n: Node3D, inside: bool) -> void:
	for v: VisualInstance3D in n.find_children("*", "VisualInstance3D", true, false):
		if not v is Light3D:
			v.layers = SHADE if inside else 1


## Re-checks who is indoors. People and the player move between the two.
func _shade_movers() -> void:
	var movers: Array[Node3D] = []
	movers.append_array(find_children("*", "Person", true, false))
	if player:
		movers.append(player)
		movers.append_array(player.hands)
	for i: Node3D in get_tree().get_nodes_in_group("items"):
		movers.append(i)
	for m in movers:
		var inside := is_indoors(m.global_position + Vector3.UP * 0.5)
		if m is Person:
			# Nobody draws through walls or from across the base.
			var eye := get_viewport().get_camera_3d().global_position
			m.visible = m.global_position.distance_to(eye) < (17.0 if inside else 48.0)
		if m.get_meta("shaded", false) != inside:
			m.set_meta("shaded", inside)
			shade(m, inside)


func sun(turn: Vector3, color: Color, energy: float) -> DirectionalLight3D:
	var s := DirectionalLight3D.new()
	s.rotation = turn
	s.light_color = color
	s.light_energy = energy
	s.light_cull_mask = 0xFFFFFFFF & ~SHADE
	add_child(s)
	return s


func lamp(at: Vector3, color: Color, energy: float, reach: float, parent: Node3D = self) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.position = at
	o.light_color = color
	o.light_energy = energy
	o.omni_range = reach
	parent.add_child(o)
	return o


func sign_text(words: String, at: Vector3, yaw: float, height: float, color: Color, parent: Node3D = self) -> Label3D:
	var l := Label3D.new()
	l.text = words
	l.font_size = 64
	l.pixel_size = height / 64.0
	l.outline_size = 0
	l.modulate = color
	l.shaded = true
	l.double_sided = false
	l.position = at
	l.rotation.y = yaw
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	parent.add_child(l)
	return l


## Applies the painted look to a model built by opening/tools/make_heli.py.
static func dress_heli(root: Node3D, ash := 0.0) -> void:
	var looks := {
		"Paint": SetKit.surface("concrete", Color(1, 1, 1), 0.5, 0.7, 0.0, 0.0, ash, 2.5),
		"Dark": SetKit.surface("concrete", Color(1, 1, 1), 0.9, 0.55, 0.0, 0.0, ash * 0.6, 2.4),
		"Metal": SetKit.surface("steel", Color(1, 1, 1), 1.3, 0.5, 0.3, 0.0, ash, 2.0),
		"Seat": SetKit.surface("camo", Color(1, 1, 1), 1.6, 0.95, 0.0, 0.0, ash * 0.6, 3.6),
	}
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for s in m.mesh.get_surface_count():
			var title := m.mesh.surface_get_material(s).resource_name
			if looks.has(title):
				m.set_surface_override_material(s, looks[title])
			elif title == "Screen":
				var g := StandardMaterial3D.new()
				g.vertex_color_use_as_albedo = true
				g.emission_enabled = true
				g.emission = Color(0.25, 0.4, 0.3)
				g.emission_energy_multiplier = 0.6 if ash == 0.0 else 0.0
				m.set_surface_override_material(s, g)


static func near(a: Vector3, b: Vector3, reach: float) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length() < reach


func player_near(at: Vector3, reach: float) -> bool:
	return near(player.global_position, at, reach)
