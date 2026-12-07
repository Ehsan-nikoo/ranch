## A stall in the town market: rent it once, put your cheese, butter, milk, leather, eggs and wool
## on it, and it sells them a little dearer than the shops pay, one by one, every few real minutes,
## even while the game is closed. The takings wait in the till until you come and empty it. Bigger
## stalls hold more and sell quicker; the awning comes in a few colours.
class_name Stall
extends CanvasLayer

const RENT := 800
const UPGRADES := [1500, 3500]
const ROOM := [20, 40, 70]            # goods it holds, by level
const EVERY := [360.0, 270.0, 180.0]  # real seconds between sales, by level
const MARKUP := 1.25
const GOODS := ["cheese", "butter", "milk", "leather", "eggs", "wool"]
const NAMES := {cheese = "پنیر", butter = "کره", milk = "شیر", leather = "چرم", eggs = "تخم‌مرغ", wool = "پشم"}
const AWNINGS := [Color(0.75, 0.15, 0.12), Color(0.15, 0.4, 0.7), Color(0.2, 0.5, 0.25), Color(0.85, 0.6, 0.1), Color(0.5, 0.25, 0.55)]

var builder: Builder
var orders: Orders
var notify: Callable
var level := 0                # 0 = not rented
var stock := {}               # kind -> on the stall
var till := 0                 # dollars waiting
var sold := 0                 # goods sold, ever
var last := 0.0               # unix time sales were counted up to
var awning := 0
var _dim: ColorRect
var _panel: PanelContainer
var _body := VBoxContainer.new()
var _pic: Pic
var _mark: Label
var _t := 0.0
var _rng := RandomNumberGenerator.new()


## The stall drawn small at the top of its board: striped awning, a table with the goods on it.
class Pic extends Control:
	var stall: Stall

	func _draw() -> void:
		var w := size.x
		var c: Color = AWNINGS[stall.awning]
		var top := 6.0
		var x0 := w * 0.5 - 170.0
		for i in 8:
			var col := c if i % 2 == 0 else Color(0.96, 0.93, 0.85)
			draw_rect(Rect2(x0 + i * 42.5, top, 42.5, 34), col)
			draw_circle(Vector2(x0 + i * 42.5 + 21.25, top + 34), 21.25, col)
		for x in [x0 + 8, x0 + 332]:
			draw_rect(Rect2(x - 4, top + 30, 8, 92), Color(0.42, 0.26, 0.12))
		draw_rect(Rect2(x0 - 6, top + 92, 352, 14), Color(0.5, 0.32, 0.15))
		draw_rect(Rect2(x0 + 4, top + 106, 332, 18), Color(0.38, 0.23, 0.1))
		var n := 0
		for k in GOODS:
			n += int(stall.stock.get(k, 0))
		var room: int = ROOM[maxi(stall.level, 1) - 1]
		var shown := int(ceilf(16.0 * n / room))
		var cols := {cheese = Color(0.95, 0.8, 0.3), butter = Color(1.0, 0.93, 0.55), milk = Color(0.97, 0.97, 0.95), leather = Color(0.5, 0.3, 0.15), eggs = Color(0.95, 0.88, 0.75), wool = Color(0.92, 0.9, 0.84)}
		var i := 0
		for k in GOODS:
			var m := int(ceilf(16.0 * int(stall.stock.get(k, 0)) / room))
			for j in m:
				if i >= shown or i >= 16:
					break
				var p := Vector2(x0 + 22 + (i % 8) * 40, top + 84 - (i / 8) * 18)
				draw_rect(Rect2(p, Vector2(30, 16)), cols[k])
				draw_rect(Rect2(p, Vector2(30, 16)), Color(0.2, 0.12, 0.05, 0.5), false, 1.5)
				i += 1


func _ready() -> void:
	layer = 3
	_rng.randomize()
	var b := builder.bar_button("غرفه‌ی بازار", toggle, "stall")
	_mark = UiTheme.label("!", 30, Color.WHITE)
	var dot := StyleBoxFlat.new()
	dot.bg_color = Color(0.8, 0.12, 0.08)
	dot.set_corner_radius_all(18)
	dot.content_margin_left = 12
	dot.content_margin_right = 12
	_mark.add_theme_stylebox_override("normal", dot)
	_mark.position = Vector2(4, -4)
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.visible = false
	b.add_child(_mark)
	_dim = UiTheme.dim(toggle)
	_panel = UiTheme.board()
	add_child(_dim)
	add_child(_panel)
	_dim.visible = false
	_panel.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_panel.add_child(col)
	col.add_child(UiTheme.header("غرفه‌ی بازار شهر", builder._button(Button.new(), "بستن", toggle, "cancel")))
	_pic = Pic.new()
	_pic.stall = self
	_pic.custom_minimum_size = Vector2(0, 136)
	col.add_child(_pic)
	_body.add_theme_constant_override("separation", 10)
	col.add_child(_body)
	if last <= 0.0:
		last = Orders.now()
	_count()


func room() -> int:
	return ROOM[maxi(level, 1) - 1]


func on_stall() -> int:
	var n := 0
	for k in GOODS:
		n += int(stock.get(k, 0))
	return n


static func price(kind: String) -> int:
	return int(roundf(Orders.ITEMS[kind][2] * MARKUP))


## Counts up the sales since `last`: one item every EVERY seconds while there's anything on it.
func _count() -> void:
	var t := Orders.now()
	if level <= 0 or on_stall() <= 0:
		last = t
		return
	var every: float = EVERY[level - 1]
	var n := int((t - last) / every)
	if n <= 0:
		return
	last += n * every
	for i in n:
		var left := on_stall()
		if left <= 0:
			last = t
			break
		var r := _rng.randi() % left
		for k in GOODS:
			r -= int(stock.get(k, 0))
			if r < 0:
				stock[k] = int(stock[k]) - 1
				till += price(k)
				sold += 1
				break
	if _mark:
		_mark.visible = till > 0 and on_stall() == 0


