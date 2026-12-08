## Bakes the wild and farm animal models into small still meshes for the game (see Beasts).
##   godot --headless --path . res://tools/beast_bake.tscn -- --src=<folder with the downloaded models>
## Each model is posed (its own idle pose, skinned here on the CPU), turned nose toward +Z, scaled to
## its length, set on y = 0, and, for the four-legged ones, given leg weights in COLOR so the legs can
## swing in horse.gdshader like the horse's. Writes models/beasts/<id>.res and <id>.jpg (the coat).
extends Node3D

const OUT := "res://models/beasts/"
# id, model file under --src, nose-to-tail metres, legs ("four" / ""), texture size, which way the nose
# points in the model ("" = guess: toward the highest point), the animation and seconds into it for the
# pose ("" = its first), and the belly height as a share of the height (0 = find it)
const LIST := [
	["hen", "hen_tib/scene.gltf", 0.42, "", 128, "", 0.0, "", 0.0],
	["rooster", "hen_rukh/scene.gltf", 0.5, "", 256, "", 0.3, "chik|chikWalk", 0.0],
	["sheep", "sheep_ken/scene.gltf", 1.25, "four", 512, "", 0.0, "", 0.0],
	["rabbit", "rabbit_wm/scene.gltf", 0.42, "", 256, "", 0.0, "", 0.0],
	["deer", "deer_ken/scene.gltf", 1.7, "four", 512, "", 0.0, "", 0.0],
	["fox", "civ_fox/fox.glb", 1.0, "four", 256, "", 0.0, "", 0.34],
	["wolf", "wolf_wm/scene.gltf", 1.5, "four", 512, "", 0.0, "", 0.0],
	["bison", "civ_bison/bison.glb", 3.0, "four", 512, "", 0.0, "", 0.0],
	["elk", "civ_caribou/caribou.glb", 2.3, "four", 512, "", 0.0, "", 0.0],
	["eagle", "eagle_dino/scene.gltf", 2.0, "", 512, "+z", 0.25, "", 0.0],   # wingspan, not length
]

var src := "res://zoo_tmp/"
var only := []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--src="):
			src = a.substr(6)
		if a.begins_with("--only="):
			only = Array(a.substr(7).split(","))
	DirAccess.make_dir_recursive_absolute(OUT)
	for e in LIST:
		if only.is_empty() or e[0] in only:
			await _bake(e)
	get_tree().quit()


func _find(n: Node, cls: String, out: Array) -> void:
	if n.is_class(cls):
		out.append(n)
	for c in n.get_children():
		_find(c, cls, out)


