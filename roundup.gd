## Round-up, from the saddle: some of your cows have wandered off across the prairie, and you ride
## out and drive them back to the ring in front of the barn before the time runs out. Cows shy away
## from the horse (see Ride), so you come at them from the far side. Once a game day there's a prize
## for each cow brought home, and more for bringing them all in with time to spare.
class_name Roundup
extends CanvasLayer

const COWS := 8
const TIME := 150.0         # seconds
const RING := 7.5           # meters: a cow this close to the middle is home
const NEAR := 30.0          # the strays start at least this far off
const FAR := 62.0
const PER_COW := 40
const PER_SEC := 3          # for every second left when they're all home
const REP := 4.0

var ride: Ride
var herd: Herd
var land: Land
var builder: Builder
var day: DayCycle
var progress: Progress
var notify: Callable
var done_day := -1          # the game day the prize was last paid
var best := 0.0             # quickest full round-up, seconds
var t := -1.0               # seconds left; < 0 = not going
var _home := Vector3.ZERO
var _cows: Array = []
var _ring: MeshInstance3D
var _flags: Array[MeshInstance3D] = []
var _flag_mesh: Mesh
var _flag_mat := StandardMaterial3D.new()
var _board: PanelContainer
var _arrow: MeshInstance3D     # over the horse, pointing at the nearest stray
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 2
	_rng.randomize()
	_board = UiTheme.plank(26, Control.PRESET_CENTER_TOP)
	_board.offset_top = 112
	_board.visible = false
	add_child(_board)
	var tm := TorusMesh.new()
	tm.inner_radius = RING - 0.25
	tm.outer_radius = RING + 0.25
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.85, 0.3, 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.material = m
	_ring = MeshInstance3D.new()
	_ring.mesh = tm
	_ring.scale = Vector3(1.0, 0.15, 1.0)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 0.35
	cm.height = 0.7
	_flag_mesh = cm
	var am := CylinderMesh.new()
	am.top_radius = 0.0
	am.bottom_radius = 0.38
	am.height = 1.7
	am.radial_segments = 4
	_arrow = MeshInstance3D.new()
	_arrow.mesh = am
	_arrow.material_override = _flag_mat
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow.visible = false
	_flag_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flag_mat.albedo_color = Color(1.0, 0.3, 0.15)
	ride.closed.connect(func(): if going(): _end(false))


func going() -> bool:
	return t >= 0.0


## Where they're driven to: in front of the barn's door, or the house, or the yard.
func _spot() -> Vector3:
	var w := builder.world
	for kind in [Barn, Corral, RanchHouse, Manor]:
		for b in w.get_children():
			if is_instance_of(b, kind) and b.works():
				var f: Rect2 = b._foot()
				var p: Vector3 = b.to_global(Vector3(f.get_center().x, 0, f.end.y + RING + 1.5))
				p.y = 0.0
				if land.is_open(p):
					return p
	return Vector3(-10, 0, 14)


func start() -> void:
	if going() or not ride.is_open():
		return
	var pick := herd.alive().filter(func(c): return not c.get("inside", false) and not c.has("labour") and c.weight >= 150.0)
	if pick.size() < 3:
		ride._say("برای جمع کردن گله دست کم ۳ تا گاو بیرون از طویله لازمه", 4.0)
		return
	pick.shuffle()
	_cows = pick.slice(0, COWS)
	_home = _spot()
	var ang := _rng.randf() * TAU
	for c in _cows:  # scattered out over the prairie, a few here and a few there
		var placed := false
		for k in 50:
			var a := ang + _rng.randf_range(-1.6, 1.6)
			var r := _rng.randf_range(NEAR, FAR)
			var q := _home + Vector3(sin(a), 0, cos(a)) * r
			if land.is_open(q) and not herd._blocked(q):
				c.pos = q
				placed = true
				break
		if not placed:
			c.pos = herd.free_spot(_home + Vector3(NEAR, 0, 0), 10.0)
		c.held = true            # Herd leaves her be while this goes on
		c.state = Herd.GRAZE
		c.walk = 0.0
	_ring.position = _home + Vector3(0, 0.05, 0)
	if _ring.get_parent() == null:
		builder.world.add_child(_ring)
	_ring.visible = true
	if _arrow.get_parent() == null:
		builder.world.add_child(_arrow)
	for f in _flags:
		f.queue_free()
	_flags.clear()
	for c in _cows:
		var mi := MeshInstance3D.new()
		mi.mesh = _flag_mesh
		mi.material_override = _flag_mat
		mi.rotation.x = PI  # point down at the cow
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		builder.world.add_child(mi)
		_flags.append(mi)
	if ride._horse:  # you start in the ring, facing out toward them
		ride._horse.position = _home
		ride._heading = ang
		ride.speed = 0.0
	t = TIME
	Sfx.play("whistle")
	ride._say("گاوها پخش شدن! برو پشتشون و هلشون بده سمت حلقه‌ی زرد جلوی طویله.\nاز اون طرف برو سمتشون؛ از اسب فرار می‌کنن.", 7.0)
	_show()


