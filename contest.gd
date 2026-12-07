## The weekend contest with the Blackwood ranch: every real Thursday and Friday (the weekend at home)
## there's a two-day race over one thing (cattle sales, dairy, town orders or the fields). Your
## dollars from it count up as you earn them; Blackwood's tally climbs over the 48 hours toward a
## target that grows with your reputation. Whoever's ahead when Friday ends wins the prize.
class_name Contest
extends CanvasLayer

const DAY := 86400.0
const LONG := 2.0 * DAY
# kind: what counts (ledger categories), the question, Blackwood's two-day target by reputation level
const KINDS := {
	sale = [["sale"], "کی بیشتر از فروش گاو پول درمیاره؟", [1500, 3000, 6000, 10000, 16000]],
	dairy = [["dairy", "stall"], "کی بیشتر از شیر و پنیر و چرم و تخم‌مرغ و پشم پول درمیاره؟", [300, 600, 1200, 2000, 3200]],
	orders = [["orders"], "کی بیشتر سفارش‌های شهر رو جواب می‌ده؟", [200, 450, 900, 1500, 2400]],
	farm = [["farm"], "کی بیشتر از مزرعه پول درمیاره؟", [250, 500, 1000, 1700, 2600]],
}
const REP := 5.0

var builder: Builder
var progress: Progress
var notify: Callable
var shift := 0.0              # test: seconds added to the clock
var week := -1                # the contest going on or last held (weeks since 1970, Thursdays)
var kind := "sale"
var mine := 0
var target := 0
var seed_ := 0
var paid := true
var wins := 0
var last := ""                # how the last one went
var _dim: ColorRect
var _panel: PanelContainer
var _body := VBoxContainer.new()
var _mark: Label
var _t := 0.0


func _ready() -> void:
	layer = 3
	var b := builder.bar_button("مسابقه‌ی آخر هفته", toggle, "contest")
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
	col.add_theme_constant_override("separation", 12)
	_panel.add_child(col)
	col.add_child(UiTheme.header("مسابقه‌ی آخر هفته", builder._button(Button.new(), "بستن", toggle, "cancel")))
	_body.add_theme_constant_override("separation", 14)
	col.add_child(_body)
	builder.money_moved.connect(_on_money)
	_tick()


## Local time in seconds (the phone's own clock and time zone).
func now() -> float:
	return Time.get_unix_time_from_system() + Time.get_time_zone_from_system().get("bias", 0) * 60.0 + shift


## Weeks since 1970 counted from Thursdays (1 Jan 1970 was a Thursday, so day 0 is one).
func _week_of(t: float) -> int:
	return int(floorf(t / DAY / 7.0))


func starts(w: int) -> float:
	return w * 7.0 * DAY


func going() -> bool:
	return week == _week_of(now()) and now() < starts(week) + LONG


## Blackwood's dollars so far: up toward the target as the two days go by, never quite smoothly.
func theirs() -> int:
	var f := clampf((now() - starts(week)) / LONG, 0.0, 1.0)
	var wob := 0.05 * sin(f * 17.0 + seed_) * f * (1.0 - f) * 4.0
	return int(target * clampf(f + wob, 0.0, 1.0))


func _choose() -> String:
	var ok := ["sale", "orders"]
	for b in builder.world.get_children():
		if (b is Creamery or b is Tannery or b is Coop or b is SheepPen) and not "dairy" in ok:
			ok.append("dairy")
		if b is Field and not "farm" in ok:
			ok.append("farm")
	ok.sort()
	return ok[_week_of(now()) % ok.size()]


func _tick() -> void:
	var w := _week_of(now())
	if week >= 0 and not paid and (w != week or now() >= starts(week) + LONG):
		_finish()
	if w != week and now() < starts(w) + LONG:
		week = w
		kind = _choose()
		seed_ = randi() % 1000
		target = int(KINDS[kind][2][clampi(progress.level() - 1, 0, 4)] * randf_range(0.85, 1.15))
		mine = 0
		paid = false
		if notify.is_valid():
			notify.call("مسابقه‌ی آخر هفته با رنچ بلک‌وود شروع شد: %s" % KINDS[kind][1])
	_mark.visible = going()
	_rebuild()


func _on_money(delta: int, why: String) -> void:
	if delta > 0 and going() and why in KINDS[kind][0]:
		mine += delta


func prize() -> int:
	return 800 + 400 * progress.level()


func _finish() -> void:
	paid = true
	var them := target
	if mine > them:
		wins += 1
		builder.add_money(prize(), "prize")
		progress.add(REP)
		last = "بردی! %s دلار درآوردی و بلک‌وود %s دلار. جایزه: %s دلار" % [UiTheme.fa(mine), UiTheme.fa(them), UiTheme.fa(prize())]
		Sfx.play("cheer")
	elif mine > 0:
		builder.add_money(100, "prize")
		last = "بلک‌وود برد: %s دلار در برابر %s دلار تو. یه جایزه‌ی کوچیک ۱۰۰ دلاری گرفتی" % [UiTheme.fa(them), UiTheme.fa(mine)]
	else:
		last = "بلک‌وود برد؛ این دفعه تو مسابقه شرکت نکردی"
	if notify.is_valid():
		notify.call("مسابقه‌ی آخر هفته تموم شد. " + last)


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 1.0
	_tick()


