## Wild animals of the prairie: now and then a few rabbits, a pair of deer, a fox, jackals at night,
## an eagle circling high up, a little herd of wild bison, and, once in a long while, a big elk or a
## white wolf turn up on the open land around the ranch, wander a while and go. Take their picture
## in photo mode (Photo.on_shot calls snap) and they go into the «حیوون‌های دشت» book, with a prize
## for each first picture and a big one for the whole book.
class_name Wildlife
extends CanvasLayer

# id, name, rare, when, seasons, group size, m/s, prize for the first picture, where to look
const KINDS := [
	["rabbit", "خرگوش", false, "day", [0, 1, 2], [2, 4], 1.5, 40, "روزها؛ بهار و تابستون و پاییز"],
	["deer", "آهو", false, "dusk", [0, 1, 2, 3], [2, 4], 1.3, 60, "صبح زود و دم غروب"],
	["fox", "روباه", false, "any", [0, 1, 2, 3], [1, 1], 1.1, 60, "هر وقتی؛ ولی تنها و یواشکی"],
	["jackal", "شغال", false, "night", [0, 1, 2, 3], [2, 3], 1.3, 70, "شب‌ها"],
	["eagle", "عقاب", false, "day", [0, 1, 2], [1, 1], 7.0, 80, "روزها، بالای سرت تو آسمون"],
	["bison", "گاومیش وحشی", false, "day", [1, 2], [3, 6], 0.6, 100, "تابستون و پاییز، گله‌ای میان"],
	["elk", "گوزن بزرگ", true, "dusk", [2, 3], [1, 1], 0.9, 300, "خیلی کم پیدا؛ پاییز و زمستون، دم غروب"],
	["wolf", "گرگ سفید", true, "night", [3], [1, 1], 1.4, 400, "خیلی کم پیدا؛ شب‌های زمستون"],
]
const BOOK := 1500           # dollars for the whole book
const REP := 6.0
const MAX_GROUPS := 2
const CHANCE := 0.35         # each game hour, if there's room
const RARE_W := 0.08         # how often a rare one is picked next to a common one
const NEAR := 55.0           # metres: close enough for a picture
const DIR := "user://wild"

var day: DayCycle
var herd: Herd
var land: Land
var builder: Builder
var progress: Progress
var rig: CameraRig
var notify: Callable
var photo: Callable          # opens photo mode
var seen := {}               # id -> pictures taken
var prized := false          # the whole-book prize paid
var _groups: Array = []      # {kind, node, kids: [{node, target, wait, t}], centre, until, leaving, gone}
var _hour := -1.0
var _first := true           # a new ranch gets its first visitors soon
var _rng := RandomNumberGenerator.new()
var _dim: ColorRect
var _panel: PanelContainer
var _sum := UiTheme.label("", 24)
var _grid := GridContainer.new()
var _now := VBoxContainer.new()
var _mat: StandardMaterial3D
var _meshes := {}


func _ready() -> void:
	layer = 3
	_rng.randomize()
	_mat = Critters.material()
	builder.bar_button("حیوون‌های دشت", toggle, "paw")
	_dim = UiTheme.dim(toggle)
	_panel = UiTheme.board()
	add_child(_dim)
	add_child(_panel)
	_dim.visible = false
	_panel.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_panel.add_child(col)
	col.add_child(UiTheme.header("حیوون‌های دشت", builder._button(Button.new(), "بستن", toggle, "cancel")))
	_sum.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sum.custom_minimum_size.x = 1100
	col.add_child(_sum)
	_now.add_theme_constant_override("separation", 6)
	col.add_child(_now)
	_grid.columns = 4
	_grid.layout_direction = Control.LAYOUT_DIRECTION_RTL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	col.add_child(_grid)


func kind(id: String) -> Array:
	for k in KINDS:
		if k[0] == id:
			return k
	return []


func is_open() -> bool:
	return _panel.visible


func toggle() -> void:
	_panel.visible = not _panel.visible
	_dim.visible = _panel.visible
	_rebuild()


# --- coming and going -----------------------------------------------------------------------------