func _process(delta: float) -> void:
	if not going():
		return
	t -= delta
	var home := 0
	var tk := Time.get_ticks_msec() / 1000.0
	for i in _cows.size():
		var c: Dictionary = _cows[i]
		if not c in herd.cows or c.has("dying"):
			_flags[i].visible = false
			continue
		var d: Vector3 = c.pos - _home
		d.y = 0.0
		if d.length() < RING:
			if not c.get("penned", false):
				c.penned = true   # home: the horse doesn't scare her out again
				Sfx.play("ding", -10.0)
			home += 1
			_flags[i].visible = false
		else:
			_flags[i].visible = true
			_flags[i].position = c.pos + Vector3(0, 3.2 + sin(tk * 4.0 + i) * 0.25, 0)
	_show(home)
	_point()
	if home >= _cows.filter(func(c): return c in herd.cows and not c.has("dying")).size():
		_end(true)
	elif t <= 0.0:
		_end(false)


## The arrow over the horse turns to the nearest cow still out.
func _point() -> void:
	var hp: Vector3 = ride._horse.position if ride._horse else Vector3.INF
	var best := Vector3.INF
	for c in _cows:
		if c.get("penned", false) or not c in herd.cows:
			continue
		if best == Vector3.INF or hp.distance_to(c.pos) < hp.distance_to(best):
			best = c.pos
	_arrow.visible = best != Vector3.INF and hp != Vector3.INF and hp.distance_to(best) > 9.0
	if _arrow.visible:
		var d := best - hp
		_arrow.basis = Basis(Vector3.UP, atan2(d.x, d.z)) * Basis(Vector3.RIGHT, PI * 0.5)
		_arrow.position = hp + Vector3(0, 3.8, 0) + Vector3(d.x, 0, d.z).normalized() * 1.6


func _show(home := 0) -> void:
	var s := int(ceilf(maxf(t, 0.0)))
	(_board.get_child(0) as Label).text = "گاوهای برگشته: %s از %s     وقت: %s:%s" % [UiTheme.fa(home), UiTheme.fa(_cows.size()), UiTheme.fa(s / 60), UiTheme.fa("%02d" % (s % 60))]
	_board.offset_left = 0
	_board.offset_right = 0
	_board.visible = true


func _end(all_in: bool) -> void:
	var home := _cows.filter(func(c): return c.get("penned", false)).size()
	for c in _cows:
		c.erase("held")
		c.erase("penned")
	_cows = []
	var left := maxf(t, 0.0)
	t = -1.0
	_ring.visible = false
	_arrow.visible = false
	for f in _flags:
		f.queue_free()
	_flags.clear()
	_board.visible = false
	var msg := ""
	if day.day != done_day and home > 0:
		done_day = day.day
		var cash := home * PER_COW + (int(left) * PER_SEC if all_in else 0)
		builder.add_money(cash, "prize")
		if all_in:
			progress.add(REP)
		msg = "%s تا گاو رو برگردوندی: %s+ دلار" % [UiTheme.fa(home), UiTheme.fa(cash)]
		Sfx.play("coin")
	elif home > 0:
		msg = "%s تا گاو رو برگردوندی. جایزه‌ی امروز رو قبلاً گرفتی؛ فردا دوباره" % UiTheme.fa(home)
	if all_in:
		var took := TIME - left
		if best <= 0.0 or took < best:
			best = took
			msg += "؛ رکورد تازه: %s ثانیه!" % UiTheme.fa(int(took))
		Sfx.play("cheer")
	if msg != "":
		if ride.is_open():
			ride._say(("همه‌ی گله برگشت! " if all_in else "وقت تموم شد. ") + msg, 6.0)
		elif notify.is_valid():
			notify.call(msg)


func to_save() -> Dictionary:
	return {day = done_day, best = best}


func from_save(d: Dictionary) -> void:
	done_day = int(d.get("day", -1))
	best = float(d.get("best", 0.0))
