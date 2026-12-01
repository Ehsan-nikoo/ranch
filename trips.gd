## Trips: send one of your hands off the ranch for a few real hours. To the big city with your fat
## cattle (they sell dearer there), into the northern hills to see what turns up (money, a horse, a
## calf with rare looks), or to the far ranches for a good breeding cow of another breed. A hand away
## doesn't look after the herd. The trip goes on with the game closed, and the phone says when
## they're back (see Away); what they bring is shown on a board when you're next on the ranch.
## Board on «مدیریت رنچ» → «سفر کارگرها».
class_name Trips
extends CanvasLayer

# where: name, real hours, cost, what it's for
const DEST := [
	{name = "بازار شهر بزرگ", hours = 2.0, cost = 0, icon = "market",
		about = "گاوهای چاقت رو (تا ۶ تا) می‌بره شهر بزرگ و ۳۰ درصد گرون‌تر از اینجا می‌فروشه."},
	{name = "تپه‌های شمالی", hours = 4.0, cost = 150, icon = "trip",
		about = "تو تپه‌ها می‌گرده و یه چیزی پیدا می‌کنه: پول، یه اسب، یا یه گوساله با قیافه‌ی کمیاب."},
	{name = "رنچ‌های دوردست", hours = 8.0, cost = 400, icon = "cow",
		about = "یه گاو مادر خوب از یه نژاد دیگه میاره (گاهی کمیاب) و یه کم هم سود."},
]
const CITY := 1.3            # the big city pays this much over today's price
const CITY_MAX := 6
const CITY_MIN := 2

var builder: Builder
var herd: Herd
var market: Market
var workers: Workers
var horses: Horses
var notify: Callable
var can_pop := func(): return true
var list: Array = []         # {who, dest, back (unix), kg, per_kg, n}
var back_home: Array = []    # [who, text] waiting to be shown
var _panel: PanelContainer
var _dim: ColorRect
var _top := UiTheme.label("", 23, Color(0.32, 0.18, 0.08))
var _dests := HBoxContainer.new()
var _going := VBoxContainer.new()
var _home: PanelContainer
var _home_dim: ColorRect
var _home_text := UiTheme.label("", 26)
var _home_title: Label
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 3
	_rng.randomize()
	builder.bar_button("سفر کارگرها", toggle, "trip")
	_dim = UiTheme.dim(toggle)
	_panel = UiTheme.board()
	add_child(_dim)
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_panel.add_child(col)
	col.add_child(UiTheme.header("سفر کارگرها", builder._button(Button.new(), "بستن", toggle, "cancel")))
	_top.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_top.custom_minimum_size = Vector2(1100, 0)
	col.add_child(_top)
	_dests.add_theme_constant_override("separation", 14)
	_dests.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(_dests)
	_going.add_theme_constant_override("separation", 4)
	col.add_child(_going)
	# the board that says who's back and what they brought
	_home_dim = UiTheme.dim(_next_home)
	_home = UiTheme.board()
	add_child(_home_dim)
	add_child(_home)
	var hc := VBoxContainer.new()
	hc.add_theme_constant_override("separation", 16)
	_home.add_child(hc)
	var ok := builder._button(Button.new(), "عالیه!", _next_home, "gift")
	var head := UiTheme.header("", ok)
	_home_title = head.get_child(2)
	hc.add_child(head)
	_home_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_home_text.custom_minimum_size = Vector2(900, 0)
	hc.add_child(_home_text)
	workers.changed.connect(_rebuild)


func is_open() -> bool:
	return _panel.visible or _home.visible


func toggle() -> void:
	_panel.visible = not _panel.visible
	_dim.visible = _panel.visible
	_rebuild()


## Hands at home, free to go.
func free_hands() -> Array:
	return workers.hired.filter(func(w): return not w.get("away", false))


func _ready_cows() -> int:
	return mini(herd.sale_lot(CITY_MAX, Herd.READY_KG).size(), CITY_MAX)


func can_go(i: int) -> String:
	if free_hands().is_empty():
		return "همه‌ی کارگرها سفرن" if not workers.hired.is_empty() else "اول یه کارگر بیار"
	if builder.money < DEST[i].cost:
		return "پولت کمه"
	if i == 0 and _ready_cows() < CITY_MIN:
		return "دست کم %s تا گاو چاق لازمه" % UiTheme.fa(CITY_MIN)
	return ""