func _fits(k: Array) -> bool:
	if not day.season() in k[4]:
		return false
	var h := day.hour
	match k[3]:
		"day":
			return h >= 7.0 and h < 18.5
		"dusk":
			return (h >= 4.5 and h < 8.5) or (h >= 17.0 and h < 20.5)
		"night":
			return h >= 20.0 or h < 5.0
	return true


func _process(delta: float) -> void:
	if day == null:
		return
	var now := day.day * 24.0 + day.hour
	if _hour < 0.0:
		_hour = now + (0.6 if _first and seen.is_empty() else 0.0)
	if now - _hour >= 1.0:
		_hour = now
		_tick(now)
	for g in _groups:
		_move(g, minf(delta, 0.25))
	for g in _groups.filter(func(g): return g.gone):
		g.node.queue_free()
		_groups.erase(g)


func _tick(now: float) -> void:
	for g in _groups:
		if not g.leaving and now >= g.until:
			_leave(g)
	if _groups.filter(func(g): return not g.leaving).size() >= MAX_GROUPS:
		return
	if not _first and _rng.randf() > CHANCE:
		return
	var pick := KINDS.filter(func(k): return _fits(k) and not _groups.any(func(g): return g.kind == k[0]))
	if pick.is_empty():
		return
	var total := 0.0
	for k in pick:
		total += RARE_W if k[2] else 1.0
	var r := _rng.randf() * total
	for k in pick:
		r -= RARE_W if k[2] else 1.0
		if r <= 0.0:
			if come(k[0], now) != null:
				_first = false
			return


## Brings a group of `id` onto the open prairie; returns the group (or null if there's nowhere).
func come(id: String, now := -1.0) -> Variant:
	var k := kind(id)
	if k.is_empty():
		return null
	if now < 0.0:
		now = day.day * 24.0 + day.hour
	var at := _place(k[0] == "eagle")
	if at == Vector3.INF:
		return null
	var node := Node3D.new()
	node.position = at
	builder.world.add_child(node)
	var g := {kind = id, node = node, kids = [], centre = at, until = now + _rng.randf_range(1.6, 3.2), leaving = false, gone = false, left = 0.0}
	var n := _rng.randi_range(k[5][0], k[5][1])
	for i in n:
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh(id)
		mi.material_override = _mat
		mi.position = _spot(g) if id != "eagle" else Vector3(14, 20, 0)
		mi.rotation.y = _rng.randf() * TAU
		if id == "bison":
			mi.scale = Vector3.ONE * _rng.randf_range(0.85, 1.1)
		node.add_child(mi)
		g.kids.append({node = mi, target = mi.position, wait = _rng.randf_range(0.0, 4.0), t = _rng.randf() * TAU})
	_groups.append(g)
	if notify.is_valid() and (k[2] or not seen.has(id)):
		notify.call(("یه %s نزدیک رنچ پیدا شده! زود برو ازش عکس بگیر" if k[2] else "%s اومده نزدیک رنچ! با «عکس گرفتن» ازشون عکس بگیر تا بره تو دفترچه‌ی حیوون‌ها") % k[1])
	if is_open():
		_rebuild()
	return g


## A spot on open prairie, away from the buildings: unbought land first, then any free ground.
func _place(sky := false) -> Vector3:
	var lim := Land.HALF - 8.0
	for pass_ in 2:
		for i in 60:
			var p := Vector3(_rng.randf_range(-lim, lim), 0, _rng.randf_range(-lim, lim))
			if pass_ == 0 and land.is_open(p) and not sky:
				continue
			if _clear(p, 14.0 if not sky else 0.0):
				return p
	return Vector3.INF


func _clear(p: Vector3, margin: float) -> bool:
	var q := Vector2(p.x, p.z)
	for r in herd._rects:
		if r.grow(margin).has_point(q):
			return false
	return true


