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


func _ready() -> void:
	layer = 3
	_rng.randomize()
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
		var mi := _make(id)
		mi.position = _spot(g) if id != "eagle" else Vector3(14, 20, 0)
		mi.rotation.y = _rng.randf() * TAU
		if id in ["bison", "deer", "sheep"]:
			mi.scale *= _rng.randf_range(0.88, 1.08)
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
			n.set_instance_shader_parameter("amp", 0.0)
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
		elif g.kind != "eagle":  # legs swing with the pace, a long stride for the big ones
			n.set_instance_shader_parameter("amp", 0.32 if walk < 2.0 else 0.45)
			n.set_instance_shader_parameter("phase", c.t * walk * 7.0 / maxf(0.6, n.scale.x * _stride(g.kind)))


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


# --- the animals (the baked models in Beasts) ------------------------------------------------------

## A jackal is the wolf, smaller and sandy; the white wolf is the wolf washed out to white.
func _make(id: String) -> MeshInstance3D:
	match id:
		"jackal":
			var j := Beasts.make("wolf", Color(1.05, 0.86, 0.6))
			j.scale = Vector3.ONE * 0.72
			return j
		"wolf":
			return Beasts.make("wolf", Color.WHITE, 1.75)
	return Beasts.make(id)


## Roughly a stride's length in metres, to keep the legs in time with the ground going by.
func _stride(id: String) -> float:
	return {"fox": 0.6, "jackal": 0.8, "wolf": 1.0, "deer": 1.1, "elk": 1.5, "bison": 1.6}.get(id, 1.0)
