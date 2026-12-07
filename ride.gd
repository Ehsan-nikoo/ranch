## Riding your own horse round the ranch: the camera sits behind the saddle, a stick bottom-left
## steers (up to go, sideways to turn) and holding «تاخت» bottom-right gallops. Cows shy away from the
## horse, so a stray can be pushed back to the herd, and every day three golden horseshoes lie
## somewhere on your land to be picked up from the saddle.
class_name Ride
extends CanvasLayer

signal closed

const WALK := 4.5          # m/s, trotting
const GALLOP := 10.0       # m/s, holding «تاخت»
const BACK := 1.6          # m/s, stepping back
const TURN := 1.9          # rad/s at a standstill; a bit less at a gallop
const SHY := 8.0           # cows within this many meters move away from the horse
const SHOES := 3           # golden horseshoes a day
const SHOE_PRIZE := 60
const STICK_R := 120.0     # the stick's reach on screen, px

static var on := false     # riding now: taps on the ground don't open buildings meanwhile

var rig: CameraRig
var herd: Herd
var day: DayCycle
var land: Land
var builder: Builder
var horses: Horses
var notify: Callable
var save: Callable
var on_photo: Callable     # photo mode, from the saddle
var on_roundup: Callable   # round the herd up (Roundup), from the saddle
var ride_id := -1          # the horse picked on the horses' board to ride; -1 = your best
var horse: Dictionary = {} # the one under you now ({} = a plain bay of no one's)
var shoes: Array = []      # [x, z] still lying on the ranch today
var shoes_day := -1
var found_today := 0

var speed := 0.0
var _horse: Cowboy
var _heading := 0.0
var _stick := Vector2.ZERO          # -1..1; y < 0 is forward
var _stick_touch := -2              # touch index on the stick (-1 = the mouse), -2 = none
var _gallop_touch := -2
var _keys := Vector2.ZERO           # desktop testing: arrow keys / WASD
var _pad: Control
var _gallop_btn: Control
var _bar := HBoxContainer.new()
var _hint: PanelContainer
var _hint_t := 0.0
var _count: PanelContainer
var _shoe_nodes: Array[Node3D] = []
var _shoe_mesh: Mesh
var _shoe_mat := StandardMaterial3D.new()
var _keep := {}                     # the camera before getting in the saddle
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 2
	_rng.randomize()
	_pad = Stick.new()
	_pad.size = Vector2(STICK_R * 2.6, STICK_R * 2.6)
	_pad.anchor_top = 1.0
	_pad.anchor_bottom = 1.0
	_pad.offset_left = 40
	_pad.offset_top = -STICK_R * 2.6 - 40
	_pad.offset_right = 40 + STICK_R * 2.6
	_pad.offset_bottom = -40
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.visible = false
	add_child(_pad)
	_gallop_btn = Stick.new()
	_gallop_btn.round_button = true
	_gallop_btn.text = "تاخت"
	_gallop_btn.anchor_left = 1.0
	_gallop_btn.anchor_right = 1.0
	_gallop_btn.anchor_top = 1.0
	_gallop_btn.anchor_bottom = 1.0
	_gallop_btn.offset_left = -300
	_gallop_btn.offset_right = -60
	_gallop_btn.offset_top = -300
	_gallop_btn.offset_bottom = -60
	_gallop_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gallop_btn.visible = false
	add_child(_gallop_btn)
	_bar.anchor_left = 0.5
	_bar.anchor_right = 0.5
	_bar.anchor_top = 1.0
	_bar.anchor_bottom = 1.0
	_bar.offset_top = -122
	_bar.offset_bottom = -12
	_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_bar.add_theme_constant_override("separation", 24)
	_bar.visible = false
	add_child(_bar)
	_bar.add_child(builder._button(Button.new(), "پیاده شو", close, "cancel"))
	if on_photo.is_valid():
		_bar.add_child(builder._button(Button.new(), "عکس", on_photo, "camera"))
	if on_roundup.is_valid():
		_bar.add_child(builder._button(Button.new(), "جمع کردن گله", on_roundup, "cow"))
	_hint = UiTheme.plank(24, Control.PRESET_CENTER_BOTTOM)  # above «پیاده شو», clear of the notices up top
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.offset_top = -140
	_hint.offset_bottom = -140
	_hint.visible = false
	add_child(_hint)
	_count = UiTheme.plank(24, Control.PRESET_TOP_RIGHT)
	_count.offset_right = -12
	_count.offset_top = 200
	_count.visible = false
	add_child(_count)
	_shoe_mat.albedo_color = Color(1.0, 0.78, 0.25)
	_shoe_mat.metallic = 0.9
	_shoe_mat.roughness = 0.25
	_shoe_mat.emission_enabled = true
	_shoe_mat.emission = Color(1.0, 0.7, 0.2)
	_shoe_mat.emission_energy_multiplier = 0.6
	_shoe_mesh = _horseshoe()