func _spot(g: Dictionary) -> Vector3:
	var rad := 12.0 if g.kind == "bison" else 8.0
	for i in 12:
		var off := Vector3(_rng.randf_range(-rad, rad), 0, _rng.randf_range(-rad, rad))
		var p: Vector3 = g.centre + off
		if absf(p.x) < Land.HALF - 3.0 and absf(p.z) < Land.HALF - 3.0 and _clear(p, 1.0):
			return off
	return Vector3.ZERO


## Off they go, out toward the fence, and are gone a little later.
func _leave(g: Dictionary) -> void:
	g.leaving = true
	var out := Vector3(g.centre.x, 0, g.centre.z)
	out = out.normalized() if out.length() > 1.0 else Vector3(1, 0, 0)
	for k in g.kids:
		k.wait = _rng.randf_range(0.0, 1.5)
		k.target = k.node.position + out * 60.0 + (Vector3(0, 30, 0) if g.kind == "eagle" else Vector3.ZERO)


func _move(g: Dictionary, delta: float) -> void:
	var k := kind(g.kind)
	var walk: float = k[6] * (1.8 if g.leaving else 1.0)
	if g.leaving:
		g.left += delta
		if g.left > 35.0:
			g.gone = true
			return
	for c in g.kids:
		var n: MeshInstance3D = c.node
		c.t += delta
		if g.kind == "eagle" and not g.leaving:  # wide slow circles, banked into the turn
			var a: float = c.t * walk / 16.0
			n.position = Vector3(cos(a) * 16.0, 20.0 + sin(c.t * 0.3) * 2.0, sin(a) * 16.0)
			n.rotation = Vector3(0, -a, 0.35)
			continue
		if c.wait > 0.0:
			c.wait -= delta
			if g.kind == "rabbit":
				n.position.y = 0.0
			continue
		var d: Vector3 = c.target - n.position
		if g.kind != "eagle":
			d.y = 0.0
		if d.length() < 0.15:
			c.wait = _rng.randf_range(2.0, 7.0)
			c.target = _spot(g)
			continue
		n.rotation.z = 0.0
		n.rotation.y = lerp_angle(n.rotation.y, atan2(d.x, d.z), minf(1.0, delta * 4.0))
		n.position += d.normalized() * minf(walk * delta, d.length())
		if g.kind == "rabbit":
			n.position.y = absf(sin(c.t * 9.0)) * 0.18


func around() -> Array:
	return _groups.filter(func(g): return not g.leaving)


# --- pictures -------------------------------------------------------------------------------------

## Called with each photo taken: any animal in the picture and near enough goes in the book. Returns
## a line for photo mode to say, or "".
func snap(img: Image) -> String:
	var cam := get_viewport().get_camera_3d()
	if cam == null or img == null:
		return ""
	var vp := get_viewport().get_visible_rect().size
	var got: Array[String] = []
	var best := {}
	for g in _groups:
		for c in g.kids:
			var p: Vector3 = (c.node as Node3D).global_position + Vector3(0, 0.5, 0)
			var dist := cam.global_position.distance_to(p)
			if dist > NEAR * (1.6 if g.kind in ["eagle", "bison", "elk"] else 1.0) or cam.is_position_behind(p) or not cam.is_position_in_frustum(p):
				continue
			var s := cam.unproject_position(p)
			if s.x < vp.x * 0.05 or s.x > vp.x * 0.95 or s.y < vp.y * 0.05 or s.y > vp.y * 0.95:
				continue
			if not best.has(g.kind) or dist < best[g.kind][1]:
				best[g.kind] = [s, dist]
	var lines: Array[String] = []
	for id in best:
		var k := kind(id)
		var first := not seen.has(id)
		seen[id] = int(seen.get(id, 0)) + 1
		if first:
			_thumb(id, img, best[id][0], best[id][1], vp)
			builder.add_money(k[7], "prize")
			if k[2]:
				progress.add(2.0)
			lines.append("%s تو دفترچه ثبت شد!  %s+ دلار" % [k[1], UiTheme.fa(k[7])])
		got.append(k[1])
	if lines.is_empty() and not got.is_empty():
		lines.append("عکس قشنگی از %s گرفتی" % "، ".join(got))
	if not prized and seen.size() == KINDS.size():
		prized = true
		builder.add_money(BOOK, "prize")
		progress.add(REP)
		lines.append("دفترچه‌ی حیوون‌ها کامل شد!  %s+ دلار" % UiTheme.fa(BOOK))
		Sfx.play("cheer")
	if not lines.is_empty():
		Sfx.play("coin")
	return "\n".join(lines)


