## The hen house: a little red coop on legs with a ramp, nesting boxes and a wire run where the hens
## peck about. They lay all day long (not so much in winter); you collect the eggs from its board and
## sell them, or keep them for the town's orders. Bigger levels: more hens and a bigger egg basket.
## Front faces +Z.
class_name Coop
extends Building

const HX := 3.4
const HZ := 2.6
const PER_HEN := 0.9          # eggs a hen lays a game day
const SEASON := [1.2, 1.0, 0.8, 0.45]
const EGG := 6                # dollars an egg in town

static var day: DayCycle
static var builder: Builder

var eggs := 0                 # collected, in the basket
var laid := 0.0               # in the nests, waiting to be collected
var _last := -1.0
var _flock: Critters


func upgrades() -> Array:
	return [1200, 2500]


func upgrade_text() -> String:
	return "مرغ‌های بیشتر و سبد تخم‌مرغ بزرگ‌تر"


func _foot() -> Rect2:
	return Rect2(-HX - 0.4, -HZ - 0.4, HX * 2 + 0.8, HZ * 2 + 0.8)


func hens() -> int:
	return 6 + 3 * (level - 1)


func cap() -> int:
	return 40 + 30 * (level - 1)


func extra() -> Array:
	return [eggs, laid]


func load_extra(v: Variant) -> void:
	if v is Array and v.size() >= 2:
		eggs = int(v[0])
		laid = float(v[1])


func _ready() -> void:
	_box(Vector3(HX * 2, 0.06, HZ * 2), Vector3(0, 0.03, 0), _mud())
	var wire := _plain(Color(0.62, 0.62, 0.6), 0.6, 0.5)
	_pen(Vector3.ZERO, HX, HZ, wire, 1.4, 1.2)
	# the coop on legs at the back, with a ramp down into the run
	var at := Vector3(-HX + 1.4, 0, -HZ + 1.1)
	for x in [-0.8, 0.8]:
		for z in [-0.6, 0.6]:
			_box(Vector3(0.12, 0.7, 0.12), at + Vector3(x, 0.35, z), wood)
	_box(Vector3(1.9, 1.1, 1.5), at + Vector3(0, 1.25, 0), red)
	for s in [-1.0, 1.0]:
		_box(Vector3(1.15, 0.08, 1.8), at + Vector3(0.48 * s, 2.05, 0), roof, Vector3(0, 0, -0.5 * s))
	_box(Vector3(0.36, 0.42, 0.04), at + Vector3(0.45, 1.05, 0.76), glass)  # the little door
	_box(Vector3(0.36, 0.05, 1.1), at + Vector3(0.45, 0.4, 1.2), wood, Vector3(0.62, 0, 0))  # ramp
	_box(Vector3(0.5, 0.3, 0.6), at + Vector3(-1.2, 1.0, 0), wood)  # nesting boxes stuck on the side
	_box(Vector3(1.9, 0.04, 0.04), at + Vector3(0, 1.35, 0.77), white)
	# a feeder and a water dish
	_cyl(0.3, 0.25, Vector3(HX - 1.2, 0.12, -HZ + 1.0), steel, 12)
	_cyl(0.28, 0.03, Vector3(HX - 1.2, 0.26, -HZ + 1.0), _plain(Color(0.85, 0.75, 0.4), 1.0), 12)
	_cyl(0.32, 0.08, Vector3(HX - 0.9, 0.04, HZ - 0.9), steel, 12)
	_cyl(0.28, 0.02, Vector3(HX - 0.9, 0.08, HZ - 0.9), water, 12)
	if level >= 2:  # a second, bigger coop
		var b := Vector3(HX - 1.4, 0, -HZ + 1.1)
		_box(Vector3(1.6, 1.2, 1.4), b + Vector3(0, 0.9, 0), white)
		for s in [-1.0, 1.0]:
			_box(Vector3(1.0, 0.08, 1.7), b + Vector3(0.42 * s, 1.75, 0), roof, Vector3(0, 0, -0.5 * s))
		_box(Vector3(0.4, 0.5, 0.04), b + Vector3(0, 0.6, 0.71), glass)
	if level >= 3:  # straw bales and an egg cart by the gate
		_box(Vector3(0.9, 0.45, 0.5), Vector3(-HX + 0.8, 0.23, HZ - 0.6), _straw())
		_box(Vector3(1.0, 0.1, 0.6), Vector3(HX + 0.9, 0.55, 1.0), wood)
		for z in [0.75, 1.25]:
			_cyl(0.3, 0.06, Vector3(HX + 0.9, 0.3, z), wood, 10).rotation.x = PI * 0.5
	MeshMerge.boxes(self)
	_flock = Critters.new()
	_flock.beast = "hen"
	_flock.first = "rooster"
	_flock.count = hens()
	_flock.area = Critters.scaled(Rect2(-HX + 0.5, -HZ + 2.2, HX * 2 - 1.0, HZ * 2 - 2.7), scale)
	_flock.walk = 0.55
	_flock.hop = 0.05
	_flock.scale = Vector3.ONE / scale  # bigger coop, not bigger hens
	add_child(_flock)


func _process(_delta: float) -> void:
	if day == null or not works():
		return
	var now := day.day * 24.0 + day.hour
	if _last < 0.0:
		_last = now
	var hours := clampf(now - _last, 0.0, 24.0 * 30.0)
	_last = now
	laid = minf(laid + hens() * PER_HEN * SEASON[day.season()] * hours / 24.0, float(cap()))


func can_collect() -> bool:
	return int(laid) > 0 and eggs < cap()


func collect() -> int:
	var n := mini(int(laid), cap() - eggs)
	eggs += n
	laid -= n
	return n


func sell_all() -> String:
	if eggs <= 0:
		return ""
	var cash := eggs * EGG
	var n := eggs
	eggs = 0
	builder.add_money(cash, "dairy")
	Sfx.play("coin")
	return "%s تا تخم‌مرغ فروختی:  %s+ دلار" % [UiTheme.fa(n), UiTheme.fa(cash)]


func status() -> String:
	return "%s تا مرغ. تو لونه‌ها %s تا تخم‌مرغه که جمعش کنی؛ تو سبد %s از %s تا.\nمرغ‌ها زمستون کمتر تخم می‌ذارن." % [UiTheme.fa(hens()), UiTheme.fa(int(laid)), UiTheme.fa(eggs), UiTheme.fa(cap())]