func is_open() -> bool:
	return _bar.visible


## Into the saddle: the horse stands by the camera's spot, facing the way the camera looks.
func open() -> void:
	if is_open():
		return
	on = true
	builder.hide_bar(true)
	_keep = {dist = rig.dist, yaw = rig.yaw}
	_horse = Cowboy.new()
	_horse.skill = Cowboy.OWNER
	horse = _pick_horse()
	_horse.coat = int(horse.get("coat", 0))
	var p := rig.target
	p.y = 0.0
	if not land.is_open(p) or _blocked(p):
		p = _free_near(p)
	_horse.position = p
	_heading = rig.yaw + PI  # the camera looks along -its yaw direction
	_horse.rotation.y = _heading
	builder.world.add_child(_horse)
	speed = 0.0
	_stick = Vector2.ZERO
	_stick_touch = -2
	_gallop_touch = -2
	rig.grab = func(_p: Vector2) -> bool: return true  # one finger never pans while riding
	rig.drag = func(_a: Vector2, _b: Vector2) -> void: pass
	rig.dist = 11.0
	_pad.visible = true
	_gallop_btn.visible = true
	_bar.visible = true
	_say(("سوار «%s» شدی. " % horse.name if not horse.is_empty() else "") + "با دسته‌ی پایین چپ حرکت کن؛ «تاخت» رو نگه دار تا تند بری.\nنعل‌های طلایی رو پیدا کن! هرچی بتازی، اسبت تمرین‌کرده‌تر می‌شه.", 7.0)
	_show_count()
	Sfx.play("whistle", -6.0)


func close() -> void:
	if not is_open():
		return
	on = false
	_pad.visible = false
	_gallop_btn.visible = false
	_bar.visible = false
	_hint.visible = false
	_count.visible = false
	rig.grab = Callable()
	rig.drag = Callable()
	if _horse:
		rig.target = _horse.position
		_horse.queue_free()
		_horse = null
	rig.dist = maxf(float(_keep.get("dist", 30.0)), 24.0)
	speed = 0.0
	builder.hide_bar(false)
	horse = {}
	closed.emit()
	if save.is_valid():
		save.call()


## Into the saddle of this one (from the horses' board).
func ride_horse(h: Dictionary) -> void:
	ride_id = int(h.id)
	if is_open():
		close()
	open()


## The horse you ride: the one you picked, else the best of your own, else {} (a plain bay).
func _pick_horse() -> Dictionary:
	if horses == null:
		return {}
	var ok := horses.list.filter(func(h): return h.age >= Horses.ADULT and not Horses.wild(h))
	for h in ok:
		if int(h.id) == ride_id:
			return h
	var best := {}
	for h in ok:
		if best.is_empty() or h.stars > best.stars or (h.stars == best.stars and Horses.trained(h) > Horses.trained(best)):
			best = h
	return best


func _say(text: String, secs: float) -> void:
	(_hint.get_child(0) as Label).text = text
	_hint.offset_left = 0
	_hint.offset_right = 0
	_hint.offset_top = -140
	_hint.offset_bottom = -140
	_hint.visible = true
	_hint_t = secs


func _show_count() -> void:
	(_count.get_child(0) as Label).text = "نعل طلایی امروز: %s از %s" % [UiTheme.fa(found_today), UiTheme.fa(SHOES)]
	UiTheme.fit(_count)
	_count.visible = is_open()


# ---------- steering ----------

func _input(e: InputEvent) -> void:
	if not is_open():
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			if _in(_pad, e.position) and _stick_touch == -2:
				_stick_touch = e.index
				_aim(e.position)
				get_viewport().set_input_as_handled()
			elif _in(_gallop_btn, e.position) and _gallop_touch == -2:
				_gallop_touch = e.index
				get_viewport().set_input_as_handled()
		else:
			if e.index == _stick_touch:
				_stick_touch = -2
				_stick = Vector2.ZERO
				get_viewport().set_input_as_handled()
			elif e.index == _gallop_touch:
				_gallop_touch = -2
				get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag and e.index == _stick_touch:
		_aim(e.position)
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not DisplayServer.is_touchscreen_available():
		if e.pressed:
			if _in(_pad, e.position):
				_stick_touch = -1
				_aim(e.position)
				get_viewport().set_input_as_handled()
			elif _in(_gallop_btn, e.position):
				_gallop_touch = -1
				get_viewport().set_input_as_handled()
		else:
			if _stick_touch == -1:
				_stick_touch = -2
				_stick = Vector2.ZERO
			if _gallop_touch == -1:
				_gallop_touch = -2
	elif e is InputEventMouseMotion and _stick_touch == -1:
		_aim(e.position)
		get_viewport().set_input_as_handled()