func put(kind: String, n: int) -> void:
	n = mini(n, mini(orders.have(kind), room() - on_stall()))
	if n <= 0:
		return
	_count()
	if on_stall() == 0:
		last = Orders.now()
	orders._take(kind, n)
	stock[kind] = int(stock.get(kind, 0)) + n
	Sfx.play("click")
	_rebuild()


func take_till() -> void:
	_count()
	if till <= 0:
		return
	builder.add_money(till, "stall")
	Sfx.play("coin")
	notify.call("دخل غرفه رو برداشتی:  %s+ دلار" % UiTheme.fa(till))
	till = 0
	_mark.visible = false
	_rebuild()


func rent() -> void:
	var cost: int = RENT if level == 0 else UPGRADES[level - 1]
	if builder.money < cost or level >= ROOM.size():
		return
	builder.add_money(-cost, "build")
	_count()
	level += 1
	last = Orders.now()
	Sfx.play("coin")
	notify.call("غرفه‌ی بازار مال توئه! جنس‌هات رو بذار روش تا بفروشه" if level == 1 else "غرفه بزرگ‌تر شد: جای بیشتر و فروش تندتر")
	_rebuild()


func paint() -> void:
	awning = (awning + 1) % AWNINGS.size()
	_pic.queue_redraw()


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 5.0
	var before := till
	_count()
	if till != before:
		_rebuild()


func is_open() -> bool:
	return _panel.visible


func toggle() -> void:
	_panel.visible = not _panel.visible
	_dim.visible = _panel.visible
	_count()
	_rebuild()


func _rebuild() -> void:
	_pic.queue_redraw()
	if not _panel.visible:
		return
	for c in _body.get_children():
		c.queue_free()
	if level == 0:
		_line("یه غرفه تو بازار شهر اجاره کن و پنیر و کره و شیر و چرم و تخم‌مرغ و پشمت رو روش بذار. یه کم گرون‌تر از مغازه‌ها می‌فروشه، حتی وقتی بازی بسته‌ست.", 25)
		var b := builder._button(Button.new(), "غرفه رو اجاره کن  %s دلار" % UiTheme.fa(RENT), rent, "stall")
		b.disabled = builder.money < RENT
		_center(b)
		return
	_line("رو غرفه: %s از %s تا جنس. هر %s یکی فروش می‌ره (۲۵ درصد گرون‌تر از مغازه)." % [UiTheme.fa(on_stall()), UiTheme.fa(room()), Orders.span(EVERY[level - 1])], 24)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.layout_direction = Control.LAYOUT_DIRECTION_RTL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	var free := room() - on_stall()
	for k in GOODS:
		var have := orders.have(k)
		var on := int(stock.get(k, 0))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var l := UiTheme.label("%s\nرو غرفه %s، تو رنچ %s" % [NAMES[k] + "  (%s دلار)" % UiTheme.fa(price(k)), UiTheme.fa(on), UiTheme.fa(have)], 19)
		l.custom_minimum_size.x = 200
		row.add_child(l)
		var put5 := builder._button(Button.new(), "+۵", put.bind(k, 5), Orders.ITEMS[k][1])
		put5.custom_minimum_size = Vector2(130, 64)
		put5.disabled = have <= 0 or free <= 0
		row.add_child(put5)
		grid.add_child(row)
	var gc := CenterContainer.new()
	gc.add_child(grid)
	_body.add_child(gc)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 12)
	var tb := builder._button(Button.new(), "دخل غرفه رو بردار  %s+ دلار" % UiTheme.fa(till), take_till, "coins")
	tb.disabled = till <= 0
	bar.add_child(tb)
	if level < ROOM.size():
		var up := builder._button(Button.new(), "بزرگش کن  %s دلار" % UiTheme.fa(UPGRADES[level - 1]), rent, "star")
		up.disabled = builder.money < UPGRADES[level - 1]
		bar.add_child(up)
	bar.add_child(builder._button(Button.new(), "رنگ سایبون", paint, "brush"))
	_body.add_child(bar)
	if sold > 0:
		_line("تا حالا %s تا جنس از غرفه‌ت فروش رفته." % UiTheme.fa(sold), 20, Color(0.32, 0.18, 0.08))
	UiTheme.fit(_panel)


func _center(c: Control) -> void:
	var cc := CenterContainer.new()
	cc.add_child(c)
	_body.add_child(cc)


func _line(text: String, size: int, col := Color.TRANSPARENT) -> void:
	var l := UiTheme.label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(1080, 0)
	_body.add_child(l)


## For phone notices: when the stall will have sold out.
func coming() -> Array:
	if level <= 0 or on_stall() <= 0:
		return []
	var at: float = last + EVERY[level - 1] * on_stall() - Orders.now()
	return [[int(maxf(60.0, at)), "رنچ", "غرفه‌ت تو بازار هرچی داشت فروخت! بیا دخلش رو بردار و دوباره پرش کن"]]


func to_save() -> Dictionary:
	_count()
	return {level = level, stock = stock, till = till, sold = sold, last = last, awning = awning}


func from_save(d: Dictionary) -> void:
	level = int(d.get("level", 0))
	stock = {}
	var s: Dictionary = d.get("stock", {})
	for k in s:
		stock[k] = int(s[k])
	till = int(d.get("till", 0))
	sold = int(d.get("sold", 0))
	last = float(d.get("last", 0.0))
	awning = int(d.get("awning", 0)) % AWNINGS.size()
