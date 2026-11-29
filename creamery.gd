## The dairy: once a day the breeding cows are milked into its tank, and the milk is made into
## cheese or butter, one batch at a time, to sell in town (raw milk sells too, for less).
## A little whitewashed house with a blue door, milk cans by the step and a cheese-shaped sign.
## Bigger levels: a bigger tank, more milk from each cow and quicker batches. Front faces +Z.
class_name Creamery
extends Building

const W := 3.0
const D := 2.4
const EAVE := 2.8
const RIDGE := 4.2
# a batch: name, cans of milk it takes, game hours, price of what comes out
const MAKE := {cheese = ["پنیر", 4, 6.0, 85], butter = ["کره", 3, 3.0, 50]}
const MILK_PRICE := 12

static var herd: Herd
static var builder: Builder
static var day: DayCycle
static var notify: Callable

var milk := 0               # cans in the tank
var cheese := 0
var butter := 0
var job := ""               # the batch going now: "cheese", "butter" or ""
var job_left := 0.0         # game hours
var milked := -1            # the day the cows were last milked
var _last := -1.0


func upgrades() -> Array:
	return [2500, 5000]


func upgrade_text() -> String:
	return "تانک بزرگ‌تر، شیر بیشتر از هر گاو و درست کردن تندتر"


func _foot() -> Rect2:
	return Rect2(-W - 0.6, -D - 0.6, W * 2 + 1.2, D * 2 + 2.6)


func cap() -> int:
	return 30 + 20 * (level - 1)


func extra() -> Array:
	return [milk, cheese, butter, job, job_left, milked]


func load_extra(v: Variant) -> void:
	if v is Array and v.size() >= 6:
		milk = int(v[0])
		cheese = int(v[1])
		butter = int(v[2])
		job = str(v[3])
		job_left = float(v[4])
		milked = int(v[5])


func _ready() -> void:
	var wash := siding  # whitewashed boards
	var blue := _plain(Color(0.2, 0.36, 0.55), 0.7)
	_gabled(W, D, EAVE, RIDGE, 0.4, wash, false)
	_box(Vector3(W * 2 + 0.3, 0.3, D * 2 + 0.3), Vector3(0, 0.1, 0), stone)
	_box(Vector3(1.0, 2.0, 0.08), Vector3(0, 1.0, D + 0.03), blue)
	_box(Vector3(2.0, 0.18, 1.0), Vector3(0, 0.1, D + 0.5), stone)  # the step
	for x in [-W * 0.6, W * 0.6]:
		_window(Vector3(x, 1.6, D), Vector3(0, 0, 1), white, blue)
	# the sign: a round yellow cheese with a wedge cut out, on a board over the door
	_box(Vector3(1.6, 0.7, 0.08), Vector3(0, 3.35, D + 0.1), wood)
	_cyl(0.28, 0.1, Vector3(-0.35, 3.35, D + 0.16), _plain(Color(0.95, 0.78, 0.3), 0.6), 16).rotation.x = PI * 0.5
	_cyl(0.28, 0.1, Vector3(0.35, 3.35, D + 0.16), _plain(Color(0.98, 0.95, 0.85), 0.6), 16).rotation.x = PI * 0.5
	# milk cans by the step
	for i in 3 + level:
		var x := W - 0.4 - i * 0.55
		_cyl(0.2, 0.62, Vector3(x, 0.31, D + 1.4), steel, 12)
		_cyl(0.12, 0.14, Vector3(x, 0.69, D + 1.4), steel, 10)
	if level >= 2:  # a cool room on the side for the cheese
		var room := _wing(Vector3(-W - 1.6, 0, -0.4), 1.5, 1.8, 2.3, 3.2, wash)
		room._box(Vector3(0.9, 1.8, 0.08), Vector3(0, 0.9, 1.84), blue)
		MeshMerge.boxes(room)
	if level >= 3:  # a milk churn cart
		_box(Vector3(1.6, 0.12, 1.0), Vector3(W + 1.6, 0.55, 0.5), wood)
		for z in [0.0, 1.0]:
			_cyl(0.4, 0.08, Vector3(W + 1.6, 0.4, z), wood, 12).rotation.x = PI * 0.5
		for k in 3:
			_cyl(0.18, 0.6, Vector3(W + 1.1 + k * 0.5, 0.92, 0.5), steel, 12)
	MeshMerge.boxes(self)


func _process(_delta: float) -> void:
	if day == null or not works():
		return
	var now := day.day * 24.0 + day.hour
	if _last < 0.0:
		_last = now
	var hours := clampf(now - _last, 0.0, 24.0 * 30.0)
	_last = now
	if job != "" and hours > 0.0:
		job_left -= hours * (1.0 + 0.3 * (level - 1))
		if job_left <= 0.0:
			if job == "cheese":
				cheese += 1
			else:
				butter += 1
			if notify.is_valid():
				notify.call("یه %s تو لبنیاتی آماده شد" % MAKE[job][0])
			job = ""
			job_left = 0.0


## Cans the cows give this morning: one from each healthy grown breeding cow, more at a bigger dairy.
func milk_today() -> int:
	var n := herd.of_kind(Herd.BREEDER).filter(func(c): return c.sick < 0.0 and c.weight >= Herd.KEEP_KG).size()
	return int(n * (1.0 + 0.25 * (level - 1)))


func can_milk() -> bool:
	return milked != day.day and milk_today() > 0 and milk < cap()


func do_milk() -> int:
	if not can_milk():
		return 0
	var got := mini(milk_today(), cap() - milk)
	milk += got
	milked = day.day
	return got


func can_make(what: String) -> bool:
	return job == "" and milk >= MAKE[what][1]


func make(what: String) -> void:
	if not can_make(what):
		return
	milk -= MAKE[what][1]
	job = what
	job_left = MAKE[what][2]


func worth() -> int:
	return cheese * MAKE.cheese[3] + butter * MAKE.butter[3] + milk * MILK_PRICE


## Everything in the dairy to town: cheese, butter and the milk left in the tank.
func sell_all() -> String:
	var cash := worth()
	if cash <= 0:
		return ""
	var parts := []
	if cheese > 0:
		parts.append("%s تا پنیر" % UiTheme.fa(cheese))
	if butter > 0:
		parts.append("%s تا کره" % UiTheme.fa(butter))
	if milk > 0:
		parts.append("%s قوطی شیر" % UiTheme.fa(milk))
	cheese = 0
	butter = 0
	milk = 0
	builder.add_money(cash, "dairy")
	Sfx.play("coin")
	return "%s رو فروختی:  %s+ دلار" % ["، ".join(parts), UiTheme.fa(cash)]


func status() -> String:
	var s := "شیر تو تانک: %s از %s قوطی.  پنیر: %s،  کره: %s" % [UiTheme.fa(milk), UiTheme.fa(cap()), UiTheme.fa(cheese), UiTheme.fa(butter)]
	if job != "":
		s += "\nداره %s درست می‌کنه؛ حدود %s ساعت دیگه آماده‌ست." % [MAKE[job][0], UiTheme.fa(ceili(job_left / (1.0 + 0.3 * (level - 1))))]
	if milked == day.day:
		s += "\nامروز گاوها رو دوشیدی؛ فردا دوباره."
	elif milk_today() == 0:
		s += "\nگاو مادرِ سالم و بزرگ نداری که شیر بده."
	else:
		s += "\nامروز %s قوطی شیر می‌دن." % UiTheme.fa(milk_today())
	return s
