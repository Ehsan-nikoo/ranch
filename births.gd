## Calving with you there: a favourite cow (and now and then any other) about to calve waits a
## while for you. A plank at the top says so and takes you to her; on her board «کمکش کن» brings
## the calf (twins more often, and a better chance of rare looks), and then you name it yourself.
## While the game is closed she keeps waiting, and the phone says so (see Away).
class_name Births
extends CanvasLayer

var herd: Herd
var builder: Builder
var rig: CameraRig
var cow_ui: CowUI
var progress: Progress
var notify: Callable
var busy := func(): return false     # another board is up: the plank waits
var _plank: PanelContainer
var _plank_text: Label
var _go: Button
var _panel: PanelContainer
var _dim: ColorRect
var _title: Label
var _rows := VBoxContainer.new()
var _calves: Array = []
var _edits: Array = []
var _t := 0.0


func _ready() -> void:
	layer = 3
	_plank = UiTheme.plank(26, Control.PRESET_CENTER_BOTTOM)  # over the bottom bar, clear of the notices at the top
	_plank.offset_top = -146
	_plank.offset_bottom = -146
	_plank.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_plank.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_plank.visible = false
	_plank_text = _plank.get_child(0)
	_plank.remove_child(_plank_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_go = builder._button(Button.new(), "برو پیشش", go, "cow")
	_go.custom_minimum_size = Vector2(230, 76)
	_go.add_theme_font_size_override("font_size", UiTheme.px(23))
	row.add_child(_go)
	row.add_child(_plank_text)
	_plank.add_child(row)
	add_child(_plank)

	_dim = UiTheme.dim(func(): pass)
	_panel = UiTheme.board()
	add_child(_dim)
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	_panel.add_child(col)
	var head := UiTheme.header("", builder._button(Button.new(), "همینه", done, "star"))
	_title = head.get_child(2)
	col.add_child(head)
	_rows.add_theme_constant_override("separation", 16)
	col.add_child(_rows)
	herd.labour_began.connect(func(c: Dictionary):
		Sfx.play("ding")
		notify.call("«%s» داره می‌زاد! برو پیشش و کمکش کن؛ %s ساعت منتظرت می‌مونه" % [c.name, UiTheme.fa(int(Herd.LABOUR))]))


func is_open() -> bool:
	return _panel.visible


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	var l := herd.in_labour()
	var show: bool = not l.is_empty() and not _panel.visible and not cow_ui.is_open() and not busy.call()
	_plank.visible = show
	if show:
		_plank_text.text = "«%s» داره می‌زاد!" % l[0].name if l.size() == 1 else "%s تا گاو دارن می‌زان!" % UiTheme.fa(l.size())
		UiTheme.fit(_plank)


## To the first cow in labour, her board open.
func go() -> void:
	var l := herd.in_labour()
	if l.is_empty():
		return
	var c: Dictionary = l[0]
	rig.target = Vector3(c.pos.x, 0, c.pos.z)
	rig.dist = minf(rig.dist, 18.0)
	cow_ui.open(c)


## From her board: help her calve, then name the calves.
func help(c: Dictionary) -> void:
	if not c.has("labour"):  # she managed on her own meanwhile
		cow_ui.close()
		return
	var calves := herd.help(c)
	cow_ui.close()
	if calves.is_empty():
		notify.call("«%s» زایید، ولی تو گله جا برای گوساله‌ش نبود" % c.name)
		return
	progress.add(2.0 * calves.size())
	Sfx.play("cheer")
	_calves = calves
	_title.text = "«%s» %s آورد!" % [c.name, "دوقلو" if calves.size() > 1 else "یه گوساله"]
	for x in _rows.get_children():
		x.queue_free()
	_edits.clear()
	_rows.add_child(UiTheme.label("کمکش کردی و همه چی خوب پیش رفت. حالا یه اسم براش بذار:" if calves.size() == 1 else "کمکش کردی و همه چی خوب پیش رفت. حالا براشون اسم بذار:", 25))
	for calf in calves:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		v.add_child(UiTheme.label("%s، %s%s" % ["گوساله‌ی " + ("ماده" if calf.female else "نر"), Herd.looks(calf), "  ★ کمیاب!" if Herd.special(calf) else ""], 23, Color(0.32, 0.18, 0.08)))
		var e := LineEdit.new()
		e.text = calf.name
		e.max_length = 16
		e.alignment = HORIZONTAL_ALIGNMENT_CENTER
		e.custom_minimum_size = Vector2(520, 84)
		e.add_theme_font_size_override("font_size", UiTheme.px(30))
		e.select_all_on_focus = true
		var eb := StyleBoxFlat.new()
		eb.bg_color = Color(1.0, 0.95, 0.82, 0.55)
		eb.border_color = UiTheme.INK
		eb.set_border_width_all(3)
		eb.set_corner_radius_all(10)
		e.add_theme_stylebox_override("normal", eb)
		e.add_theme_stylebox_override("focus", eb)
		e.add_theme_color_override("font_color", UiTheme.INK)
		e.add_theme_color_override("caret_color", UiTheme.INK)
		v.add_child(e)
		_edits.append(e)
		var picks := HBoxContainer.new()
		picks.add_theme_constant_override("separation", 10)
		picks.alignment = BoxContainer.ALIGNMENT_CENTER
		var names: Array = Herd.NAMES.duplicate()
		names.shuffle()
		for n in names.slice(0, 4):
			var b := builder._button(Button.new(), n, func(): e.text = n, "")
			b.custom_minimum_size = Vector2(150, 64)
			b.add_theme_font_size_override("font_size", UiTheme.px(22))
			picks.add_child(b)
		v.add_child(picks)
		_rows.add_child(v)
	_panel.visible = true
	_dim.visible = true
	UiTheme.fit(_panel)


func done() -> void:
	var said := []
	for i in _calves.size():
		var n: String = (_edits[i] as LineEdit).text.strip_edges()
		if n != "":
			_calves[i].name = n
		said.append(_calves[i].name)
	_panel.visible = false
	_dim.visible = false
	notify.call("به گله خوش اومدی، %s!" % " و ".join(said.map(func(x): return "«%s»" % x)))
	_calves = []


## For the phone, while the game is closed: a cow waiting for you.
func coming() -> Array:
	var l := herd.in_labour()
	if l.is_empty():
		return []
	return [[45 * 60, "رنچ", "«%s» داره می‌زاد و منتظر توئه! بیا کمکش کن" % l[0].name]]
