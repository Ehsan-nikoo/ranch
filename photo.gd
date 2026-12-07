## Photo mode: every board and button steps aside, the camera still moves with the fingers, a filter
## gives the ranch an old-photo (or black and white, or warm evening) look, and «عکس بگیر» saves the
## picture to the phone's gallery (Pictures/Ranch), ready to post.
class_name Photo
extends CanvasLayer

# filter: name in the bar, shader mode
const FILTERS := [["بدون فیلتر", 0], ["عکس قدیمی", 1], ["سیاه و سفید", 2], ["غروب گرم", 3]]
const DIR := "Ranch"

var _filter := 1
var _hidden: Array[CanvasLayer] = []
var _shade := ColorRect.new()
var _over := CanvasLayer.new()       # the filter sits under the buttons, over the ranch
var _bar := HBoxContainer.new()
var _filter_btn: Button
var _say: PanelContainer
var _say_t := 0.0
var _flash := ColorRect.new()
var _busy := false
var builder: Builder
var on_shot: Callable        # (image) -> a line to say, e.g. an animal going into the book


func _ready() -> void:
	layer = 21
	_over.layer = 20
	add_child(_over)
	var sh := Shader.new()
	sh.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	_shade.material = m
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.visible = false
	_over.add_child(_shade)
	_bar.anchor_left = 0.5
	_bar.anchor_right = 0.5
	_bar.anchor_top = 1.0
	_bar.anchor_bottom = 1.0
	_bar.offset_top = -122
	_bar.offset_bottom = -12
	_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_bar.add_theme_constant_override("separation", 22)
	_bar.visible = false
	add_child(_bar)
	# right to left: take it, the filter, done
	_bar.add_child(builder._button(Button.new(), "تموم", close, "cancel"))
	_filter_btn = builder._button(Button.new(), "", _next_filter, "flower")
	_bar.add_child(_filter_btn)
	var take := builder._button(Button.new(), "عکس بگیر", shoot, "camera")
	take.custom_minimum_size.x = 300
	_bar.add_child(take)
	_say = UiTheme.plank(24, Control.PRESET_CENTER_TOP)
	_say.offset_top = 24
	_say.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_say.visible = false
	add_child(_say)
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)


func is_open() -> bool:
	return _bar.visible


func open() -> void:
	if is_open():
		return
	_hidden.clear()
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var cl := n as CanvasLayer
		if cl != self and cl != _over and cl.visible:
			cl.visible = false
			_hidden.append(cl)
	_bar.visible = true
	_set_filter(_filter)
	_tell("با انگشت دوربین رو جابه‌جا کن، با دو انگشت بچرخون و نزدیک کن")


func close() -> void:
	if not is_open():
		return
	_bar.visible = false
	_shade.visible = false
	_say.visible = false
	for cl in _hidden:
		if is_instance_valid(cl):
			cl.visible = true
	_hidden.clear()


func _next_filter() -> void:
	_set_filter((_filter + 1) % FILTERS.size())


func _set_filter(i: int) -> void:
	_filter = i
	_filter_btn.text = FILTERS[i][0]
	(_shade.material as ShaderMaterial).set_shader_parameter("mode", FILTERS[i][1])
	_shade.visible = is_open() and FILTERS[i][1] != 0


func _tell(text: String, secs := 4.0) -> void:
	(_say.get_child(0) as Label).text = text
	_say.offset_left = 0
	_say.offset_right = 0
	_say.offset_bottom = _say.offset_top
	_say.visible = true
	_say_t = secs


func _process(delta: float) -> void:
	if _say_t > 0.0:
		_say_t -= delta
		if _say_t <= 0.0:
			_say.visible = false
	if _flash.color.a > 0.0:
		_flash.color.a = maxf(0.0, _flash.color.a - delta * 2.5)


## Takes the picture: the buttons hide for a frame, the screen (with its filter) is saved.
func shoot() -> void:
	if _busy:
		return
	_busy = true
	_bar.visible = false
	_say.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	_bar.visible = true
	_busy = false
	Sfx.play("click")
	_flash.color.a = 0.85
	var where := save_image(img)
	var more: String = on_shot.call(img) if on_shot.is_valid() else ""
	if more != "":
		_tell(more, 6.0)
		return
	_tell("عکس ذخیره شد! تو گالری گوشی، پوشه‌ی Ranch" if where != "" and not where.begins_with("user://") else ("عکس تو خود بازی ذخیره شد" if where != "" else "عکس ذخیره نشد"))


## Saves a picture where the phone's gallery finds it; falls back to the game's own folder.
static func save_image(img: Image) -> String:
	var name := "ranch_%s.jpg" % Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var dirs: Array[String] = []
	if not OS.has_feature("editor") and OS.get_name() == "Android":
		dirs.append(OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join(DIR))
	dirs.append("user://photos")
	for d in dirs:
		if DirAccess.make_dir_recursive_absolute(d) != OK and not DirAccess.dir_exists_absolute(d):
			continue
		var path := d.path_join(name)
		if img.save_jpg(path, 0.92) == OK:
			return path
	return ""


const SHADER := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform int mode = 1;

float grain(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	vec2 d = SCREEN_UV - 0.5;
	float vig = 1.0 - dot(d, d) * 1.4;
	if (mode == 1) {        // an old photo: sepia, faded, grain and dark corners
		vec3 sep = vec3(l * 1.07 + 0.05, l * 0.88 + 0.03, l * 0.66);
		c = mix(c, sep, 0.85);
		c = mix(c, vec3(0.92, 0.85, 0.7), 0.08);
		c += (grain(SCREEN_UV * 900.0 + TIME) - 0.5) * 0.06;
		c *= vig;
	} else if (mode == 2) { // black and white with a little punch
		l = smoothstep(0.03, 0.97, l);
		c = vec3(l) * mix(1.0, vig, 0.6);
	} else if (mode == 3) { // warm evening light
		c = c * vec3(1.12, 0.98, 0.8) + vec3(0.04, 0.015, 0.0);
		c *= mix(1.0, vig, 0.7);
	}
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
"""
