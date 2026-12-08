## The animals baked from 3D models by tools/beast_bake.gd (see CREDITS.md): still meshes with nose
## toward +Z and feet on y = 0, drawn with the horse's shader so four-legged ones swing their legs
## (instance uniforms `phase` and `amp`) and any of them can be tinted or washed paler.
class_name Beasts

const DIR := "res://models/beasts/"

static var _mesh := {}
static var _mat := {}


static func mesh(id: String) -> ArrayMesh:
	if not _mesh.has(id):
		_mesh[id] = load(DIR + id + ".res")
	return _mesh[id]


## One material per (animal, surface, tint, paleness).
static func material(id: String, surface := 0, tint := Color.WHITE, pale := 0.0) -> ShaderMaterial:
	var key := "%s %d %s %.2f" % [id, surface, str(tint), pale]
	if not _mat.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://horse.gdshader")
		var am := mesh(id)
		m.set_shader_parameter("tex", load(DIR + am.surface_get_name(surface)))
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("pale", pale)
		m.set_shader_parameter("cutout", am.surface_get_name(surface).ends_with(".png"))
		m.set_shader_parameter("pivots", am.get_meta("pivots", Vector4()))
		_mat[key] = m
	return _mat[key]


## A ready MeshInstance3D of the animal.
static func make(id: String, tint := Color.WHITE, pale := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(id)
	for s in mi.mesh.get_surface_count():
		mi.set_surface_override_material(s, material(id, s, tint, pale))
	return mi
