## Orders from town: every few real hours one of the townspeople (or the train, once there's a
## station) sends an order for things the ranch makes: cheese, butter, milk, leather, hay bales or
## fat cattle. Each order stands for about a day of real time and pays well over the town price,
## and a friend's order done brings their friendship on. New orders come with the game closed too,
## and the phone says so (see Away). Board on «مدیریت رنچ» → «سفارش‌ها».
class_name Orders
extends CanvasLayer

signal delivered

const OPEN := 3                # orders on the board at most
const GAP := 3.0 * 3600.0      # real seconds between new orders, about
const FIRST := 8.0 * 60.0      # the first one comes soon after the ranch has cattle
const LIFE := 26.0 * 3600.0    # real seconds an order stands
const PAY := 1.5               # over the town price; the train pays more
const TRAIN_PAY := 1.8
const HEART := 0.5
const REP := 2.0
# kind: name with a count, icon, town price of one (cattle: by today's price)
const ITEMS := {
	cheese = ["%s تا پنیر", "cheese", 85],
	butter = ["%s تا کره", "butter", 50],
	milk = ["%s قوطی شیر", "milk", 12],
	leather = ["%s تا چرم", "leather", 75],
	hay = ["%s بسته یونجه", "hay", 25],
	cow = ["%s تا گاو چاق", "cow", 0],
	eggs = ["%s تا تخم‌مرغ", "egg", 6],
	wool = ["%s بسته پشم", "sheep", 30],
}
const AMOUNT := {cheese = [1, 3], butter = [1, 3], milk = [4, 10], leather = [1, 4], hay = [10, 30], cow = [1, 3], eggs = [6, 18], wool = [2, 6]}
# who orders what
const WANTS := {
	bill = ["cheese", "cow", "butter", "eggs"], henry = ["cow", "leather", "cheese", "hay", "wool", "eggs"], rose = ["milk", "butter", "cheese", "eggs"],
	elsie = ["milk", "cheese", "butter", "eggs", "wool"], sam = ["hay", "leather", "wool"], tom = ["leather", "hay", "cow", "wool"],
	train = ["cheese", "butter", "leather", "cow", "wool"],
}
const WHY := {
	bill = "برای غذای زندونی‌ها و نگهبان‌ها", henry = "برای مغازه‌ش؛ مشتری‌ها منتظرن", rose = "برای حیوون‌های مریض و کره‌اسب‌های تازه",
	elsie = "برای ناهار بچه‌های مدرسه", sam = "برای اسب‌هاش و زین و یراق تازه", tom = "برای کوره و پیش‌بند و دم آهنگری",
	train = "قطار شهر بزرگ بار می‌خواد؛ پولش هم بیشتره",
}

var builder: Builder
var herd: Herd
var market: Market
var progress: Progress
var world: Node3D
var notify: Callable
var list: Array = []           # {who, items: {kind: n}, pay, until}
var next_at := 0.0             # unix time the next order comes
var next_who := ""
var seen := 0                  # orders the player has looked at (the mark on the button)
var done := 0                  # orders delivered, all told
var _expired := 0              # orders that ran out or were turned down (they count as seen)
var _button: Button
var _mark: Label
var _panel: PanelContainer
var _dim: ColorRect
var _top := UiTheme.label("", 23, Color(0.32, 0.18, 0.08))
var _list := VBoxContainer.new()
var _t := 0.0
var _rng := RandomNumberGenerator.new()


static func now() -> float:
	return Time.get_unix_time_from_system()


## «۳ ساعت و ۱۰ دقیقه» for a stretch of real seconds.
static func span(sec: float) -> String:
	var m := int(ceilf(maxf(sec, 0.0) / 60.0))
	if m < 60:
		return "%s دقیقه" % UiTheme.fa(maxi(m, 1))
	var h := m / 60
	m = m % 60
	return "%s ساعت" % UiTheme.fa(h) + (" و %s دقیقه" % UiTheme.fa(m) if m > 0 and h < 10 else "")