func _in(c: Control, p: Vector2) -> bool:
	return c.visible and c.get_global_rect().grow(30.0).has_point(p)


func _aim(p: Vector2) -> void:
	var r := _pad.get_global_rect()
	_stick = ((p - r.get_center()) / STICK_R).limit_length(1.0)
	(_pad as Stick).knob = _stick


func _process(delta: float) -> void:
	if _hint.visible and _hint_t > 0.0:
		_hint_t -= delta
		if _hint_t <= 0.0:
			_hint.visible = false
	_place_shoes()
	_spin_shoes(delta)
	if not is_open() or _horse == null:
		return
	_keys = Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	var s := _stick if _stick != Vector2.ZERO else _keys
	var galloping := _gallop_touch != -2 or Input.is_key_pressed(KEY_SHIFT)
	(_gallop_btn as Stick).pressed = galloping
	var want := 0.0
	if s.y < -0.15:
		want = -s.y * (GALLOP * Gear.ride_mul() if galloping else WALK)
	elif s.y > 0.4:
		want = -BACK
	speed = move_toward(speed, want, delta * (6.0 if absf(want) > absf(speed) else 9.0))
	var turn := -s.x * TURN * (1.0 - 0.35 * clampf(speed / GALLOP, 0.0, 1.0))
	if absf(s.x) > 0.12:
		_heading += turn * delta * (1.0 if speed >= -0.1 else -1.0)
	var fwd := Vector3(sin(_heading), 0, cos(_heading))
	var to := _horse.position + fwd * speed * delta
	to.x = clampf(to.x, -Land.HALF + 1.5, Land.HALF - 1.5)
	to.z = clampf(to.z, -Land.HALF + 1.5, Land.HALF - 1.5)
	if _blocked(to):  # into a wall: slide along it if the way is clear on one axis, else stop
		var tx := Vector3(to.x, 0, _horse.position.z)
		var tz := Vector3(_horse.position.x, 0, to.z)
		to = tx if not _blocked(tx) else (tz if not _blocked(tz) else _horse.position)
		if to == _horse.position:
			speed *= 0.5
	var moved := _horse.position.distance_to(to)
	_horse.position = to
	_horse.rotation.y = _heading
	if speed > WALK + 1.0 and not horse.is_empty() and Horses.exercise(horse, moved):  # galloping trains the horse
		horses.version += 1
		_say("«%s» تمرین‌کرده‌تر شد: %s از ۱۰۰" % [horse.name, UiTheme.fa(int(Horses.trained(horse)))], 3.0)
	_horse.walk(delta, absf(speed))
	# the camera rides along behind
	rig.target = _horse.position
	rig.yaw = _heading + PI
	_shy(delta)
	_pick_up()


## Cows step out of the way of the horse, faster the closer it comes.
func _shy(delta: float) -> void:
	var hp := _horse.position
	for c in herd.alive():
		if c.get("inside", false) or c.get("penned", false):
			continue
		var d: Vector3 = c.pos - hp
		d.y = 0.0
		var l := d.length()
		if l < SHY and l > 0.01:
			var away := d / l
			var step := away * (SHY - l) / SHY * (2.0 + absf(speed) * 0.6) * delta
			var np: Vector3 = c.pos + step
			if not herd._blocked(np):
				c.pos = np
				c.yaw = lerp_angle(c.yaw, atan2(away.x, away.z), minf(1.0, delta * 4.0))
				c.walk = maxf(c.walk, 0.8)
				c.phase = fmod(c.phase + delta * 6.0, TAU)


func _blocked(p: Vector3) -> bool:
	var q := Vector2(p.x, p.z)
	for r: Rect2 in builder.occupied:
		if r.grow(0.6).has_point(q):
			return true
	return false


func _free_near(p: Vector3) -> Vector3:
	for k in 60:
		var q := p + Vector3(_rng.randf_range(-15, 15), 0, _rng.randf_range(-15, 15))
		if land.is_open(q) and not _blocked(q):
			return q
	return Vector3(-10, 0, 14)


# ---------- golden horseshoes ----------

