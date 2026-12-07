## Tap a building on the ranch to open its board: what it's for, how it's doing right now, the
## things you can do there (buy hay at the silo, hire hands at the house, call the vet at the
## clinic...), and moving or knocking it down (half the price back).
class_name BuildingUI
extends CanvasLayer

const TAP := 14.0          # a press that moves further than this is a camera pan, not a tap

var builder: Builder
var herd: Herd
var workers: Workers
var events: Events
var progress: Progress
var market: Market
var day: DayCycle
var world: Node3D
var save: Callable
var boards := {}           # name -> board with toggle(): herd, breed, workers, market, progress
var hay_buy: Callable      # HerdUI.buy_hay
var cow_ui: CowUI          # a tap on a cow opens hers instead
var horses: Horses

var _b: Building
var _panel: PanelContainer
var _dim: ColorRect
var _title := UiTheme.label("", 40)
var _icon := TextureRect.new()
var _about := UiTheme.label("", 24)
var _state := UiTheme.label("", 26, Color(0.42, 0.12, 0.05))
var _row := HFlowContainer.new()  # buttons wrap to a second line instead of running off a phone
var _down := Vector2.INF
var _busy := false
var _tick := 0.0
var _inside := -1          # what was going on inside at the last refresh (a field's state): a change redraws the buttons


func _ready() -> void:
	_dim = UiTheme.dim(close)
	_panel = UiTheme.board()
	add_child(_dim)
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	_panel.add_child(col)
	var head := HBoxContainer.new()
	head.add_child(builder._button(Button.new(), "بستن", close, "cancel"))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	head.add_child(_title)
	_icon.custom_minimum_size = Vector2(72, 72)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(_icon)
	UiTheme.center_head(head)
	col.add_child(head)
	for l: Label in [_about, _state]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(980, 0)
		col.add_child(l)
	_row.add_theme_constant_override("h_separation", 14)
	_row.add_theme_constant_override("v_separation", 10)
	_row.alignment = FlowContainer.ALIGNMENT_CENTER
	col.add_child(_row)


func is_open() -> bool:
	return _panel.visible


## A short tap on the ground (not a drag to pan the camera) on a building opens its board.
## Taps on buttons and open boards never get here: the GUI takes them first.
func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT):
		return
	if e.pressed:
		_down = e.position if not Ride.on else Vector2.INF  # in the saddle a tap is for the reins
		return
	if _down == Vector2.INF or e.position.distance_to(_down) > TAP or builder.ghost != null:
		_down = Vector2.INF
		return
	_down = Vector2.INF
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var o := cam.project_ray_origin(e.position)
	var d := cam.project_ray_normal(e.position)
	if d.y >= -0.01:
		return
	var cow := cow_ui.pick(o, d) if cow_ui else {}
	if not cow.is_empty():
		cow_ui.open(cow)
		return
	var hit := o + d * (-o.y / d.y)  # where the tap meets the ground
	var q := Vector2(hit.x, hit.z)
	var best: Building = null
	for n in world.get_children():
		if n is Building and not n.has_node("Marker") and n.world_footprint().grow(0.5).has_point(q):
			if best == null or n.global_position.distance_to(hit) < best.global_position.distance_to(hit):
				best = n
	if best != null:
		open(best)


func _entry(b: Building) -> Array:
	if b is Decor:
		var inf := Decor.info(b.kind)
		return [inf.name, Decor, inf.price, "party" if inf.keep else "flower", inf.about]
	if b is Manor:
		return [Manor.NAMES[clampi(b.level - 1, 0, Manor.NAMES.size() - 1)], Manor, Manor.WORTH, "manor",
			"خونه‌ی خودت، صاحب رنچ. با هر ارتقا یه خونه‌ی بهتر می‌شه و چیزهای بیشتری بهت می‌ده."]
	for c in builder.CATALOG:
		if c[1] == b.get_script():
			return c
	return ["ساختمون", null, 0, "build", ""]


func open(b: Building) -> void:
	_b = b
	var c := _entry(b)
	_title.text = c[0]
	_icon.texture = load("res://ui/icons/%s.png" % c[3])
	_about.text = c[4]
	_refresh()
	_panel.visible = true
	_dim.visible = true