static func who_name(id: String) -> String:
	return "قطار شهر" if id == "train" else People.CAST[id].name


func _ready() -> void:
	layer = 3
	_rng.randomize()
	_button = builder.bar_button("سفارش‌ها", toggle, "order")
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
	_button.add_child(_mark)
	_dim = UiTheme.dim(toggle)
	_panel = UiTheme.board()
	add_child(_dim)
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_panel.add_child(col)
	col.add_child(UiTheme.header("سفارش‌ها", builder._button(Button.new(), "بستن", toggle, "cancel")))
	_top.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_top.custom_minimum_size = Vector2(1100, 0)
	col.add_child(_top)
	_list.add_theme_constant_override("separation", 10)
	col.add_child(_list)
	if next_who == "":
		next_who = _pick_who()


func is_open() -> bool:
	return _panel.visible


func toggle() -> void:
	_panel.visible = not _panel.visible
	_dim.visible = _panel.visible
	if _panel.visible:
		seen = done + list.size() + _expired
		_rebuild()
	_mark.visible = _new() > 0



func _new() -> int:
	return maxi(0, done + list.size() + _expired - seen)


## Whether the ranch makes `kind` now.
func _can(kind: String) -> bool:
	match kind:
		"cheese", "butter", "milk":
			return world.get_children().any(func(n): return n is Creamery and n.works())
		"leather":
			return world.get_children().any(func(n): return n is Tannery and n.works())
		"eggs":
			return world.get_children().any(func(n): return n is Coop and n.works())
		"wool":
			return world.get_children().any(func(n): return n is SheepPen and n.works())
		"hay":
			return herd.hay_cap > 0.0
		"cow":
			return not herd.feeders().is_empty()
	return false


func _pick_who() -> String:
	var ids: Array = People.ORDER.duplicate()
	if world and world.get_children().any(func(n): return n is Station and n.works()):
		ids.append("train")
	return ids[_rng.randi() % ids.size()]


func _make(who: String) -> bool:
	var kinds: Array = WANTS[who].filter(_can)
	if kinds.is_empty():  # they want nothing the ranch makes yet: someone who does
		var ids: Array = (People.ORDER + (["train"] if who == "train" else [])).filter(func(id): return WANTS[id].any(_can))
		if ids.is_empty():
			return false
		who = ids[_rng.randi() % ids.size()]
		kinds = WANTS[who].filter(_can)
	kinds.shuffle()
	var train := who == "train"
	var n_kinds := 2 if train or (kinds.size() > 1 and _rng.randf() < 0.3) else 1
	var items := {}
	var value := 0.0
	for k in kinds.slice(0, n_kinds):
		var r: Array = AMOUNT[k]
		var n := _rng.randi_range(r[0], r[1]) * (2 if train else 1)
		items[k] = n
		var mul := TRAIN_PAY if train else PAY
		if k == "cow":  # cattle already fetch a lot: half the extra
			mul = 1.0 + (mul - 1.0) * 0.5
		value += n * _price(k) * mul
	list.append({who = who, items = items, pay = int(roundf(value / 10.0) * 10.0), until = now() + LIFE})
	return true


func _price(kind: String) -> float:
	return Herd.READY_KG * market.sale_price() if kind == "cow" else float(ITEMS[kind][2])


## How many of `kind` the ranch has to give.
func have(kind: String) -> int:
	match kind:
		"cheese", "butter", "milk", "leather", "eggs", "wool":
			var n := 0
			for b in world.get_children():
				if (b is Creamery or b is Tannery or b is Coop or b is SheepPen) and b.works() and kind in b:
					n += int(b.get(kind))
			return n
		"hay":
			return int(herd.hay)
		"cow":
			return herd.sale_lot(99, Herd.READY_KG).size()
	return 0


func can_give(o: Dictionary) -> bool:
	for k in o.items:
		if have(k) < int(o.items[k]):
			return false
	return true