func send(i: int) -> void:
	if can_go(i) != "":
		return
	var hands := free_hands()
	# the one whose skill the ranch misses least: a farmhand before a herder
	hands.sort_custom(func(a, b): return [3, 2, 1, 0][a.skill] < [3, 2, 1, 0][b.skill])
	var w: Dictionary = hands[0]
	w.away = true
	var t := {who = w.name, dest = i, back = Orders.now() + DEST[i].hours * 3600.0, kg = 0.0, per_kg = 0.0, n = 0}
	if DEST[i].cost > 0:
		builder.add_money(-DEST[i].cost, "trips")
	if i == 0:
		t.n = _ready_cows()
		t.kg = herd.sell(t.n, Herd.READY_KG)
		t.per_kg = market.sale_price() * CITY
		market.changed.emit()
	list.append(t)
	Sfx.play("gallop")
	notify.call("%s راه افتاد سمت %s؛ %s دیگه برمی‌گرده" % [w.name, DEST[i].name, Orders.span(t.back - Orders.now())])
	workers.changed.emit()
	_rebuild()


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = 1.0
		tick()


func tick() -> void:
	var t := Orders.now()
	for trip in list.filter(func(x): return x.back <= t):
		list.erase(trip)
		_return(trip)
	if not back_home.is_empty() and not _home.visible and can_pop.call():
		_show_home()
	if _panel.visible:
		_times()


func _return(trip: Dictionary) -> void:
	for w in workers.hired:
		if w.name == trip.who:
			w.erase("away")
	workers.changed.emit()
	var d: Dictionary = DEST[trip.dest]
	var text := ""
	match int(trip.dest):
		0:
			var cash := int(trip.kg * trip.per_kg)
			builder.add_money(cash, "sale")
			market.sold.emit(cash, false)
			text = "%s تا گاو رو تو شهر بزرگ فروخت و %s دلار آورد." % [UiTheme.fa(trip.n), UiTheme.fa(cash)]
		1:
			text = _hills()
		2:
			text = _far()
	back_home.append([trip.who, d.name, text])
	Sfx.play("coin")
	notify.call("%s از %s برگشت!" % [trip.who, d.name])


func _spot() -> Vector3:
	return herd.free_spot(Vector3(22, 0, 18), 9.0)


## A cow with something rare: very long horns or very big.
func _rare(c: Dictionary) -> void:
	if _rng.randf() < 0.5:
		c.horn = _rng.randf_range(2.15, Herd.HORN_MAX)
	else:
		c.size = _rng.randf_range(1.13, Herd.SIZE_MAX)


func _hills() -> String:
	var r := _rng.randf()
	if r < 0.25 and horses.list.size() < horses.room():
		var coat: int = Horses.RARE[_rng.randi() % Horses.RARE.size()] if _rng.randf() < 0.2 else -1
		var h := horses._add(_rng.randf() < 0.5, _rng.randi_range(2, 3), Horses.ADULT + 1.0, coat)
		return "یه اسب بی‌صاحب پیدا کرد و آوردش: %s، %s، %s%s" % [h.name, Horses.COAT_NAMES[h.coat], Horses.stars_text(h.stars), "؛ رنگش کمیابه!" if h.coat in Horses.RARE else ""]
	if r < 0.55:
		var c := herd.add_cow(_spot(), 170.0, Herd.FEEDER, -1, _rng.randi() % Herd.BUY_BREEDS)
		if c.is_empty():
			return _cash(300, 600, "یه گوساله پیدا کرد ولی تو گله جا نبود؛ فروختش:")
		_rare(c)
		return "یه گوساله‌ی گمشده پیدا کرد و آوردش: «%s»، %s ★ کمیاب" % [c.name, Herd.looks(c)]
	return _cash(300, 700, "یه کیسه‌ی قدیمی پر از سکه زیر یه سنگ پیدا کرد:")


