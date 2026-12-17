class_name TerminalWindow
extends Control

const HEADER_SIZE := 12
const TEXT_SIZE := 10
const SMALL_SIZE := 8
const FADE_TIME := 0.15
const SLIDE_PX := 12.0
const BORDER_WIDTH := 2

var body: MarginContainer
var window_size: Vector2
var dim: ColorRect

var _window: Control
var _title: Label
var _hint: Label
var _fade: Tween


func _init(size_px: Vector2, title: String, hint: String) -> void:
	window_size = size_px
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	dim = ColorRect.new()
	dim.color = Colors.MODAL_DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	_window = Control.new()
	_window.set_anchors_preset(Control.PRESET_CENTER)
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(0.0)
	add_child(_window)

	var frame := Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", box(Color(Colors.SPACE_BG, 0.96), Colors.UI_BORDER, BORDER_WIDTH))
	_window.add_child(frame)

	_title = _tab(title, TEXT_SIZE, Colors.PRIMARY, false)
	_window.add_child(_title)
	_hint = _tab(hint, SMALL_SIZE, Colors.PRIMARY_DIM, true)
	_window.add_child(_hint)

	body = MarginContainer.new()
	body.set_anchors_preset(Control.PRESET_FULL_RECT)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "top", "right", "bottom"]:
		body.add_theme_constant_override("margin_" + side, 24)
	_window.add_child(body)


func title() -> String:
	return _title.text


func resize(size_px: Vector2) -> void:
	window_size = size_px
	_place(0.0)


func set_hint(text: String) -> void:
	_hint.text = text


func animate_in(sound := true) -> void:
	if sound:
		Sfx.play("panel_in")
	if _fade and _fade.is_valid():
		_fade.kill()
	modulate.a = 0.0
	_place(SLIDE_PX)
	_fade = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade.tween_property(self, "modulate:a", 1.0, FADE_TIME)
	_fade.tween_method(_place, SLIDE_PX, 0.0, FADE_TIME * 1.5)


func _place(slide: float) -> void:
	_window.offset_left = -window_size.x / 2.0
	_window.offset_right = window_size.x / 2.0
	_window.offset_top = -window_size.y / 2.0 + slide
	_window.offset_bottom = window_size.y / 2.0 + slide


func _tab(text: String, font_size: int, color: Color, bottom: bool) -> Label:
	var tab := _notch(text, font_size, color)
	tab.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT if bottom else Control.PRESET_TOP_RIGHT)
	tab.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tab.offset_right = -20.0
	if bottom:
		tab.grow_vertical = Control.GROW_DIRECTION_BEGIN
		tab.offset_bottom = 6.0
	else:
		tab.offset_top = -7.0
	return tab


static func _notch(text: String, font_size: int, color: Color) -> Label:
	var tab := label(text, font_size, color)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Colors.UI_BACKGROUND_SOLID
	bg.content_margin_left = 8
	bg.content_margin_right = 8
	tab.add_theme_stylebox_override("normal", bg)
	return tab


static func spaced_title(text: String) -> String:
	return "/ %s /" % spaced(text)


static func spaced(text: String) -> String:
	return " ".join(text.to_upper().split(""))


static func box(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(width)
	return b


static func label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


static func header(text: String) -> Label:
	return label(text, HEADER_SIZE, Colors.PRIMARY)


static func rule(vertical: bool = false) -> Control:
	var line := ColorRect.new()
	line.color = Colors.PRIMARY_DIM
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.custom_minimum_size = Vector2(1, 0) if vertical else Vector2(0, 1)
	return line


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func filler() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c