func _bake(e: Array) -> void:
	var root: Node3D = load(src + e[1]).instantiate()
	add_child(root)
	var aps := []
	_find(root, "AnimationPlayer", aps)
	if not aps.is_empty():
		var ap: AnimationPlayer = aps[0]
		var l := ap.get_animation_list()
		if l.size() > 0:
			ap.play(e[7] if e[7] != "" else l[0])
			ap.seek(e[6], true)
			ap.pause()
	await get_tree().process_frame
	await get_tree().process_frame
	var mis := []
	_find(root, "MeshInstance3D", mis)
	# every vertex in world space, posed; one surface per source texture
	var groups := {}   # texture key -> [arrays..., image]
	var lo := Vector3.INF
	var hi := -Vector3.INF
	var parts := []
	for mi: MeshInstance3D in mis:
		var skel: Skeleton3D = mi.get_node_or_null(mi.skeleton) as Skeleton3D if mi.skin or mi.get_skin_reference() else null
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var V: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var N: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			if skel and a[Mesh.ARRAY_BONES] != null:
				var skin: Skin = mi.skin if mi.skin else mi.get_skin_reference().get_skin()
				skel.force_update_all_bone_transforms()
				var mats: Array[Transform3D] = []
				for j in skin.get_bind_count():
					var bone := skin.get_bind_bone(j)
					if bone < 0:
						bone = skel.find_bone(skin.get_bind_name(j))
					mats.append(skel.get_bone_global_pose(bone) * skin.get_bind_pose(j))
				var B: PackedInt32Array = a[Mesh.ARRAY_BONES]
				var W: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
				var per := B.size() / V.size()
				var to_world := skel.global_transform
				for i in V.size():
					var p := Vector3.ZERO
					var n := Vector3.ZERO
					var tw := 0.0
					for w in per:
						var wt := W[i * per + w]
						if wt <= 0.0:
							continue
						var m: Transform3D = mats[B[i * per + w]]
						p += m * V[i] * wt
						n += m.basis * N[i] * wt
						tw += wt
					if tw > 0.0:
						p /= tw
					V[i] = to_world * p
					N[i] = (to_world.basis * n).normalized()
			else:
				var t := mi.global_transform
				for i in V.size():
					V[i] = t * V[i]
					N[i] = (t.basis * N[i]).normalized()
			for v in V:
				lo = lo.min(v)
				hi = hi.max(v)
			var mat: Material = mi.get_active_material(s)
			var tex: Texture2D = mat.albedo_texture if mat is BaseMaterial3D else null
			var key := tex.resource_path if tex else "none"
			parts.append([V, N, a[Mesh.ARRAY_TEX_UV], a[Mesh.ARRAY_INDEX], key, tex, mat])
	# turn: nose along +Z
	var along_x := hi.x - lo.x > hi.z - lo.z
	var top := Vector3(0, -INF, 0)
	for p in parts:
		for v in p[0]:
			if v.y > top.y:
				top = v
	var mid := (lo + hi) * 0.5
	var nose: String = e[5]
	if nose == "":
		nose = ("+x" if top.x > mid.x else "-x") if along_x else ("+z" if top.z > mid.z else "-z")
	var turn: float = {"+z": 0.0, "-z": PI, "+x": -PI * 0.5, "-x": PI * 0.5}[nose]
	var length: float = maxf(hi.x - lo.x, hi.z - lo.z)
	var place := Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * e[2] / length), Vector3.ZERO) * Transform3D(Basis(), -Vector3(mid.x, lo.y, mid.z))
	# one surface per texture
	var st := {}
	for p in parts:
		var V: PackedVector3Array = p[0]
		var N: PackedVector3Array = p[1]
		for i in V.size():
			V[i] = place * V[i]
			N[i] = (place.basis * N[i]).normalized()
		if not st.has(p[4]):
			st[p[4]] = {v = PackedVector3Array(), n = PackedVector3Array(), uv = PackedVector2Array(), idx = PackedInt32Array(), tex = p[5], mat = p[6]}
		var g: Dictionary = st[p[4]]
		var base: int = g.v.size()
		g.v.append_array(V)
		g.n.append_array(N)
		var uv: PackedVector2Array = p[2] if p[2] != null else PackedVector2Array()
		if uv.size() != V.size():
			uv.resize(V.size())
		g.uv.append_array(uv)
		var I: PackedInt32Array = p[3] if p[3] != null else PackedInt32Array(range(V.size()))
		for k in I:
			g.idx.append(base + k)
	var am := ArrayMesh.new()
	var all := PackedVector3Array()
	for k in st:
		all.append_array(st[k].v)
	var piv := _pivots(all, e[8]) if e[3] == "four" else Vector4()
	var n_tex := 0
	for k in st:
		var g: Dictionary = st[k]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = g.v
		a[Mesh.ARRAY_NORMAL] = g.n
		a[Mesh.ARRAY_TEX_UV] = g.uv
		a[Mesh.ARRAY_INDEX] = g.idx
		a[Mesh.ARRAY_COLOR] = _weights(g.v, piv) if e[3] == "four" else _none(g.v.size())
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		# the coat: shrunk and saved beside the mesh
		var img := _image(g.tex, g.mat)
		var name := "%s%s.png" % [e[0], "" if n_tex == 0 else "_%d" % n_tex]
		if img:
			var sz: int = e[4]
			if img.get_width() > sz or img.get_height() > sz:
				img.resize(mini(sz, img.get_width()), mini(sz, img.get_height()), Image.INTERPOLATE_LANCZOS)
			if img.detect_alpha() == Image.ALPHA_NONE:
				name = name.replace(".png", ".jpg")
				img.save_jpg(ProjectSettings.globalize_path(OUT + name), 0.85)
			else:
				img.save_png(ProjectSettings.globalize_path(OUT + name))
		am.surface_set_name(am.get_surface_count() - 1, name)
		n_tex += 1
	am.set_meta("pivots", piv)
	ResourceSaver.save(am, OUT + e[0] + ".res")
	var tris := 0
	for k in st:
		tris += st[k].idx.size() / 3
	print("BAKED ", e[0], " nose ", nose, " tris ", tris, " surfaces ", st.size(), " pivots ", piv, " size ", Vector3(hi - lo) * (e[2] / length))
	root.queue_free()


