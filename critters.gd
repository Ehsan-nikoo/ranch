## Little animals wandering about inside a pen: chickens pecking in the coop's run, sheep grazing in
## theirs. Each picks a spot inside `area` (the pen's own x/z), walks there, stands a while, and
## goes again; chickens hop as they go and bob their heads down to peck. Built from boxes, kept as
## children of the building so they scale and turn with it.
class_name Critters
extends Node3D

var area := Rect2(-2, -2, 4, 4)
var count := 6
var mesh: Mesh
var walk := 0.8            # m/s
var hop := 0.0             # chickens: the little bounce while walking
static var _mat: StandardMaterial3D
var _kids: Array = []      # {node, target, wait}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	for i in count:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		if _mat == null:
			_mat = material()
		mi.material_override = _mat
		mi.position = _spot()
		mi.rotation.y = _rng.randf() * TAU
		add_child(mi)
		_kids.append({node = mi, target = mi.position, wait = _rng.randf_range(0.0, 3.0), t = _rng.randf() * TAU})


func _spot() -> Vector3:
	return Vector3(_rng.randf_range(area.position.x, area.end.x), 0, _rng.randf_range(area.position.y, area.end.y))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	for k in _kids:
		var n: MeshInstance3D = k.node
		k.t += delta
		if k.wait > 0.0:
			k.wait -= delta
			n.position.y = 0.0
			if hop > 0.0:  # pecking
				n.rotation.x = maxf(0.0, sin(k.t * 5.0)) * 0.45
			continue
		var d: Vector3 = k.target - n.position
		d.y = 0.0
		if d.length() < 0.1:
			k.wait = _rng.randf_range(1.5, 6.0)
			k.target = _spot()
			continue
		n.rotation.x = 0.0
		n.rotation.y = lerp_angle(n.rotation.y, atan2(d.x, d.z), minf(1.0, delta * 5.0))
		n.position += d.normalized() * minf(walk * delta, d.length())
		n.position.y = absf(sin(k.t * 12.0)) * hop


## A hen, about 40 cm tall: white body, red comb, yellow beak and legs. Faces +Z.
static func hen(body := Color(0.95, 0.93, 0.88)) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_part(st, Vector3(0.24, 0.2, 0.32), Vector3(0, 0.2, 0), body)
	_part(st, Vector3(0.14, 0.16, 0.14), Vector3(0, 0.36, 0.14), body)
	_part(st, Vector3(0.12, 0.14, 0.1), Vector3(0, 0.27, -0.18), body, Vector3(-0.5, 0, 0))  # tail
	_part(st, Vector3(0.04, 0.07, 0.09), Vector3(0, 0.47, 0.15), Color(0.8, 0.12, 0.08))  # comb
	_part(st, Vector3(0.05, 0.04, 0.06), Vector3(0, 0.35, 0.24), Color(0.95, 0.7, 0.2))   # beak
	for x in [-0.06, 0.06]:
		_part(st, Vector3(0.025, 0.12, 0.025), Vector3(x, 0.06, 0), Color(0.95, 0.7, 0.2))
	st.generate_normals()
	return st.commit()


## A sheep, about 0.9 m tall: a fluffy cream fleece, black face and legs. Faces +Z.
static func sheep(fleece := Color(0.93, 0.9, 0.82)) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var black := Color(0.12, 0.1, 0.09)
	_part(st, Vector3(0.62, 0.5, 0.95), Vector3(0, 0.62, 0), fleece)
	_part(st, Vector3(0.7, 0.4, 0.7), Vector3(0, 0.66, 0.05), fleece)
	_part(st, Vector3(0.5, 0.18, 0.8), Vector3(0, 0.9, 0), fleece)
	_part(st, Vector3(0.24, 0.3, 0.3), Vector3(0, 0.82, 0.56), black, Vector3(0.35, 0, 0))  # head
	_part(st, Vector3(0.3, 0.12, 0.2), Vector3(0, 0.98, 0.5), fleece)  # a tuft on top
	for e in [-1.0, 1.0]:
		_part(st, Vector3(0.16, 0.05, 0.08), Vector3(0.17 * e, 0.88, 0.55), black, Vector3(0, 0, 0.4 * e))  # ears
	for x in [-0.18, 0.18]:
		for z in [-0.3, 0.3]:
			_part(st, Vector3(0.09, 0.4, 0.09), Vector3(x, 0.2, z), black)
	st.generate_normals()
	return st.commit()


static func _part(st: SurfaceTool, size: Vector3, at: Vector3, c: Color, rot := Vector3.ZERO) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var arr := bm.get_mesh_arrays()
	var cols := PackedColorArray()
	cols.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	cols.fill(c)
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.set_color(c)
	st.append_from(m, 0, Transform3D(Basis.from_euler(rot), at))


## A pen's area in the building's own x/z, as meters for animals that don't grow with the building.
static func scaled(r: Rect2, sc: Vector3) -> Rect2:
	return Rect2(r.position.x * sc.x, r.position.y * sc.z, r.size.x * sc.x, r.size.y * sc.z)


## Vertex colours lit like everything else.
static func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	return m
