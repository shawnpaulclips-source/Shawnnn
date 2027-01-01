class_name Knife
extends Item

const LENGTH := 0.19
## Forward: blade continues out of the top of the fist. Back: icepick grip.
const FORWARD := Transform3D(Basis.IDENTITY, Vector3.ZERO)

var _reversed := false


func _ready() -> void:
	title = "Combat knife"
	mass = 0.35
	size = Vector3(0.04, 0.045, 0.32)
	blade_base = Vector3(0, 0, -0.065)
	blade_tip = Vector3(0, 0, -0.065 - LENGTH)
	hold = FORWARD
	var grip := Props._mat(Color(0.07, 0.065, 0.055), 0.9)
	var steel := Props._mat(Color(0.36, 0.37, 0.38), 0.3, 0.85)
	var edge := Props._mat(Color(0.75, 0.77, 0.78), 0.15, 0.95)
	for k in 6:
		var ring := Props._can(0.0145 if k % 2 == 0 else 0.0128, 0.019)
		Props._add(self, ring, grip, Vector3(0, 0, 0.05 - k * 0.0185), Vector3(PI / 2, 0, 0))
	Props._add(self, Props._can(0.016, 0.014), steel, Vector3(0, 0, 0.066), Vector3(PI / 2, 0, 0))
	Props._add(self, Props._box(0.014, 0.06, 0.007), steel, Vector3(0, 0, -0.06))
	Props._add(self, _blade(0.0048, 0.030, 1.0), steel, Vector3(0, 0, -0.064))
	Props._add(self, _blade(0.0012, 0.036, 1.01), edge, Vector3(0, -0.002, -0.064))
	box(Vector3(0.03, 0.04, 0.32), Vector3(0, 0, -0.09))


static func _blade(thick: float, tall: float, stretch: float) -> ArrayMesh:
	var n := LENGTH * stretch
	var outline := [Vector2(0, tall * 0.5), Vector2(-n * 0.62, tall * 0.5), Vector2(-n, -tall * 0.05),
		Vector2(-n * 0.9, -tall * 0.32), Vector2(-n * 0.75, -tall * 0.5), Vector2(0, -tall * 0.5)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for s in [-1.0, 1.0]:
		for i in range(1, outline.size() - 1):
			var tri := [outline[0], outline[i], outline[i + 1]]
			if s > 0.0:
				tri.reverse()
			for p: Vector2 in tri:
				st.add_vertex(Vector3(s * thick * 0.5, p.y, p.x))
	for i in outline.size():
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % outline.size()]
		var h := thick * 0.5
		for v in [Vector3(-h, a.y, a.x), Vector3(h, a.y, a.x), Vector3(-h, b.y, b.x),
				Vector3(h, a.y, a.x), Vector3(h, b.y, b.x), Vector3(-h, b.y, b.x)]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func flip() -> void:
	_reversed = not _reversed
	hold = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) if _reversed else FORWARD
	_grip = hold
	follow()