## Keeps a small piece of the photo, round the animal, for its page in the book.
func _thumb(id: String, img: Image, at: Vector2, dist: float, vp: Vector2) -> void:
	var sx := img.get_width() / vp.x
	var sy := img.get_height() / vp.y
	var w := clampf(5200.0 / maxf(dist, 1.0), 220.0, 520.0) * sx
	var h := w * 0.75
	var r := Rect2i(int(clampf(at.x * sx - w * 0.5, 0, img.get_width() - w)), int(clampf(at.y * sy - h * 0.55, 0, img.get_height() - h)), int(w), int(h))
	var cut := img.get_region(r)
	cut.resize(240, 180, Image.INTERPOLATE_BILINEAR)
	DirAccess.make_dir_recursive_absolute(DIR)
	cut.save_png(DIR.path_join(id + ".png"))


# --- the board ------------------------------------------------------------------------------------

func _rebuild() -> void:
	if not _panel.visible:
		return
	_sum.text = "%s تا از %s تا حیوون رو عکس گرفتی. اولین عکس هر کدوم جایزه داره؛ همه‌شون که بشه %s دلار." % [UiTheme.fa(seen.size()), UiTheme.fa(KINDS.size()), UiTheme.fa(BOOK)]
	for c in _now.get_children():
		c.queue_free()
	for g in around():
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 16)
		var b := builder._button(Button.new(), "برو عکس بگیر", _go.bind(g), "camera")
		b.custom_minimum_size = Vector2(300, 70)
		row.add_child(b)
		row.add_child(UiTheme.label("الان %s %s دور و بر رنچه" % [UiTheme.fa(g.kids.size()) + " تا" if g.kids.size() > 1 else "یه", kind(g.kind)[1]], 26))
		_now.add_child(row)
	if around().is_empty():
		var l := UiTheme.label("الان حیوونی دور و بر رنچ نیست؛ گاهی سر می‌زنن، بعداً دوباره ببین.", 22, Color(0.32, 0.18, 0.08))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_now.add_child(l)
	for c in _grid.get_children():
		c.queue_free()
	for k in KINDS:
		_grid.add_child(_cell(k))
	UiTheme.fit(_panel)


