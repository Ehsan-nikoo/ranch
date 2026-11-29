## The herd cow: "Farm Cow Animated Dairy cattle" by Rukh3D (CC-BY 4.0), see models/farm_cow/license.txt.
## tools/cow_bake.gd turns its skeleton animations into a vertex-animation texture (VAT) so the whole
## herd draws as one MultiMesh. This class loads the baked results for the herd and the menus.
class_name CowMesh

const WIDTH := 1024        # VAT texture width; each frame takes ceil(vertex_count / WIDTH) rows
const LENGTH := 2.3        # nose-to-tail length after baking, meters
# clip name -> [first frame, frame count]; walk and graze loop, death plays once
const CLIPS := {idle = [0, 24], walk = [24, 16], graze = [40, 8], death = [48, 12]}
const FRAMES := 60
const DIR := "res://models/"
const HORN_Y := 1.215      # in the rest pose the horns are the only thing this high on the head

static var _mat: ShaderMaterial
static var _mesh: ArrayMesh


## The baked mesh, with the horns marked in UV2 so each cow's horns can grow or shrink (cow.gdshader):
## x = how far along the horn (0 at the head, 1 at the tip), y = the vertex at that horn's root.
static func mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var src: ArrayMesh = load(DIR + "cow_mesh.res")
	var a := src.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv2 := PackedVector2Array()
	uv2.resize(v.size())
	var horn := func(p: Vector3) -> bool: return p.y > HORN_Y and p.z > 0.72 and absf(p.x) > 0.07 and absf(p.x) < 0.24
	for side in [-1.0, 1.0]:
		var root := -1
		var tip := HORN_Y
		for i in v.size():
			if horn.call(v[i]) and signf(v[i].x) == side:
				tip = maxf(tip, v[i].y)
				if root < 0 or v[i].y < v[root].y:
					root = i
		for i in v.size():
			if horn.call(v[i]) and signf(v[i].x) == side:
				uv2[i] = Vector2(maxf((v[i].y - HORN_Y) / maxf(tip - HORN_Y, 0.01), 0.001), root)
	a[Mesh.ARRAY_TEX_UV2] = uv2
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_mesh.custom_aabb = src.get_aabb().grow(0.6)
	return _mesh


static func material() -> ShaderMaterial:
	if _mat == null:
		var pos: Texture2D = load(DIR + "cow_vat_pos.res")
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://cow.gdshader")
		_mat.set_shader_parameter("vat_pos", pos)
		_mat.set_shader_parameter("vat_nrm", load(DIR + "cow_vat_nrm.res"))
		_mat.set_shader_parameter("body_tex", load(DIR + "farm_cow/textures/material_baseColor.jpeg"))
		_mat.set_shader_parameter("eye_tex", load(DIR + "farm_cow/textures/eyes_baseColor.jpeg"))
		_mat.set_shader_parameter("rows", pos.get_height() / FRAMES)
		for c in CLIPS:
			_mat.set_shader_parameter(c + "_clip", Vector2i(CLIPS[c][0], CLIPS[c][1]))
	return _mat
