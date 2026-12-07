## Your own family at the ranch: from the owner's house you pick someone to marry (each has a knack
## that helps the ranch, the same kinds of help the family heirlooms give, see Legacy.level), then
## children come along every couple of years, up to four. You name each one; once they're big enough
## they lend a hand (a little money every morning), and at the next generation the eldest takes the
## ranch over (Legacy asks heir()).
class_name Family
extends CanvasLayer

const WEDDING := 2000
const WED_REP := 3.0
const KIDS := 4
const GAP := 12               # game days between children (a game year)
const HELP := [[5, 15, "به مرغ‌ها دون می‌ده و آب گاوها رو نگاه می‌کنه"], [12, 40, "پا به پای کارگرها تو رنچ کار می‌کنه"]]   # from age, $ a day, what they do
const NAMES := ["آرش", "مریم", "کاوه", "نیلوفر", "بهرام", "شیرین", "سیاوش", "پریسا", "داریوش", "مهتاب", "بردیا", "ترانه", "کیان", "آیدا", "رستم", "گلاره", "سهراب", "یاسمن", "نیما", "سارا"]
const MATES := ["سیمین", "فرهاد", "رعنا", "بیژن", "منیژه", "جمشید", "پروانه", "هومن", "لیلا", "کامران", "نسرین", "مازیار"]
# the knack: legacy trait id it adds to, name, what it does
const KNACKS := [
	["green", "باغبون", "عاشق گل و گیاهه؛ علف رنچ زودتر دوباره درمیاد"],
	["trader", "اهل حساب و کتاب", "تو بازار چونه می‌زنه؛ گاوها کمی گرون‌تر فروش می‌رن"],
	["healthy", "بچه‌ی دامپزشک", "از بچگی با دام بزرگ شده؛ گاوها کمتر مریض می‌شن"],
	["rider", "سوارکار", "اسب‌ها رو خوب می‌شناسه؛ اسبت تو مسابقه تندتر می‌دوه"],
	["name", "خوش‌برخورد", "همه‌ی شهر دوستش دارن؛ هر روز یه امتیاز شهرت بیشتر"],
	["thrifty", "قانع", "خرج اضافه نمی‌کنه؛ حقوق کارگرها کمتر می‌شه"],
	["builder", "دست به آچار", "بنّای ماهریه؛ ساختن و ارتقا زودتر تموم می‌شه"],
]

## The partner's knack (a Legacy trait id), "" while you're single. Static so Legacy.level reads it.
static var knack := ""

var day: DayCycle
var builder: Builder
var progress: Progress
var notify: Callable
var mate := {}                # {name, knack}
var offers: Array = []        # three {name, knack} to pick from
var kids: Array = []          # {name, born (game day)}
var next_kid := -1            # game day the next child comes
var _rng := RandomNumberGenerator.new()
var _dim: ColorRect
var _panel: PanelContainer
var _list := VBoxContainer.new()
var _name_dim: ColorRect
var _name_panel: PanelContainer
var _name_edit := LineEdit.new()
var _name_row := HBoxContainer.new()