func close() -> void:
	_panel.visible = false
	_dim.visible = false
	_b = null


func _process(delta: float) -> void:
	if not _panel.visible:
		return
	if not is_instance_valid(_b) or not _b.is_inside_tree():  # knocked down, or swapped for its upgrade
		close()
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.5
		if _busy != (_b.work_left > 0.0) or _inside != _inside_of(_b):  # the work just finished, or the field moved on: the full board now
			_refresh()
		_state.text = _status_all(_b)


## Level line plus the building's own status (or how the work on it is going).
func _status_all(b: Building) -> String:
	if b.work_left > 0.0:
		var pct := int(100.0 * (1.0 - b.work_left / b.work_total))
		var mins := Builder.minutes_left(b)
		var what := "داره سطح %s می‌شه" % UiTheme.fa(b.level + 1) if b.upgrading else "داره ساخته می‌شه"
		var w := "%s: %s درصد کار تموم شده، حدود %s دقیقه‌ی دیگه." % [what, UiTheme.fa(pct), UiTheme.fa(mins)]
		return w + ("\n" + _status(b) if b.upgrading else "")
	var s := _status(b)
	if not b.upgrades().is_empty():
		s = "سطح %s از %s.  %s" % [UiTheme.fa(b.level), UiTheme.fa(b.upgrades().size() + 1), s]
	return s


func _inside_of(b: Building) -> int:
	if b is Field:
		return b.state
	if b is Creamery:
		return hash([b.milk, b.cheese, b.butter, b.job, b.milked])
	if b is Tannery:
		return hash([b.leather, b.hides > 0])
	if b is Coop:
		return hash([b.eggs, int(b.laid) > 0])
	if b is SheepPen:
		return hash([b.wool, b.can_shear()])
	return -1


func _refresh() -> void:
	_busy = _b.work_left > 0.0
	_inside = _inside_of(_b)
	_state.text = _status_all(_b)
	for c in _row.get_children():
		c.queue_free()
	if not _busy or _b.upgrading:  # a site still going up has nothing to offer yet
		for a in _actions(_b):
			_add(a[0], a[1], a[2], a[3] if a.size() > 3 else false)
	var ups: Array = _b.upgrades()
	if _b.level - 1 < ups.size() and not _busy:
		var cost: int = ups[_b.level - 1]
		var room := _room(_b)
		_add("ارتقا  %s دلار" % UiTheme.fa(cost) if room else "برای ارتقا جا نیست", "star", _upgrade.bind(cost), builder.money < cost or not room)
		_about.text = "%s\nارتقای بعدی: %s (بزرگ‌تر هم می‌شه)" % [_entry(_b)[4], _b.upgrade_text()]
	else:
		_about.text = _entry(_b)[4]
	if not _busy:
		_add("جابه‌جا کن", "rotate", _move)
	var back := _refund(_b)
	if _b is Manor:
		pass  # your own house stays: it can be moved, not knocked down
	elif _b is Decor and Decor.info(_b.kind).keep:  # a keepsake goes back in the cupboard, to put out again
		_add("برش دار", "cancel", _knock_down)
	elif _b is Decor:
		_add("برش دار  %s+ دلار" % UiTheme.fa(back), "cancel", func():
			UiTheme.confirm("«%s» رو برداری؟ %s دلار بهت برمی‌گرده" % [_entry(_b)[0], UiTheme.fa(back)], "آره، برش دار", "cancel", _knock_down))
	else:
		_add("خراب کن  %s+ دلار" % UiTheme.fa(back), "cancel", func():
			UiTheme.confirm("«%s» رو خراب کنی؟ %s دلار بهت برمی‌گرده، ولی خودش دیگه برنمی‌گرده" % [_entry(_b)[0], UiTheme.fa(back)], "آره، خرابش کن", "cancel", _knock_down))


## Is there room on your land for the bigger building the next level makes?
func _room(b: Building) -> bool:
	var own := b.world_footprint()
	var r := b.footprint_at(b.level + 1)
	return builder.land.rect_open(r) and not builder.occupied.any(func(o: Rect2): return o != own and o.intersects(r))