## Three new ones each morning, somewhere on your own land in the open.
func _place_shoes() -> void:
	if day == null or day.day == shoes_day:
		return
	shoes_day = day.day
	found_today = 0
	shoes.clear()
	for i in SHOES:
		for k in 40:
			var q := Vector3(_rng.randf_range(-Land.HALF + 6, Land.HALF - 6), 0, _rng.randf_range(-Land.HALF + 6, Land.HALF - 6))
			if land.is_open(q) and not _blocked(q):
				shoes.append([q.x, q.z])
				break
	_build_shoes()
	_show_count()


func _build_shoes() -> void:
	for n in _shoe_nodes:
		n.queue_free()
	_shoe_nodes.clear()
	if builder == null or builder.world == null:
		return
	for s in shoes:
		var n := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = _shoe_mesh
		mi.material_override = _shoe_mat
		n.add_child(mi)
		n.position = Vector3(s[0], 0.9, s[1])
		builder.world.add_child(n)
		_shoe_nodes.append(n)


## A horseshoe standing up: a thick U of short pieces round two thirds of a circle.
func _horseshoe() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 11
	for k in n:
		var a := lerpf(-PI * 0.8, PI * 0.8, float(k) / (n - 1))
		var bm := BoxMesh.new()
		bm.size = Vector3(0.2, 0.16, 0.14)
		var xf := Transform3D(Basis(Vector3.BACK, a), Vector3(sin(a), -cos(a), 0) * -0.38)
		st.append_from(bm, 0, xf)
	st.generate_normals()
	return st.commit()


func _spin_shoes(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for i in _shoe_nodes.size():
		var n := _shoe_nodes[i]
		n.rotation.y += delta * 1.6
		n.position.y = 0.9 + sin(t * 2.0 + i) * 0.15


func _pick_up() -> void:
	for i in range(shoes.size() - 1, -1, -1):
		var p := Vector3(shoes[i][0], 0, shoes[i][1])
		if p.distance_to(_horse.position) < 2.6:
			shoes.remove_at(i)
			_shoe_nodes[i].queue_free()
			_shoe_nodes.remove_at(i)
			found_today += 1
			builder.add_money(SHOE_PRIZE, "prize")
			_say("یه نعل طلایی پیدا کردی!  %s+ دلار" % UiTheme.fa(SHOE_PRIZE), 3.0)
			_show_count()
			if found_today == SHOES and notify.is_valid():
				notify.call("هر سه تا نعل طلایی امروز رو پیدا کردی! فردا سه تا تازه پیدا می‌شه")


## The nearest horseshoe left today, for the hint arrow; Vector3.INF if none.
func nearest_shoe() -> Vector3:
	var best := Vector3.INF
	if _horse == null:
		return best
	for s in shoes:
		var p := Vector3(s[0], 0, s[1])
		if best == Vector3.INF or p.distance_to(_horse.position) < best.distance_to(_horse.position):
			best = p
	return best


func to_save() -> Dictionary:
	return {day = shoes_day, shoes = shoes, found = found_today}


func from_save(d: Dictionary) -> void:
	shoes_day = int(d.get("day", -1))
	shoes = d.get("shoes", [])
	found_today = int(d.get("found", 0))
	_build_shoes.call_deferred()


## The steering stick (or, with `round_button`, the gallop button): drawn in the look's colours.
class Stick extends Control:
	var knob := Vector2.ZERO
	var round_button := false
	var pressed := false:
		set(v):
			if v != pressed:
				pressed = v
				queue_redraw()
	var text := ""

	func _process(_d: float) -> void:
		if not round_button:
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		if round_button:
			draw_circle(c, r, Color(0.35, 0.18, 0.06, 0.85 if pressed else 0.6))
			draw_arc(c, r - 3, 0, TAU, 48, Color(0.95, 0.85, 0.6, 0.9), 6.0, true)
			var f := get_theme_default_font()
			var fs := UiTheme.px(34)
			var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
			draw_string(f, c + Vector2(-w * 0.5, fs * 0.35), text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs, Color(0.98, 0.9, 0.72))
			return
		draw_circle(c, r, Color(0.2, 0.1, 0.04, 0.35))
		draw_arc(c, r - 3, 0, TAU, 48, Color(0.95, 0.85, 0.6, 0.7), 5.0, true)
		draw_circle(c + knob * Ride.STICK_R, r * 0.36, Color(0.45, 0.24, 0.08, 0.9))
		draw_arc(c + knob * Ride.STICK_R, r * 0.36, 0, TAU, 32, Color(0.98, 0.9, 0.72, 0.9), 4.0, true)