func _ready() -> void:
	layer = 4
	_rng.randomize()
	_dim = UiTheme.dim(toggle)
	_panel = UiTheme.board()
	add_child(_dim)
	add_child(_panel)
	_dim.visible = false
	_panel.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_panel.add_child(col)
	col.add_child(UiTheme.header("خونواده", builder._button(Button.new(), "بستن", toggle, "cancel")))
	_list.add_theme_constant_override("separation", 12)
	col.add_child(_list)
	# naming a new child
	_name_dim = UiTheme.dim(func(): pass)
	_name_panel = UiTheme.board()
	add_child(_name_dim)
	add_child(_name_panel)
	_name_dim.visible = false
	_name_panel.visible = false
	var nc := VBoxContainer.new()
	nc.add_theme_constant_override("separation", 14)
	_name_panel.add_child(nc)
	var t := UiTheme.label("یه بچه‌ی تازه به دنیا اومد!", 36)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nc.add_child(t)
	var q := UiTheme.label("اسمش رو چی می‌ذاری؟", 26)
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nc.add_child(q)
	_name_edit.custom_minimum_size = Vector2(520, 72)
	_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_edit.max_length = 16
	_name_edit.add_theme_font_size_override("font_size", UiTheme.px(28))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.98, 0.94, 0.84)
	sb.border_color = Color(0.4, 0.24, 0.1)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(10)
	_name_edit.add_theme_stylebox_override("normal", sb)
	_name_edit.add_theme_stylebox_override("focus", sb)
	_name_edit.add_theme_color_override("font_color", UiTheme.INK)
	var c := CenterContainer.new()
	c.add_child(_name_edit)
	nc.add_child(c)
	_name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_name_row.add_theme_constant_override("separation", 10)
	nc.add_child(_name_row)
	var ok := builder._button(Button.new(), "همینه!", _named, "party")
	ok.custom_minimum_size = Vector2(300, 80)
	var oc := CenterContainer.new()
	oc.add_child(ok)
	nc.add_child(oc)
	if offers.is_empty() and mate.is_empty():
		_new_offers()


func is_open() -> bool:
	return _panel.visible or _name_panel.visible


func toggle() -> void:
	_panel.visible = not _panel.visible
	_dim.visible = _panel.visible
	_rebuild()


func _new_offers() -> void:
	var names := MATES.duplicate()
	names.shuffle()
	var ks := KNACKS.duplicate()
	ks.shuffle()
	offers = []
	for i in 3:
		offers.append({name = names[i], knack = ks[i][0]})


static func knack_of(id: String) -> Array:
	for k in KNACKS:
		if k[0] == id:
			return k
	return ["", "", ""]


func age(k: Dictionary) -> int:
	return maxi(0, (day.day - int(k.born)) / (DayCycle.DAYS_PER_SEASON * 4))


## What a child does for the ranch at their age: [$ a day, words], or [0, ...] while small.
func helps(k: Dictionary) -> Array:
	var out := [0, "هنوز کوچیکه و فقط بازی می‌کنه"]
	for h in HELP:
		if age(k) >= h[0]:
			out = [h[1], h[2]]
	return out


## The eldest child, who'll take the ranch over ("" if none yet).
func heir() -> String:
	return kids[0].name if not kids.is_empty() else ""


func marry(i: int) -> void:
	if not mate.is_empty() or i >= offers.size():
		return
	if builder.money < WEDDING:
		notify.call("برای جشن عروسی %s دلار لازمه" % UiTheme.fa(WEDDING))
		return
	builder.add_money(-WEDDING, "family")
	mate = offers[i]
	knack = mate.knack
	offers = []
	next_kid = day.day + GAP
	progress.add(WED_REP)
	progress._apply()
	Sfx.play("cheer")
	Sfx.play("handbell")
	notify.call("مبارکه! با %s عروسی کردی. از امروز تو خونه‌ی رنچ زندگی می‌کنین" % mate.name)
	_rebuild()


## Each morning: the children who are big enough help out, and maybe a new one is born.
func new_day(d: int) -> void:
	var cash := 0
	for k in kids:
		cash += int(helps(k)[0])
	if cash > 0:
		builder.add_money(cash, "family")
	if not mate.is_empty() and kids.size() < KIDS and next_kid >= 0 and d >= next_kid:
		next_kid = d + GAP + _rng.randi_range(0, 6)
		_born()


func _born() -> void:
	var used := kids.map(func(k): return k.name)
	var free := NAMES.filter(func(n): return not n in used)
	free.shuffle()
	_name_edit.text = ""
	for c in _name_row.get_children():
		c.queue_free()
	for n in free.slice(0, 4):
		var b := builder._button(Button.new(), n, func(): _name_edit.text = n, "")
		b.custom_minimum_size = Vector2(170, 66)
		_name_row.add_child(b)
	_name_edit.placeholder_text = free[0] if not free.is_empty() else NAMES[_rng.randi() % NAMES.size()]
	kids.append({name = _name_edit.placeholder_text, born = day.day})  # kept even if the game closes before it's named
	_name_panel.visible = true
	_name_dim.visible = true
	Sfx.play("cheer")