func _image(tex: Texture2D, mat: Material) -> Image:
	if tex == null:
		var c := (mat as BaseMaterial3D).albedo_color if mat is BaseMaterial3D else Color(0.8, 0.8, 0.8)
		var im := Image.create(4, 4, false, Image.FORMAT_RGB8)
		im.fill(c)
		return im
	var path := tex.resource_path
	if path != "" and not path.contains("::") and FileAccess.file_exists(path):
		var im := Image.load_from_file(ProjectSettings.globalize_path(path))
		if im:
			im.convert(Image.FORMAT_RGBA8)
			return im
	var im2 := tex.get_image()
	if im2 and im2.is_compressed():
		im2.decompress()
	if im2:
		im2.convert(Image.FORMAT_RGBA8)
	return im2


func _none(n: int) -> PackedColorArray:
	var c := PackedColorArray()
	c.resize(n)
	c.fill(Color(0, 0, 0, 0))
	return c


## Hip height, fore and hind leg z, knee height (as the horse's), from the hoof-high vertices.
func _pivots(v: PackedVector3Array, belly_share := 0.0) -> Vector4:
	var zlo := INF
	var zhi := -INF
	var height := 0.0
	for p in v:
		zlo = minf(zlo, p.z)
		zhi = maxf(zhi, p.z)
		height = maxf(height, p.y)
	var fz := 0.0
	var fn := 0
	var hz := 0.0
	var hn := 0
	for p in v:
		if p.y < height * 0.08:
			if p.z > (zlo + zhi) * 0.5:
				fz += p.z
				fn += 1
			else:
				hz += p.z
				hn += 1
	fz /= maxi(fn, 1)
	hz /= maxi(hn, 1)
	var m := (fz + hz) * 0.5
	var belly := INF
	for p in v:
		if absf(p.z - m) < (fz - hz) * 0.2:
			belly = minf(belly, p.y)
	if belly_share > 0.0:
		belly = belly_share * height
	return Vector4(belly + 0.04 * height, fz, hz, belly * 0.5)


func _weights(v: PackedVector3Array, piv: Vector4) -> PackedColorArray:
	var col := PackedColorArray()
	col.resize(v.size())
	var hip := piv.x
	var belly := hip * 0.9
	var mid := (piv.y + piv.z) * 0.5
	var reach := absf(piv.y - piv.z) * 0.32
	for i in v.size():
		var p := v[i]
		var fore := p.z > mid
		var w := clampf((hip - p.y) / maxf(hip - belly * 0.75, 0.01), 0.0, 1.0)
		if absf(p.z - (piv.y if fore else piv.z)) > reach:
			w = 0.0
		var diag := (p.x > 0.0) == fore
		var k := clampf((piv.w + 0.04 * hip - p.y) / (0.1 * hip), 0.0, 1.0) * w
		col[i] = Color(w, 1.0 if diag else 0.0, 1.0 if fore else 0.0, k)
	return col