func _take(kind: String, n: int) -> void:
	match kind:
		"cheese", "butter", "milk", "leather", "eggs", "wool":
			for b in world.get_children():
				if n > 0 and (b is Creamery or b is Tannery or b is Coop or b is SheepPen) and b.works() and kind in b:
					var t := mini(n, int(b.get(kind)))
					b.set(kind, int(b.get(kind)) - t)
					n -= t
		"hay":
			herd.hay = maxf(0.0, herd.hay - n)
		"cow":
			herd.sell(n, Herd.READY_KG)
			market.changed.emit()


func give(o: Dictionary) -> void:
	if not o in list or not can_give(o):
		return
	for k in o.items:
		_take(k, int(o.items[k]))
	list.erase(o)
	done += 1
	builder.add_money(o.pay, "orders")
	progress.add(REP)
	var friend := ""
	if o.who != "train":
		People.hearts[o.who] = minf(5.0, float(People.hearts.get(o.who, 0.0)) + HEART)
		friend = "؛ %s ازت راضیه" % who_name(o.who)
	Sfx.play("coin")
	notify.call("سفارش %s رو دادی:  %s+ دلار%s" % [who_name(o.who), UiTheme.fa(o.pay), friend])
	delivered.emit()
	_rebuild()


func decline(o: Dictionary) -> void:
	list.erase(o)
	_expired += 1
	_rebuild()


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 1.0
	tick()


## New orders that are due, old ones that ran out; with the game closed this catches up on return.
func tick() -> void:
	var t := now()
	if next_at <= 0.0:  # a new ranch: the first order once there's something to sell
		if herd.alive().is_empty():
			return
		next_at = t + FIRST
	var came := []
	var guard := 0
	while t >= next_at and guard < 20:
		guard += 1
		if list.size() < OPEN and _make(next_who):
			came.append(list[-1].who)
		next_at += GAP * _rng.randf_range(0.7, 1.3)
		next_who = _pick_who()
	if next_at < t:
		next_at = t + GAP
	var gone := list.filter(func(o): return o.until <= t)
	for o in gone:
		list.erase(o)
		_expired += 1
	if not gone.is_empty():
		notify.call("وقت سفارش %s تموم شد" % "، ".join(gone.map(func(o): return who_name(o.who))))
	if not came.is_empty():
		Sfx.play("ding")
		notify.call(("%s یه سفارش تازه فرستاده؛ برو تو «مدیریت رنچ» ← «سفارش‌ها»" % who_name(came[0])) if came.size() == 1 else "%s تا سفارش تازه اومده؛ برو تو «مدیریت رنچ» ← «سفارش‌ها»" % UiTheme.fa(came.size()))
	if not came.is_empty() or not gone.is_empty():
		_rebuild()
	_mark.visible = _new() > 0
	if _panel.visible:
		_times()


## For the phone, while the game is closed: when the next order comes.
func coming() -> Array:
	if next_at <= 0.0 or list.size() >= OPEN:
		return []
	return [[int(maxf(60.0, next_at - now())), "رنچ", "%s یه سفارش تازه برات فرستاده. بیا ببین چی می‌خواد!" % who_name(next_who)]]


var _left_labels: Array = []  # [label, order] for the time left, updated every second


func _times() -> void:
	for pair in _left_labels:
		if is_instance_valid(pair[0]):
			pair[0].text = "تا %s دیگه وقت داری" % span(pair[1].until - now())
	if list.size() < OPEN:
		_top.text = "هر چند ساعت یکی از آدم‌های شهر یه سفارش می‌فرسته و بیشتر از قیمت شهر پول می‌ده. سفارش بعدی حدود %s دیگه میاد." % span(next_at - now()) if next_at > 0.0 else "وقتی گاو داشته باشی، آدم‌های شهر ازت سفارش می‌گیرن."
	else:
		_top.text = "تخته‌ی سفارش‌ها پره؛ تا یکی رو ندی یا ردش نکنی، سفارش تازه نمیاد."