func _add(text: String, icon: String, cb: Callable, off := false) -> void:
	var b := builder._button(Button.new(), text, cb, icon)
	b.disabled = off
	_row.add_child(b)


func _open_board(name: String) -> void:
	close()
	if boards.has(name):
		boards[name].toggle()


func _hay_line() -> String:
	return "یونجه‌ی رنچ: %s از %s بسته" % [UiTheme.fa(int(herd.hay)), UiTheme.fa(herd.hay_cap)]


## How it's doing right now, in a line or two.
func _status(b: Building) -> String:
	if b is Decor:
		var s := "زیبایی کل رنچ: %s از %s. هر روز صبح %s امتیاز شهرت میاره." % [DecorUI.num(minf(Decor.beauty(world), Decor.MAX_BEAUTY)),
			UiTheme.fa(int(Decor.MAX_BEAUTY)), DecorUI.num(Decor.daily_rep(Decor.beauty(world)))]
		return ("اسم رنچ: «%s»\n" % Decor.shown_name() if b.kind == "sign" else "") + s
	if b is Manor:
		var lv: int = b.level
		var full: int = Manor.BOX[lv - 1] * Manor.BOX_DAYS
		var s := "صندوق: %s دلار%s" % [Shop.group(Manor.box), "  (پره! خالیش کن)" if Manor.box >= full else ""]
		return s + "\nخونه‌ت اینا رو بهت می‌ده: " + "، ".join(Manor.perks(lv))
	if b is Field:
		return b.status() + ("\n" + _hay_line() if b.state in [Field.PLOWED, Field.RIPE] or (b.state == Field.GROWING and b.crop == 0) else "")
	if b is Creamery or b is Tannery or b is Coop or b is SheepPen:
		return b.status()
	if b is Barn:
		var sleeping := herd.alive().filter(func(c): return c.get("inside", false) and herd._pens.size() > 0 and c.get("pen", -1) >= 0 and herd._pens[c.pen].distance_to(b.door()) < 0.5).size()
		return "جای %s گاو برای شب و زمستون؛ الان %s تا توش خوابیدن.\n%s" % [UiTheme.fa(b.shelter_room()), UiTheme.fa(sleeping), _hay_line()]
	if b is Silo or b is HayShed or b is Feedlot:
		return "این یکی جای %s بسته یونجه داره.\n%s" % [UiTheme.fa(b.hay_room()), _hay_line()]
	if b is RanchHouse:
		var cups: int = boards.book.fair.trophies.size() if boards.has("book") else 0
		return "کارگرها: %s نفر، جای خواب: %s نفر.\nشب‌ها کارگرها می‌رن تو خونه می‌خوابن (جز نگهبان شب).\n%s" % [UiTheme.fa(workers.hired.size()), UiTheme.fa(workers.slots()),
			"جام‌ها و روبان‌های جشنواره‌ی شهر رو طاقچه‌ی خونه‌ان: %s تا." % UiTheme.fa(cups) if cups > 0 else "هنوز جامی رو طاقچه نیست؛ تو جشنواره‌ی شهر (روز سوم هر فصل) ببر."]
	if b is Windmill:
		return "خرابه و آب نمیاره!" if b.broken else "سالمه و آب‌خوریش پره."
	if b is Pond:
		return "همیشه آب داره، حتی تو خشکسالی."
	if b is Kennel:
		return "دو تا سگ گله اینجان و گرگ‌ها ازشون می‌ترسن."
	if b is Watchtower:
		return "نگهبان از بالا مواظب دزدهاست."
	if b is VetClinic:
		return "گاوهای مریض الان: %s" % UiTheme.fa(herd.sick_count())
	if b is Saloon:
		return "هر فصل حدود %s دلار میاره. هرچی رنچ قشنگ‌تر باشه، مسافر بیشتری میاد." % UiTheme.fa(int((Progress.CAFE_TAKE + 100 * progress.level()) * (1.0 + 0.5 * (b.level - 1)) * Decor.cafe_mul(Decor.beauty(world))))
	if b is Station:
		return "قیمت فروش امروز: %s دلار هر کیلو" % UiTheme.fa_price(market.sale_price())
	if b is RodeoArena:
		return "اول هر فصل اینجا رودئو برگزار می‌شه."
	if b is HorseStable:
		return "کارگرها سوار اسب‌ان و گاو بیشتری رو می‌چرخونن.\nاسب‌ها: %s تا، جا برای %s تا." % [UiTheme.fa(horses.list.size()), UiTheme.fa(horses.room())]
	if b is Corral:
		return "اسب‌ها روزها اینجا می‌چرخن. الان %s تا اسب داری." % UiTheme.fa(horses.list.size())
	if b is Blacksmith:
		return "آسیاب‌ها خراب نمی‌شن و خرج هر گاو کمتره.\nبا چرم دباغی برای اسبت زین و یراق می‌سازه. %s\nچرم آماده تو دباغی: %s تا." % [Gear.text(), UiTheme.fa(Gear.leather_in(world))]
	return ""