func _named() -> void:
	var n := _name_edit.text.strip_edges()
	if n == "":
		n = _name_edit.placeholder_text
	if kids.is_empty():
		return
	kids[-1].name = n
	_name_panel.visible = false
	_name_dim.visible = false
	notify.call("به خونواده خوش اومد، %s!" % n)
	_rebuild()


## The ranch goes to the next generation: the eldest is the new owner, single again, with a fresh
## family to start; the others have grown up and moved to town.
func hand_over() -> void:
	mate = {}
	knack = ""
	kids = []
	next_kid = -1
	_new_offers()


func _rebuild() -> void:
	if not _panel.visible:
		return
	for c in _list.get_children():
		c.queue_free()
	if mate.is_empty():
		_line("هنوز تنهایی! خونه‌ی رنچ بدون خونواده سوت و کوره. با یکی از این‌ها عروسی کن (جشن عروسی %s دلار)؛ هر کدوم یه هنری داره که به رنچ کمک می‌کنه:" % UiTheme.fa(WEDDING), 25)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 14)
		row.layout_direction = Control.LAYOUT_DIRECTION_RTL
		for i in offers.size():
			row.add_child(_card(offers[i], i))
		_list.add_child(row)
		return
	var k := knack_of(mate.knack)
	_line("همسرت: %s  (%s)\n%s" % [mate.name, k[1], k[2]], 27)
	if kids.is_empty():
		_line("هنوز بچه ندارین. اولین بچه حدود %s روز دیگه به دنیا میاد." % UiTheme.fa(maxi(1, next_kid - day.day)), 23, Color(0.32, 0.18, 0.08))
	else:
		var cash := 0
		for kid in kids:
			var h := helps(kid)
			cash += int(h[0])
			_line("%s، %s ساله: %s%s" % [kid.name, UiTheme.fa(age(kid)), h[1], ("  (روزی %s دلار)" % UiTheme.fa(h[0])) if h[0] > 0 else ""], 23)
		if cash > 0:
			_line("بچه‌ها روزی %s دلار به رنچ کمک می‌کنن." % UiTheme.fa(cash), 23, UiTheme.INK)
		_line("«%s» بچه‌ی بزرگه‌ست و نسل بعد رنچ رو به ارث می‌بره." % heir(), 23, Color(0.32, 0.18, 0.08))
		if kids.size() < KIDS:
			_line("بچه‌ی بعدی حدود %s روز دیگه به دنیا میاد." % UiTheme.fa(maxi(1, next_kid - day.day)), 21, Color(0.32, 0.18, 0.08))
	UiTheme.fit(_panel)


func _card(o: Dictionary, i: int) -> PanelContainer:
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.88, 0.7, 0.55)
	sb.border_color = Color(0.3, 0.16, 0.05, 0.6)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(12)
	box.add_theme_stylebox_override("panel", sb)
	box.custom_minimum_size = Vector2(360, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	box.add_child(v)
	var k := knack_of(o.knack)
	for l in [[o.name, 32, UiTheme.INK], [k[1], 24, Color(0.55, 0.25, 0.05)], [k[2], 19, Color(0.32, 0.18, 0.08)]]:
		var lb := UiTheme.label(l[0], l[1], l[2])
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb.custom_minimum_size = Vector2(330, 0)
		v.add_child(lb)
	var b := builder._button(Button.new(), "باهاش عروسی کن", marry.bind(i), "family")
	b.custom_minimum_size = Vector2(330, 74)
	b.disabled = builder.money < WEDDING
	v.add_child(b)
	return box


func _line(text: String, size: int, col := Color.TRANSPARENT) -> void:
	var l := UiTheme.label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(1100, 0)
	_list.add_child(l)


func to_save() -> Dictionary:
	return {mate = mate, offers = offers, kids = kids, next = next_kid}


func from_save(d: Dictionary) -> void:
	mate = d.get("mate", {})
	offers = d.get("offers", [])
	kids = d.get("kids", [])
	next_kid = int(d.get("next", -1))
	knack = mate.get("knack", "")