func _cell(k: Array) -> PanelContainer:
	var box := PanelContainer.new()
	var have := seen.has(k[0])
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.88, 0.7, 0.55) if have else Color(0.3, 0.15, 0.04, 0.12)
	sb.border_color = Color(0.85, 0.6, 0.15) if k[2] else Color(0.3, 0.16, 0.05, 0.6)
	sb.set_border_width_all(3 if k[2] else 2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(6)
	box.add_theme_stylebox_override("panel", sb)
	box.custom_minimum_size = Vector2(266, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	box.add_child(v)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(0, 150)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var path := DIR.path_join(k[0] + ".png")
	if have and FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img:
			pic.texture = ImageTexture.create_from_image(img)
	if pic.texture == null:
		pic.texture = load("res://ui/icons/paw.png")
		pic.modulate = Color(1, 1, 1, 1.0 if have else 0.25)
	v.add_child(pic)
	var name := UiTheme.label((k[1] if have else "؟") + ("  ×%s" % UiTheme.fa(seen[k[0]]) if have and seen[k[0]] > 1 else ""), 22)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name)
	var hint := UiTheme.label(k[8] if not have else ("کمیاب!" if k[2] else ""), 16, Color(0.32, 0.18, 0.08))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.custom_minimum_size = Vector2(250, 0)
	if hint.text != "":
		v.add_child(hint)
	if not have:
		var p := UiTheme.label("جایزه‌ی عکس اول: %s دلار" % UiTheme.fa(k[7]), 16, Color(0.32, 0.18, 0.08))
		p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(p)
	return box


## Takes the camera over to the animals and opens photo mode.
func _go(g: Dictionary) -> void:
	toggle()
	var p: Vector3 = g.node.global_position
	rig.target = Vector3(p.x, 0, p.z)
	rig.dist = 26.0 if g.kind != "eagle" else 40.0
	if photo.is_valid():
		photo.call()


func to_save() -> Dictionary:
	return {seen = seen, prized = prized, first = _first}


func from_save(d: Dictionary) -> void:
	seen = d.get("seen", {})
	for k in seen:
		seen[k] = int(seen[k])
	prized = bool(d.get("prized", false))
	_first = bool(d.get("first", true))


# --- the animals, built from boxes (each faces +Z, feet at y = 0) ---------------------------------

func _mesh(id: String) -> Mesh:
	if not _meshes.has(id):
		match id:
			"rabbit": _meshes[id] = _rabbit()
			"deer": _meshes[id] = _deer()
			"fox": _meshes[id] = _fox()
			"jackal": _meshes[id] = _jackal()
			"eagle": _meshes[id] = _eagle()
			"bison": _meshes[id] = _bison()
			"elk": _meshes[id] = _elk()
			_: _meshes[id] = _wolf()
	return _meshes[id]


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _end(st: SurfaceTool) -> Mesh:
	st.generate_normals()
	return st.commit()


static func _legs(st: SurfaceTool, w: float, h: float, x: float, z: float, c: Color) -> void:
	for sx in [-x, x]:
		for sz in [-z, z]:
			Critters._part(st, Vector3(w, h, w), Vector3(sx, h * 0.5, sz), c)


static func _rabbit() -> Mesh:
	var st := _begin()
	var c := Color(0.56, 0.46, 0.36)
	Critters._part(st, Vector3(0.2, 0.18, 0.3), Vector3(0, 0.14, 0), c)
	Critters._part(st, Vector3(0.14, 0.14, 0.14), Vector3(0, 0.25, 0.16), c)
	for x in [-0.035, 0.035]:
		Critters._part(st, Vector3(0.035, 0.17, 0.03), Vector3(x, 0.39, 0.14), c, Vector3(-0.2, 0, x * 3.0))
	Critters._part(st, Vector3(0.08, 0.08, 0.06), Vector3(0, 0.18, -0.17), Color(0.95, 0.94, 0.9))
	Critters._part(st, Vector3(0.03, 0.03, 0.02), Vector3(0, 0.25, 0.235), Color(0.85, 0.55, 0.55))
	for x in [-0.07, 0.07]:
		Critters._part(st, Vector3(0.06, 0.06, 0.14), Vector3(x, 0.03, 0.06), c)
	return _end(st)


static func _deer() -> Mesh:
	var st := _begin()
	var c := Color(0.66, 0.46, 0.27)
	var belly := Color(0.9, 0.84, 0.72)
	Critters._part(st, Vector3(0.38, 0.42, 1.05), Vector3(0, 0.98, 0), c)
	Critters._part(st, Vector3(0.3, 0.1, 0.8), Vector3(0, 0.77, 0), belly)
	Critters._part(st, Vector3(0.17, 0.5, 0.17), Vector3(0, 1.32, 0.48), c, Vector3(0.45, 0, 0))
	Critters._part(st, Vector3(0.17, 0.19, 0.34), Vector3(0, 1.6, 0.66), c)
	Critters._part(st, Vector3(0.09, 0.08, 0.06), Vector3(0, 1.58, 0.84), Color(0.12, 0.1, 0.09))
	for e in [-1.0, 1.0]:
		Critters._part(st, Vector3(0.16, 0.05, 0.08), Vector3(0.13 * e, 1.72, 0.6), c, Vector3(0, 0, 0.5 * e))
	Critters._part(st, Vector3(0.12, 0.16, 0.06), Vector3(0, 1.06, -0.55), belly, Vector3(-0.4, 0, 0))
	_legs(st, 0.07, 0.78, 0.13, 0.4, c)
	return _end(st)


static func _fox() -> Mesh:
	var st := _begin()
	var c := Color(0.86, 0.42, 0.12)
	var white := Color(0.95, 0.93, 0.88)
	var black := Color(0.14, 0.1, 0.08)
	Critters._part(st, Vector3(0.22, 0.22, 0.56), Vector3(0, 0.36, 0), c)
	Critters._part(st, Vector3(0.2, 0.18, 0.2), Vector3(0, 0.47, 0.34), c)
	Critters._part(st, Vector3(0.1, 0.08, 0.14), Vector3(0, 0.43, 0.49), white)
	Critters._part(st, Vector3(0.04, 0.04, 0.03), Vector3(0, 0.45, 0.57), black)
	for x in [-0.06, 0.06]:
		Critters._part(st, Vector3(0.06, 0.1, 0.03), Vector3(x, 0.6, 0.32), black)
	Critters._part(st, Vector3(0.13, 0.13, 0.42), Vector3(0, 0.33, -0.44), c, Vector3(0.45, 0, 0))
	Critters._part(st, Vector3(0.1, 0.1, 0.1), Vector3(0, 0.23, -0.62), white, Vector3(0.45, 0, 0))
	_legs(st, 0.055, 0.26, 0.07, 0.2, black)
	return _end(st)


static func _jackal() -> Mesh:
	var st := _begin()
	var c := Color(0.62, 0.53, 0.4)
	var dark := Color(0.4, 0.33, 0.25)
	Critters._part(st, Vector3(0.26, 0.28, 0.66), Vector3(0, 0.5, 0), c)
	Critters._part(st, Vector3(0.18, 0.1, 0.5), Vector3(0, 0.66, -0.02), dark)
	Critters._part(st, Vector3(0.22, 0.2, 0.22), Vector3(0, 0.64, 0.4), c)
	Critters._part(st, Vector3(0.11, 0.09, 0.16), Vector3(0, 0.6, 0.57), c)
	Critters._part(st, Vector3(0.04, 0.04, 0.03), Vector3(0, 0.62, 0.65), Color(0.1, 0.08, 0.07))
	for x in [-0.065, 0.065]:
		Critters._part(st, Vector3(0.06, 0.12, 0.03), Vector3(x, 0.8, 0.38), dark)
	Critters._part(st, Vector3(0.1, 0.1, 0.34), Vector3(0, 0.45, -0.46), dark, Vector3(0.7, 0, 0))
	_legs(st, 0.06, 0.38, 0.08, 0.24, c)
	return _end(st)


static func _eagle() -> Mesh:
	var st := _begin()
	var c := Color(0.32, 0.22, 0.14)
	var white := Color(0.96, 0.95, 0.92)
	Critters._part(st, Vector3(0.24, 0.2, 0.6), Vector3(0, 0, 0), c)
	Critters._part(st, Vector3(0.18, 0.18, 0.2), Vector3(0, 0.04, 0.36), white)
	Critters._part(st, Vector3(0.06, 0.06, 0.1), Vector3(0, 0.0, 0.5), Color(0.95, 0.72, 0.15))
	Critters._part(st, Vector3(0.3, 0.04, 0.22), Vector3(0, 0, -0.4), white)
	for s in [-1.0, 1.0]:
		Critters._part(st, Vector3(0.9, 0.04, 0.42), Vector3(0.52 * s, 0.03, 0.02), c, Vector3(0, 0, 0.08 * s))
		Critters._part(st, Vector3(0.22, 0.03, 0.3), Vector3(1.05 * s, 0.06, -0.04), Color(0.22, 0.15, 0.1))
	return _end(st)


static func _bison() -> Mesh:
	var st := _begin()
	var c := Color(0.36, 0.24, 0.14)
	var shag := Color(0.24, 0.16, 0.1)
	var horn := Color(0.15, 0.13, 0.12)
	Critters._part(st, Vector3(0.95, 1.0, 1.9), Vector3(0, 1.15, -0.1), c)
	Critters._part(st, Vector3(1.15, 1.3, 0.8), Vector3(0, 1.35, 0.55), shag)
	Critters._part(st, Vector3(0.85, 0.5, 0.8), Vector3(0, 2.05, 0.45), shag)
	Critters._part(st, Vector3(0.6, 0.62, 0.55), Vector3(0, 1.0, 1.15), shag, Vector3(0.3, 0, 0))
	Critters._part(st, Vector3(0.3, 0.4, 0.2), Vector3(0, 0.62, 1.15), shag)
	for s in [-1.0, 1.0]:
		Critters._part(st, Vector3(0.2, 0.08, 0.08), Vector3(0.36 * s, 1.32, 1.12), horn, Vector3(0, 0, -0.6 * s))
	Critters._part(st, Vector3(0.06, 0.4, 0.06), Vector3(0, 1.2, -1.07), c, Vector3(-0.3, 0, 0))
	_legs(st, 0.18, 0.7, 0.3, 0.65, shag)
	return _end(st)


static func _elk() -> Mesh:
	var st := _begin()
	var c := Color(0.52, 0.36, 0.22)
	var neck := Color(0.32, 0.22, 0.14)
	var pale := Color(0.85, 0.76, 0.6)
	var bone := Color(0.86, 0.8, 0.68)
	Critters._part(st, Vector3(0.6, 0.65, 1.6), Vector3(0, 1.45, 0), c)
	Critters._part(st, Vector3(0.5, 0.5, 0.3), Vector3(0, 1.5, -0.72), pale)
	Critters._part(st, Vector3(0.3, 0.75, 0.3), Vector3(0, 1.95, 0.75), neck, Vector3(0.5, 0, 0))
	Critters._part(st, Vector3(0.26, 0.28, 0.52), Vector3(0, 2.32, 1.02), neck)
	Critters._part(st, Vector3(0.12, 0.1, 0.08), Vector3(0, 2.28, 1.3), Color(0.12, 0.1, 0.09))
	for s in [-1.0, 1.0]:  # big branching antlers
		Critters._part(st, Vector3(0.06, 0.9, 0.06), Vector3(0.3 * s, 2.85, 0.82), bone, Vector3(-0.35, 0, -0.55 * s))
		Critters._part(st, Vector3(0.05, 0.7, 0.05), Vector3(0.62 * s, 3.3, 0.62), bone, Vector3(-0.5, 0, -0.25 * s))
		for i in 3:
			var y := 2.85 + i * 0.28
			Critters._part(st, Vector3(0.04, 0.34, 0.04), Vector3((0.36 + i * 0.12) * s, y + 0.1, 0.95 - i * 0.1), bone, Vector3(0.7, 0, -0.2 * s))
	_legs(st, 0.11, 1.12, 0.2, 0.58, neck)
	return _end(st)


static func _wolf() -> Mesh:
	var st := _begin()
	var c := Color(0.93, 0.94, 0.96)
	var grey := Color(0.78, 0.8, 0.84)
	Critters._part(st, Vector3(0.34, 0.38, 0.95), Vector3(0, 0.68, 0), c)
	Critters._part(st, Vector3(0.4, 0.44, 0.34), Vector3(0, 0.74, 0.34), c)
	Critters._part(st, Vector3(0.28, 0.28, 0.3), Vector3(0, 0.9, 0.6), c)
	Critters._part(st, Vector3(0.15, 0.13, 0.2), Vector3(0, 0.84, 0.82), grey)
	Critters._part(st, Vector3(0.06, 0.05, 0.04), Vector3(0, 0.87, 0.93), Color(0.1, 0.09, 0.09))
	for x in [-0.08, 0.08]:
		Critters._part(st, Vector3(0.07, 0.14, 0.04), Vector3(x, 1.09, 0.56), grey)
		Critters._part(st, Vector3(0.04, 0.03, 0.02), Vector3(x * 0.8, 0.95, 0.755), Color(0.85, 0.7, 0.2))
	Critters._part(st, Vector3(0.14, 0.14, 0.52), Vector3(0, 0.6, -0.66), c, Vector3(0.6, 0, 0))
	_legs(st, 0.09, 0.5, 0.11, 0.33, grey)
	return _end(st)
