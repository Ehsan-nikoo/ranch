## The sheepfold: a fenced field with a low lean-to shed where a little flock grazes. Their fleece
## grows back over a couple of days; once it's thick you shear them from its board, and the wool goes
## to town (or to the town's orders). Bigger levels: more sheep and a faster-growing fleece.
## Front faces +Z.
class_name SheepPen
extends Building

const HX := 5.5
const HZ := 4.0
const GROW_HOURS := 48.0      # game hours from shorn to a full fleece
const WOOL := 30              # dollars a bale of wool in town

static var day: DayCycle
static var builder: Builder

var wool := 0                 # bales shorn, waiting to be sold
var fleece := 0.5             # 0..1: how thick it's grown back
var _last := -1.0
var _flock: Critters


func upgrades() -> Array:
	return [2000, 4000]


func upgrade_text() -> String:
	return "گوسفند بیشتر و پشم تندتر درمیاد"


func _foot() -> Rect2:
	return Rect2(-HX - 0.4, -HZ - 0.4, HX * 2 + 0.8, HZ * 2 + 0.8)


func flock() -> int:
	return 4 + 2 * (level - 1)


func extra() -> Array:
	return [wool, fleece]


func load_extra(v: Variant) -> void:
	if v is Array and v.size() >= 2:
		wool = int(v[0])
		fleece = float(v[1])


func _ready() -> void:
	_pen(Vector3.ZERO, HX, HZ, wood, 2.0, 1.2)
	# a lean-to shed along the back fence
	var w := 2.6
	for x in [-w, w]:
		_box(Vector3(0.14, 2.0, 0.14), Vector3(x, 1.0, -HZ + 0.3), wood)
		_box(Vector3(0.14, 1.5, 0.14), Vector3(x, 0.75, -HZ + 2.0), wood)
	_box(Vector3(w * 2, 1.9, 0.1), Vector3(0, 0.95, -HZ + 0.25), siding)
	var st := _st()
	_slab(st, Vector3(0, 2.05, -HZ), Vector3(0, 1.55, -HZ + 2.3), Vector3(w + 0.2, 0, 0), roof.get_meta("tile"))
	_commit(st, roof)
	_box(Vector3(1.8, 0.4, 0.5), Vector3(HX - 1.6, 0.2, -HZ + 0.8), _straw())  # hay rack
	_box(Vector3(1.4, 0.3, 0.45), Vector3(-HX + 1.4, 0.15, HZ - 0.8), steel)  # trough
	_box(Vector3(1.25, 0.02, 0.32), Vector3(-HX + 1.4, 0.29, HZ - 0.8), water)
	if level >= 3:  # a shearing bench and wool sacks
		_box(Vector3(1.2, 0.5, 0.7), Vector3(HX + 1.0, 0.25, 0.0), wood)
		for k in 3:
			_box(Vector3(0.5, 0.7, 0.5), Vector3(HX + 1.0 + (k - 1) * 0.55, 0.35, 1.0), _plain(Color(0.9, 0.86, 0.76), 1.0))
	MeshMerge.boxes(self)
	_flock = Critters.new()
	_flock.beast = "sheep"
	_flock.legs = 0.28
	_flock.count = flock()
	_flock.area = Critters.scaled(Rect2(-HX + 0.8, -HZ + 2.6, HX * 2 - 1.6, HZ * 2 - 3.2), scale)
	_flock.walk = 0.35
	_flock.scale = Vector3.ONE / scale
	add_child(_flock)
	_look()


## Shorn sheep look thin and pale; a full fleece is round and creamy.
func _look() -> void:
	if _flock:
		for k in _flock.get_children():
			k.scale = Vector3(0.82 + 0.18 * fleece, 0.9 + 0.1 * fleece, 0.9 + 0.1 * fleece)


func _process(_delta: float) -> void:
	if day == null or not works():
		return
	var now := day.day * 24.0 + day.hour
	if _last < 0.0:
		_last = now
	var hours := clampf(now - _last, 0.0, 24.0 * 30.0)
	_last = now
	if fleece < 1.0 and hours > 0.0:
		var was := fleece
		fleece = minf(1.0, fleece + hours / GROW_HOURS * (1.0 + 0.3 * (level - 1)) * (1.25 if day.season() == DayCycle.WINTER else 1.0))
		if snappedf(was, 0.1) != snappedf(fleece, 0.1):
			_look()


func can_shear() -> bool:
	return fleece >= 0.6


## Cuts the fleece: a bale a sheep for a full coat, less for a thin one.
func shear() -> int:
	if not can_shear():
		return 0
	var n := int(roundf(flock() * fleece))
	wool += n
	fleece = 0.0
	_look()
	Sfx.at("saw", global_position, -10.0)
	return n


func sell_all() -> String:
	if wool <= 0:
		return ""
	var cash := wool * WOOL
	var n := wool
	wool = 0
	builder.add_money(cash, "dairy")
	Sfx.play("coin")
	return "%s بسته پشم فروختی:  %s+ دلار" % [UiTheme.fa(n), UiTheme.fa(cash)]


func status() -> String:
	var s := "%s تا گوسفند. پشمشون %s درصد دراومده. پشم چیده‌شده: %s بسته." % [UiTheme.fa(flock()), UiTheme.fa(int(fleece * 100)), UiTheme.fa(wool)]
	if not can_shear():
		s += "\nوقتی پشمشون بیشتر از ۶۰ درصد شد، می‌تونی بچینی."
	return s