func _far() -> String:
	var breed := 3 if _rng.randf() < 0.15 else _rng.randi() % Herd.BUY_BREEDS
	var c := herd.add_cow(_spot(), 430.0, Herd.BREEDER, 1, breed)
	var extra := _cash(200, 500, "")
	if c.is_empty():
		return "گاو جا نشد؛ " + extra
	if _rng.randf() < 0.5:
		_rare(c)
	return "یه گاو مادر از نژاد %s آورد: «%s»، %s%s.\nسود معامله‌هاش: %s" % [Herd.BREEDS[breed].name, c.name, Herd.looks(c), " ★ کمیاب" if Herd.special(c) else "", extra]


func _cash(lo: int, hi: int, what: String) -> String:
	var cash := _rng.randi_range(lo / 10, hi / 10) * 10
	builder.add_money(cash, "prize")
	return ("%s %s دلار" % [what, UiTheme.fa(cash)]).strip_edges()


func _show_home() -> void:
	var b: Array = back_home[0]
	_home_title.text = "%s از %s برگشت" % [b[0], b[1]]
	_home_text.text = b[2]
	_home.visible = true
	_home_dim.visible = true
	UiTheme.fit(_home)


func _next_home() -> void:
	if not back_home.is_empty():
		back_home.pop_front()
	_home.visible = false
	_home_dim.visible = false
	if not back_home.is_empty():
		_show_home()


## For the phone, while the game is closed: when each hand is back.
func coming() -> Array:
	return list.map(func(t): return [int(maxf(60.0, t.back - Orders.now())), "رنچ", "%s از %s برگشت! بیا ببین چی آورده" % [t.who, DEST[t.dest].name]])


var _left: Array = []


func _times() -> void:
	for pair in _left:
		if is_instance_valid(pair[0]):
			pair[0].text = "%s رفته %s؛ %s دیگه برمی‌گرده" % [pair[1].who, DEST[pair[1].dest].name, Orders.span(pair[1].back - Orders.now())]


func _rebuild() -> void:
	if not _panel.visible:
		return
	_top.text = "یکی از کارگرهات رو چند ساعت بفرست سفر. تا برگرده حواسش به گله نیست، ولی دست پر برمی‌گرده. سفر با بازی بسته هم جلو می‌ره. کارگرهایی که الان می‌تونن برن: %s" % UiTheme.fa(free_hands().size())
	for c in _dests.get_children():
		c.queue_free()
	for c in _going.get_children():
		c.queue_free()
	_left.clear()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.3, 0.15, 0.04, 0.16)
	box.border_color = Color(0.3, 0.16, 0.05, 0.55)
	box.set_border_width_all(2)
	box.set_corner_radius_all(10)
	box.set_content_margin_all(10)
	var order := range(DEST.size())
	order.reverse()  # the first one on the right
	for i in order:
		var d: Dictionary = DEST[i]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", box)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		card.add_child(v)
		var ic := TextureRect.new()
		ic.texture = load("res://ui/icons/%s.png" % d.icon)
		ic.custom_minimum_size = Vector2(330, 80)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		v.add_child(ic)
		v.add_child(UiTheme.label(d.name, 28))
		v.add_child(UiTheme.label("%s ساعت%s" % [UiTheme.fa(int(d.hours)), "، خرج راه %s دلار" % UiTheme.fa(d.cost) if d.cost > 0 else ""], 21, Color(0.32, 0.18, 0.08)))
		var about := UiTheme.label(d.about, 20)
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.custom_minimum_size = Vector2(330, 128)
		v.add_child(about)
		var why := can_go(i)
		var b := builder._button(Button.new(), "بفرست" if why == "" else why, send.bind(i), "trip")
		b.disabled = why != ""
		b.custom_minimum_size = Vector2(330, 80)
		b.add_theme_font_size_override("font_size", UiTheme.px(23))
		v.add_child(b)
		_dests.add_child(card)
	for t in list:
		var l := UiTheme.label("", 23)
		_going.add_child(l)
		_left.append([l, t])
	_times()
	UiTheme.fit(_panel)


func to_save() -> Dictionary:
	return {list = list, back_home = back_home}


func from_save(d: Dictionary) -> void:
	list = d.get("list", []).map(func(t):
		t.dest = int(t.dest)
		t.n = int(t.n)
		return t)
	back_home = d.get("back_home", [])