func is_open() -> bool:
	return _panel.visible


func toggle() -> void:
	_panel.visible = not _panel.visible
	_dim.visible = _panel.visible
	_rebuild()


func _rebuild() -> void:
	if not _panel.visible:
		return
	for c in _body.get_children():
		c.queue_free()
	if going():
		_line("این هفته: " + KINDS[kind][1], 30, UiTheme.INK)
		var them := theirs()
		var top := maxf(1.0, maxf(mine, maxf(them, target * 0.5)))
		_body.add_child(_bar("رنچ خودت", mine, mine / top, Color(0.75, 0.5, 0.12)))
		_body.add_child(_bar("رنچ بلک‌وود", them, them / top, Color(0.3, 0.3, 0.32)))
		_line(("الان جلویی! ولی بلک‌وود هم بیکار نمی‌شینه." if mine > them else "بلک‌وود جلوئه؛ دست بجنبون!") + "  تا آخر مسابقه %s مونده." % Orders.span(starts(week) + LONG - now()), 24)
		_line("جایزه‌ی برنده: %s دلار و %s امتیاز شهرت" % [UiTheme.fa(prize()), UiTheme.fa(int(REP))], 22, Color(0.32, 0.18, 0.08))
	else:
		var nxt := starts(_week_of(now()) + 1)
		_line("هر هفته پنجشنبه و جمعه با رنچ بلک‌وود مسابقه داری. هر هفته سر یه چیز: فروش گاو، لبنیات، سفارش‌ها یا مزرعه.", 25)
		_line("تا مسابقه‌ی بعدی %s مونده." % _span(nxt - now()), 27, UiTheme.INK)
		if last != "":
			_line("دفعه‌ی پیش: " + last, 22, Color(0.32, 0.18, 0.08))
	if wins > 0:
		_line("تا حالا %s بار بلک‌وود رو بردی." % UiTheme.fa(wins), 22, Color(0.32, 0.18, 0.08))
	UiTheme.fit(_panel)


static func _span(sec: float) -> String:
	if sec < 36 * 3600.0:
		return Orders.span(sec)
	var h := int(sec / 3600.0)
	return "%s روز" % UiTheme.fa(h / 24) + (" و %s ساعت" % UiTheme.fa(h % 24) if h % 24 > 0 else "")


func _bar(who: String, v: int, f: float, col: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var name := UiTheme.label(who, 24)
	name.custom_minimum_size.x = 190
	row.add_child(name)
	var back := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.3, 0.15, 0.04, 0.15)
	sb.set_corner_radius_all(8)
	back.add_theme_stylebox_override("panel", sb)
	back.custom_minimum_size = Vector2(700, 46)
	var fill := Panel.new()
	var fb := StyleBoxFlat.new()
	fb.bg_color = col
	fb.set_corner_radius_all(8)
	fill.add_theme_stylebox_override("panel", fb)
	fill.custom_minimum_size = Vector2(maxf(14.0, 700.0 * clampf(f, 0.0, 1.0)), 46)
	fill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.add_child(fill)
	back.layout_direction = Control.LAYOUT_DIRECTION_RTL
	row.add_child(back)
	row.add_child(UiTheme.label("%s دلار" % UiTheme.fa(v), 24))
	return row


func _line(text: String, size: int, col := Color.TRANSPARENT) -> void:
	var l := UiTheme.label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(1080, 0)
	_body.add_child(l)


## For phone notices: when the next one starts (at nine in the morning), and three hours before it ends.
func coming() -> Array:
	var out := []
	if going():
		var left := starts(week) + LONG - 3 * 3600.0 - now()
		if left > 60.0:
			out.append([int(left), "رنچ", "فقط ۳ ساعت به آخر مسابقه با بلک‌وود مونده! بیا ببین کی جلوئه"])
	else:
		var at := starts(_week_of(now()) + 1) + 9 * 3600.0 - now()
		if at > 60.0:
			out.append([int(at), "رنچ", "مسابقه‌ی آخر هفته با رنچ بلک‌وود شروع شده! این دفعه سر چیه؟"])
	return out


func to_save() -> Dictionary:
	return {week = week, kind = kind, mine = mine, target = target, seed = seed_, paid = paid, wins = wins, last = last}


func from_save(d: Dictionary) -> void:
	week = int(d.get("week", -1))
	kind = d.get("kind", "sale")
	if not KINDS.has(kind):
		kind = "sale"
	mine = int(d.get("mine", 0))
	target = int(d.get("target", 0))
	seed_ = int(d.get("seed", 0))
	paid = bool(d.get("paid", true))
	wins = int(d.get("wins", 0))
	last = d.get("last", "")
