## The tannery: the hide of every head of cattle you sell comes back here, is soaked in the vats and
## stretched on frames, and turns into leather to sell in town. A plank shed with hides drying on
## frames out front and two tanning vats. Bigger levels: quicker tanning and dearer leather.
## Front faces +Z.
class_name Tannery
extends Building

const W := 3.2
const D := 2.4
const HOURS := 5.0          # game hours to tan one hide
const LEATHER := 70         # dollars a roll at level 1
const MAX_HIDES := 40

static var builder: Builder
static var day: DayCycle
static var notify: Callable

var hides := 0
var leather := 0
var _work := 0.0            # game hours into the hide being tanned
var _last := -1.0


func upgrades() -> Array:
	return [2000, 4000]


func upgrade_text() -> String:
	return "چرم تندتر درست می‌شه و گرون‌تر فروش می‌ره"


func _foot() -> Rect2:
	return Rect2(-W - 0.6, -D - 0.6, W * 2 + 1.2, D * 2 + 4.0)


func price() -> int:
	return LEATHER + 15 * (level - 1)


func extra() -> Array:
	return [hides, leather, _work]


func load_extra(v: Variant) -> void:
	if v is Array and v.size() >= 3:
		hides = int(v[0])
		leather = int(v[1])
		_work = float(v[2])


## The first working tannery on the ranch (the hides go there), or null.
static func first(world: Node) -> Tannery:
	for n in world.get_children():
		if n is Tannery and n.works():
			return n
	return null


func _ready() -> void:
	_gabled(W, D, 2.8, 3.9, 0.35, wood, true)
	_box(Vector3(W * 2 + 0.3, 0.3, D * 2 + 0.3), Vector3(0, 0.1, 0), stone)
	_box(Vector3(1.6, 2.1, 0.08), Vector3(0, 1.05, D + 0.03), _plain(Color(0.25, 0.15, 0.08), 0.9))
	var hide := _plain(Color(0.55, 0.36, 0.2), 0.95)
	var pale := _plain(Color(0.78, 0.62, 0.42), 0.95)
	# hides stretched on frames out front
	for i in 2 + level:
		var x := -W + 0.9 + i * 1.6
		var z := D + 2.4
		for sx in [-0.65, 0.65]:
			_box(Vector3(0.1, 1.9, 0.1), Vector3(x + sx, 0.95, z), wood)
		_box(Vector3(1.4, 0.08, 0.08), Vector3(x, 1.85, z), wood)
		_box(Vector3(1.1, 1.3, 0.04), Vector3(x, 1.1, z), hide if i % 2 == 0 else pale, Vector3(0, 0, 0.06 * (i - 1)))
	# two vats by the wall
	_cyl(0.7, 0.9, Vector3(W + 1.0, 0.45, 0.8), wood, 16)
	_cyl(0.62, 0.04, Vector3(W + 1.0, 0.88, 0.8), _plain(Color(0.3, 0.18, 0.08), 0.2), 16)
	_cyl(0.6, 0.8, Vector3(W + 1.0, 0.4, -0.9), wood, 16)
	_cyl(0.52, 0.04, Vector3(W + 1.0, 0.78, -0.9), _plain(Color(0.45, 0.4, 0.3), 0.2), 16)
	if level >= 3:  # leather rolls stacked by the door
		for k in 4:
			_cyl(0.18, 0.9, Vector3(-W + 0.4 + (k % 2) * 0.4, 0.2 + (k / 2) * 0.35, D + 0.6), hide, 10).rotation.z = PI * 0.5
	MeshMerge.boxes(self)


func _process(_delta: float) -> void:
	if day == null or not works():
		return
	var now := day.day * 24.0 + day.hour
	if _last < 0.0:
		_last = now
	var hours := clampf(now - _last, 0.0, 24.0 * 30.0)
	_last = now
	if hides <= 0 or hours <= 0.0:
		_work = 0.0
		return
	_work += hours * (1.0 + 0.4 * (level - 1))
	var was := leather
	while _work >= HOURS and hides > 0:
		_work -= HOURS
		hides -= 1
		leather += 1
	if leather > was and hides == 0 and notify.is_valid():
		notify.call("همه‌ی پوست‌ها تو دباغی چرم شدن؛ %s تا چرم آماده‌ی فروشه" % UiTheme.fa(leather))


## Hides from cattle just sold come in here.
func add_hides(n: int) -> void:
	hides = mini(hides + n, MAX_HIDES)


func sell_all() -> String:
	if leather <= 0:
		return ""
	var cash := leather * price()
	var n := leather
	leather = 0
	builder.add_money(cash, "dairy")
	Sfx.play("coin")
	return "%s تا چرم فروختی:  %s+ دلار" % [UiTheme.fa(n), UiTheme.fa(cash)]


func status() -> String:
	var s := "پوست تو حوضچه‌ها: %s تا.  چرم آماده: %s تا (هر کدوم %s دلار)." % [UiTheme.fa(hides), UiTheme.fa(leather), UiTheme.fa(price())]
	if hides > 0:
		s += "\nهر پوست حدود %s ساعت طول می‌کشه تا چرم بشه." % UiTheme.fa(ceili(HOURS / (1.0 + 0.4 * (level - 1))))
	else:
		s += "\nهر گاوی که بفروشی، پوستش میاد اینجا."
	return s
