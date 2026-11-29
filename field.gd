## A field of your own: plough it, sow alfalfa or barley, and when it's grown cut it. Alfalfa comes in
## as hay bales for the winter, barley is sold by the sack. Crops grow in spring and summer, slowly in
## autumn and not at all under the snow. Rows of plants come up out of the furrows as they grow.
## Bigger levels: a bigger field and a bigger harvest.
class_name Field
extends Building

enum { BARE, PLOWING, PLOWED, GROWING, RIPE }
const HX := 7.0
const HZ := 5.0
const PLOW_HOURS := 1.0      # game hours to plough it
const GROW_HOURS := 40.0     # spring days to grow from seed to harvest
const SEASON_GROW := [1.2, 1.0, 0.6, 0.0]
# crop: name, seed price, what the harvest gives at level 1, leaf colour young, ripe
const CROPS := [
	{name = "یونجه", seed = 60, bales = 20, young = Color(0.24, 0.42, 0.12), ripe = Color(0.32, 0.5, 0.16)},
	{name = "جو", seed = 120, sacks = 30, young = Color(0.3, 0.46, 0.15), ripe = Color(0.78, 0.62, 0.28)},
]
const SACK := 16             # barley, dollars a sack
const SPARE_BALE := 12       # alfalfa the barns can't hold goes to town at this price a bale

static var herd: Herd
static var builder: Builder
static var day: DayCycle
static var notify: Callable

var state := BARE
var crop := 0
var grow := 0.0              # 0..1 while growing; plough progress 0..1 while ploughing
var _last := -1.0            # game hours (day * 24 + hour) at the last update
var _plants: MultiMeshInstance3D
var _rows: Node3D
var _plant_mat := StandardMaterial3D.new()
var _shown := -1.0


func upgrades() -> Array:
	return [1500, 3000]


func upgrade_text() -> String:
	return "زمین بزرگ‌تر و محصول بیشتر"


func _foot() -> Rect2:
	return Rect2(-HX - 0.5, -HZ - 0.5, HX * 2 + 1.0, HZ * 2 + 1.0)


## How much more a bigger field gives.
func yield_mul() -> float:
	return 1.0 + 0.6 * (level - 1)


func extra() -> Array:
	return [state, crop, grow]


func load_extra(v: Variant) -> void:
	if v is Array and v.size() >= 3:
		state = int(v[0])
		crop = int(v[1])
		grow = float(v[2])


func _ready() -> void:
	_box(Vector3(HX * 2 + 0.4, 0.06, HZ * 2 + 0.4), Vector3(0, 0.03, 0), _mud())
	# a low rail fence round it with an opening at the front
	_pen(Vector3.ZERO, HX + 0.3, HZ + 0.3, wood, 3.0, 0.9)
	MeshMerge.boxes(self)
	_rows = Node3D.new()
	add_child(_rows)
	_plant_mat.roughness = 0.9
	_plant_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_plants = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tuft()
	var spots := _spots()
	mm.instance_count = spots.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in spots.size():
		var b := Basis(Vector3.UP, rng.randf() * TAU)
		mm.set_instance_transform(i, Transform3D(b, spots[i]))
	_plants.multimesh = mm
	_plants.material_override = _plant_mat
	_plants.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_plants)
	_show(true)


## Where the plants stand: along the furrows.
func _spots() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var z := -HZ + 0.6
	while z <= HZ - 0.5:
		var x := -HX + 0.4
		while x <= HX - 0.4:
			out.append(Vector3(x, 0.1, z))
			x += 0.55
		z += 0.9
	return out


## One plant: a few leaves fanned out from the ground, 1 m tall before scaling.
func _tuft() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 4:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 1.0, 0.02)
		var a := k * PI / 4.0
		var lean := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.25)
		st.append_from(bm, 0, Transform3D(lean, lean * Vector3(0, 0.5, 0)))
	st.generate_normals()
	return st.commit()


func _process(_delta: float) -> void:
	if day == null or not works():
		return
	var now := day.day * 24.0 + day.hour
	if _last < 0.0:
		_last = now
	var hours := clampf(now - _last, 0.0, 24.0 * 30.0)
	_last = now
	if hours <= 0.0:
		return
	if state == PLOWING:
		grow += hours / PLOW_HOURS
		if grow >= 1.0:
			grow = 0.0
			state = PLOWED
	elif state == GROWING:
		grow += hours / GROW_HOURS * SEASON_GROW[day.season()]
		if grow >= 1.0:
			grow = 1.0
			state = RIPE
			if notify.is_valid():
				notify.call("%s مزرعه رسیده؛ برو درو کن" % CROPS[crop].name)
	_show()


