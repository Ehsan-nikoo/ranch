## Riding gear the blacksmith makes from the tannery's leather: a saddle (your horse goes faster,
## in the saddle round the ranch and in the town's race) and a bridle (it keeps its breath longer in
## a race and turns quicker). Three grades of each, one after the other. Static so the ride and the
## race can read it from anywhere; saved with the ranch.
class_name Gear
extends RefCounted

# grade: name, leather rolls, dollars
const SADDLE := [["زین ساده", 2, 250], ["زین خوب", 4, 600], ["زین استادکار", 6, 1200]]
const BRIDLE := [["یراق ساده", 1, 150], ["یراق خوب", 3, 400], ["یراق استادکار", 5, 900]]

static var saddle := 0       # 0 = none yet
static var bridle := 0


static func reset() -> void:
	saddle = 0
	bridle = 0


## How much faster the ride round the ranch gallops.
static func ride_mul() -> float:
	return 1.0 + 0.08 * saddle


## Added to your horse's pace in a race.
static func race_pace() -> float:
	return 0.22 * saddle


## Breath used in a race is this much of the usual.
static func race_drain() -> float:
	return 1.0 - 0.08 * bridle


static func next(which: String) -> Array:
	var lv := saddle if which == "saddle" else bridle
	var list: Array = SADDLE if which == "saddle" else BRIDLE
	return list[lv] if lv < list.size() else []


## Leather rolls ready in the ranch's tanneries.
static func leather_in(world: Node) -> int:
	var n := 0
	for b in world.get_children():
		if b is Tannery and b.works():
			n += b.leather
	return n


static func can_make(world: Node, which: String, money: int) -> bool:
	var n := next(which)
	return not n.is_empty() and leather_in(world) >= n[1] and money >= n[2]


## Makes the next grade: takes the leather and the money; returns what was made, or "".
static func make(world: Node, which: String, builder: Builder) -> String:
	if not can_make(world, which, builder.money):
		return ""
	var n := next(which)
	var left: int = n[1]
	for b in world.get_children():
		if left > 0 and b is Tannery and b.works():
			var t := mini(left, b.leather)
			b.leather -= t
			left -= t
	builder.add_money(-int(n[2]), "horses")
	if which == "saddle":
		saddle += 1
	else:
		bridle += 1
	Sfx.play("anvil")
	return n[0]


static func text() -> String:
	var s := "زین: %s.  یراق: %s." % [SADDLE[saddle - 1][0] if saddle > 0 else "نداری", BRIDLE[bridle - 1][0] if bridle > 0 else "نداری"]
	return s


static func to_save() -> Array:
	return [saddle, bridle]


static func from_save(v: Variant) -> void:
	reset()
	if v is Array and v.size() >= 2:
		saddle = clampi(int(v[0]), 0, SADDLE.size())
		bridle = clampi(int(v[1]), 0, BRIDLE.size())