## [label, icon, Callable, disabled]: what you can do at this building.
func _actions(b: Building) -> Array:
	if b is Decor:
		if b.kind == "sign" and boards.has("decor"):
			return [["اسم رنچ رو عوض کن", "sign", func():
				close()
				boards.decor.ask_name()]]
		return [["تزئین رنچ", "flower", _open_board.bind("decor")]]
	if b is Manor:
		return [["صندوق رو خالی کن  %s+ دلار" % Shop.group(Manor.box), "coins", func():
			if Manor.box <= 0:
				return
			builder.add_money(Manor.box, "prize")
			Manor.box = 0
			save.call()
			_refresh(), Manor.box <= 0],
			["خرید دلار", "coins", _open_board.bind("shop")],
			["دفترچه‌ی حساب", "book", _open_board.bind("ledger")],
			["خونواده", "family", _open_board.bind("kin")],
			["دیوار خونواده", "people", func():
				close()
				if boards.has("family"):
					boards.family.toggle_wall()],
			["تزئین رنچ", "flower", _open_board.bind("decor")]]
	if b is Field:
		match b.state:
			Field.BARE:
				return [["شخم بزن", "field", func():
					b.plow()
					_refresh()]]
			Field.PLOWED:
				var out := []
				for i in Field.CROPS.size():
					var cr: Dictionary = Field.CROPS[i]
					out.append(["%s بکار  %s دلار" % [cr.name, UiTheme.fa(cr.seed)], "hay" if i == 0 else "field", func():
						b.sow(i)
						_refresh(), not b.can_sow() or builder.money < cr.seed])
				return out
			Field.RIPE:
				return [["درو کن", "field", func():
					var msg: String = b.harvest()
					if msg != "" and boards.has("herd"):
						boards.herd.notify(msg)
					save.call()
					_refresh()]]
		return []
	if b is Creamery:
		var acts := [["شیر بدوش  (%s قوطی)" % UiTheme.fa(mini(b.milk_today(), b.cap() - b.milk)), "milk", func():
			b.do_milk()
			Sfx.at("handbell", b.global_position, -8.0)
			save.call()
			_refresh(), not b.can_milk()]]
		for what in ["cheese", "butter"]:
			var m: Array = Creamery.MAKE[what]
			acts.append(["%s درست کن  (%s قوطی شیر)" % [m[0], UiTheme.fa(m[1])], what, func():
				b.make(what)
				save.call()
				_refresh(), not b.can_make(what)])
		acts.append(["همه رو بفروش  %s+ دلار" % UiTheme.fa(b.worth()), "coins", func():
			_sold(b.sell_all()), b.worth() <= 0])
		return acts
	if b is Tannery:
		return [["چرم‌ها رو بفروش  %s+ دلار" % UiTheme.fa(b.leather * b.price()), "coins", func():
			_sold(b.sell_all()), b.leather <= 0]]
	if b is Coop:
		return [["تخم‌مرغ‌ها رو جمع کن  (%s تا)" % UiTheme.fa(mini(int(b.laid), b.cap() - b.eggs)), "egg", func():
			b.collect()
			save.call()
			_refresh(), not b.can_collect()],
			["تخم‌مرغ‌ها رو بفروش  %s+ دلار" % UiTheme.fa(b.eggs * Coop.EGG), "coins", func(): _sold(b.sell_all()), b.eggs <= 0]]
	if b is SheepPen:
		return [["پشم بچین  (%s بسته)" % UiTheme.fa(int(roundf(b.flock() * b.fleece))), "sheep", func():
			b.shear()
			save.call()
			_refresh(), not b.can_shear()],
			["پشم‌ها رو بفروش  %s+ دلار" % UiTheme.fa(b.wool * SheepPen.WOOL), "coins", func(): _sold(b.sell_all()), b.wool <= 0]]
	var price: int = HerdUI.HAY_PRICE[day.season()]
	if b is Silo or b is HayShed or b is Barn or b is Feedlot:
		return [["یونجه بخر  %s دلار" % UiTheme.fa(price), "hay", func():
			hay_buy.call()
			_state.text = _status(b), builder.money < price], ["گله", "cow", _open_board.bind("herd")]]
	if b is RanchHouse:
		return [["کارگرها", "worker", _open_board.bind("workers")], ["جام‌ها و دفترچه", "trophy", _open_board.bind("book")], ["دیوار خونواده", "people", func():
			close()
			if boards.has("family"):
				boards.family.toggle_wall()]]
	if b is Windmill and b.broken:
		var fix := 180 - 90 * People.perk("tom")  # the blacksmith's a friend: half price, then free
		return [["تعمیرش کن  %s دلار" % UiTheme.fa(fix) if fix > 0 else "تام مجانی تعمیرش می‌کنه", "windmill", func():
			if fix > 0:
				builder.add_money(-fix, "build")
			events.effects.windmill = 0.0  # ends now: Events mends it next frame
			close(), builder.money < fix]]
	if b is VetClinic:
		return [["دامداری", "vet", _open_board.bind("breed")]]
	if b is Station or b is Saloon:
		return [["بازار", "market", _open_board.bind("market")]]
	if b is HorseStable or b is Corral:
		return [["اسب‌ها", "horse", _open_board.bind("horses")]]
	if b is Blacksmith:
		var acts := []
		for which in ["saddle", "bridle"]:
			var n := Gear.next(which)
			if n.is_empty():
				continue
			acts.append(["%s بساز  (%s چرم، %s دلار)" % [n[0], UiTheme.fa(n[1]), UiTheme.fa(n[2])], "leather", func():
				var made := Gear.make(world, which, builder)
				if made != "" and boards.has("herd"):
					boards.herd.notify("آهنگر برات «%s» ساخت؛ %s" % [made, "اسبت تندتر می‌تازه" if which == "saddle" else "اسبت تو مسابقه دیرتر نفس کم میاره"])
				save.call()
				_refresh(), not Gear.can_make(world, which, builder.money)])
		return acts
	if b is RodeoArena or b is Watchtower or b is Kennel:
		return [["رنچ", "star", _open_board.bind("progress")]]
	return []


## A sale made on this board: a notice, the save, the buttons again.
func _sold(msg: String) -> void:
	if msg != "" and boards.has("herd"):
		boards.herd.notify(msg)
	save.call()
	_refresh()


func _refund(b: Building) -> int:
	return int(_entry(b)[2] * 0.5)


## Pays for the next level and puts the building into the builders' hands: scaffolding goes up round
## the bigger footprint, and when the work is done the bigger building stands in its place.
func _upgrade(cost: int) -> void:
	if builder.money < cost or not _room(_b):
		return
	builder.add_money(-cost, "build")
	builder.start_work(_b, true)
	save.call()
	_refresh()


func _move() -> void:
	var b := _b
	close()
	builder.move(b)


func _knock_down() -> void:
	if _b == null or not is_instance_valid(_b):
		return
	var b := _b
	close()
	builder.occupied.erase(b.work_rect if b.work_left > 0.0 and b.upgrading else b.world_footprint())
	builder.add_money(_refund(b), "decor" if b is Decor else "build")
	world.remove_child(b)  # off the ranch right away, so the save and the herd don't see it
	b.queue_free()
	progress._apply()
	save.call()