## The furrows, the plants and their colour for the state the field is in.
func _show(force := false) -> void:
	var key := state * 10.0 + snappedf(grow, 0.02)
	if key == _shown and not force:
		return
	_shown = key
	var furrows := 0.0
	if state == PLOWING:
		furrows = grow
	elif state in [PLOWED, GROWING, RIPE]:
		furrows = 1.0
	_furrows(furrows)
	var h := 0.0
	var c: Dictionary = CROPS[crop]
	if state == GROWING:
		h = lerpf(0.08, 0.75, grow)
	elif state == RIPE:
		h = 0.85
	elif state == BARE:
		h = 0.12  # stubble left from the last harvest
	_plants.visible = h > 0.0
	_plants.scale = Vector3(1.0, h, 1.0)
	_plant_mat.albedo_color = Color(0.62, 0.55, 0.36) if state == BARE else c.young.lerp(c.ripe, grow if state == GROWING else 1.0)


func _furrows(k: float) -> void:
	var rows := int(ceilf((HZ * 2 - 1.1) / 0.9))
	var want := int(roundf(rows * k))
	if _rows.get_child_count() == want:
		return
	for c in _rows.get_children():
		c.free()
	var dark := _plain(Color(0.25, 0.17, 0.1), 1.0)
	for i in want:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(HX * 2 - 0.4, 0.14, 0.42)
		mi.mesh = bm
		mi.material_override = dark
		mi.position = Vector3(0, 0.08, -HZ + 0.6 + i * 0.9)
		_rows.add_child(mi)


# ---------- what you can do on its board (BuildingUI) ----------

func plow() -> void:
	if state == BARE:
		state = PLOWING
		grow = 0.0
		Sfx.at("saw", global_position, -6.0)
		_show()


func can_sow() -> bool:
	return state == PLOWED and day.season() != DayCycle.WINTER


func sow(which: int) -> void:
	if not can_sow() or builder.money < CROPS[which].seed:
		return
	builder.add_money(-CROPS[which].seed, "farm")
	crop = which
	state = GROWING
	grow = 0.0
	_show()


## Cuts the crop: alfalfa into the barns (what won't fit is sold), barley sold by the sack.
func harvest() -> String:
	if state != RIPE:
		return ""
	var msg := ""
	if crop == 0:
		var bales := int(CROPS[0].bales * yield_mul())
		var room := int(maxf(0.0, herd.hay_cap - herd.hay))
		var kept := mini(bales, room)
		herd.hay += kept
		var spare := bales - kept
		if spare > 0:
			builder.add_money(spare * SPARE_BALE, "farm")
		msg = "%s بسته یونجه درو کردی" % UiTheme.fa(bales) + (" و %s تا که تو انبار جا نشد رو فروختی: %s+ دلار" % [UiTheme.fa(spare), UiTheme.fa(spare * SPARE_BALE)] if spare > 0 else "؛ رفت تو انبار")
	else:
		var sacks := int(CROPS[1].sacks * yield_mul())
		builder.add_money(sacks * SACK, "farm")
		msg = "%s کیسه جو درو کردی و فروختی:  %s+ دلار" % [UiTheme.fa(sacks), UiTheme.fa(sacks * SACK)]
	Sfx.play("coin")
	state = BARE
	grow = 0.0
	_show()
	return msg


## A line for its board.
func status() -> String:
	match state:
		BARE:
			return "زمین خالیه؛ اول شخمش بزن."
		PLOWING:
			return "داره شخم می‌خوره: %s درصد." % UiTheme.fa(int(grow * 100))
		PLOWED:
			if day.season() == DayCycle.WINTER:
				return "شخم خورده، ولی زمستون نمی‌شه چیزی کاشت. بهار بکار."
			return "شخم خورده و آماده‌ی کاشته. یونجه برای زمستون گاوها، جو برای فروش."
		GROWING:
			var left := (1.0 - grow) * GROW_HOURS / maxf(SEASON_GROW[day.season()], 0.01)
			var when := "زمستونه و رشد نمی‌کنه؛ بهار دوباره رشد می‌کنه." if day.season() == DayCycle.WINTER else "حدود %s ساعت دیگه می‌رسه." % UiTheme.fa(ceili(left))
			return "%s داره رشد می‌کنه: %s درصد. %s" % [CROPS[crop].name, UiTheme.fa(int(grow * 100)), when]
		RIPE:
			return "%s رسیده! درو کن." % CROPS[crop].name
	return ""