func _rebuild() -> void:
	if not _panel.visible:
		return
	for c in _list.get_children():
		c.queue_free()
	_left_labels.clear()
	if list.is_empty():
		_list.add_child(UiTheme.label("فعلاً سفارشی نداری.", 26))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.3, 0.15, 0.04, 0.16)
	box.border_color = Color(0.3, 0.16, 0.05, 0.55)
	box.set_border_width_all(2)
	box.set_corner_radius_all(10)
	box.set_content_margin_all(10)
	for o in list:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", box)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		card.add_child(row)
		# right to left: who, what, the buttons
		var btns := VBoxContainer.new()
		btns.add_theme_constant_override("separation", 6)
		var g := builder._button(Button.new(), "بده  %s+ دلار" % UiTheme.fa(o.pay), give.bind(o), "gift")
		g.disabled = not can_give(o)
		g.custom_minimum_size = Vector2(290, 72)
		g.add_theme_font_size_override("font_size", UiTheme.px(23))
		btns.add_child(g)
		var no := builder._button(Button.new(), "نمی‌تونم", func():
			UiTheme.confirm("سفارش %s رو رد کنی؟" % who_name(o.who), "آره، ردش کن", "cancel", decline.bind(o)), "cancel")
		no.custom_minimum_size = Vector2(290, 56)
		no.add_theme_font_size_override("font_size", UiTheme.px(19))
		btns.add_child(no)
		row.add_child(btns)
		var mid := VBoxContainer.new()
		mid.add_theme_constant_override("separation", 4)
		mid.custom_minimum_size = Vector2(560, 0)
		for k in o.items:
			var n := int(o.items[k])
			var h := have(k)
			var line := HBoxContainer.new()
			line.add_theme_constant_override("separation", 8)
			line.alignment = BoxContainer.ALIGNMENT_END
			line.add_child(UiTheme.label("(داری %s)" % UiTheme.fa(h), 21, UiTheme.INK if h >= n else Color(0.6, 0.12, 0.06)))
			line.add_child(UiTheme.label(ITEMS[k][0] % UiTheme.fa(n), 26))
			var ic := TextureRect.new()
			ic.texture = load("res://ui/icons/%s.png" % ITEMS[k][1])
			ic.custom_minimum_size = Vector2(44, 44)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			line.add_child(ic)
			mid.add_child(line)
		var why := UiTheme.label("«%s»" % WHY[o.who], 19, Color(0.32, 0.18, 0.08))
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		why.custom_minimum_size = Vector2(560, 0)
		mid.add_child(why)
		var left := UiTheme.label("", 19, Color(0.32, 0.18, 0.08))
		mid.add_child(left)
		_left_labels.append([left, o])
		row.add_child(mid)
		var who := VBoxContainer.new()
		who.add_theme_constant_override("separation", 2)
		if o.who == "train":
			var ic := TextureRect.new()
			ic.texture = load("res://ui/icons/train.png")
			ic.custom_minimum_size = Vector2(200, 76)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			who.add_child(ic)
		else:
			var f := People.Face.new()
			f.who = o.who
			f.custom_minimum_size = Vector2(200, 76)
			who.add_child(f)
		who.add_child(UiTheme.label(who_name(o.who), 24))
		row.add_child(who)
		_list.add_child(card)
	_times()
	UiTheme.fit(_panel)


func to_save() -> Dictionary:
	return {list = list, next_at = next_at, next_who = next_who, seen = seen, done = done, expired = _expired}


func from_save(d: Dictionary) -> void:
	list = d.get("list", []).map(func(o):
		var items := {}
		for k in o.items:
			items[k] = int(o.items[k])
		o.items = items
		o.pay = int(o.pay)
		return o)
	next_at = float(d.get("next_at", 0.0))
	next_who = str(d.get("next_who", ""))
	seen = int(d.get("seen", 0))
	done = int(d.get("done", 0))
	_expired = int(d.get("expired", 0))
