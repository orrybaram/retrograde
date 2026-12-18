class_name TerminalScreen
extends Control

const FONT := preload("res://assets/fonts/glass_tty_filled.ttf")
const BOLD := preload("res://assets/fonts/glass_tty_filled_bold.ttf")
const SMALL := 20
const LARGE := 40
const DOUBLE := 80
const READ := 30
const READ_WIDTH := 660.0
const CELL := Vector2(20, 40)
const FOOT := 100.0
const RULE := 2.0
const FADE_TIME := 0.15
const SLIDE_PX := 12.0
const TAB_PAD := 20.0
const MAKER_ALPHA := 0.65

var body: MarginContainer

var _window: Control
var _bar: ColorRect
var _place: Label
var _aside: Label
var _message: Label
var _hint: Label
var _maker: Label
var _tabs: Array[Label] = []
var _shows_maker := false
var _fade: Tween
var _page_top := CELL.y


func _init(place := "", hint := "") -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = terminal_theme()
	add_to_group("terminal_screen")

	var ground := ColorRect.new()
	ground.color = Colors.TERM_GLASS
	ground.set_anchors_preset(Control.PRESET_FULL_RECT)
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ground)

	_window = Control.new()
	_window.set_anchors_preset(Control.PRESET_FULL_RECT)
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_window)

	_bar = ColorRect.new()
	_bar.color = Colors.TERM_BAR
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_bar.offset_bottom = CELL.y
	_window.add_child(_bar)
	_place = text(place, Colors.TERM_INK)
	_place.position.x = CELL.x
	_bar.add_child(_place)
	_aside = text("", Colors.TERM_INK)
	_aside.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_aside.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_aside.offset_right = -CELL.x
	_aside.offset_left = -CELL.x
	_bar.add_child(_aside)

	body = MarginContainer.new()
	body.set_anchors_preset(Control.PRESET_FULL_RECT)
	body.offset_top = CELL.y
	body.offset_bottom = -FOOT
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(body)

	var foot := Control.new()
	foot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_top = -FOOT
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(foot)
	var line := rule()
	line.set_anchors_preset(Control.PRESET_TOP_WIDE)
	line.offset_bottom = RULE
	foot.add_child(line)
	_message = text("", Colors.TERM)
	_message.position = Vector2(CELL.x, FOOT - CELL.y * 2.0)
	foot.add_child(_message)
	TerminalCursor.put(_message)
	_hint = text(hint, Colors.TERM_DIM, SMALL)
	_hint.position = Vector2(CELL.x, FOOT - (CELL.y + SMALL) / 2.0)
	foot.add_child(_hint)
	_maker = text(Names.COMPANY_FULL, Color(Colors.TERM_DIM, MAKER_ALPHA), SMALL)
	_maker.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_maker.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_maker.offset_right = -CELL.x
	_maker.offset_left = -CELL.x
	_maker.offset_top = _hint.position.y
	_maker.visible = false
	foot.add_child(_maker)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_ENTER_TREE:
		if is_inside_tree():
			get_tree().call_group("ui_glow", "fit_tube")
	elif what == NOTIFICATION_EXIT_TREE:
		get_tree().call_group.call_deferred("ui_glow", "fit_tube")


func hide_bar() -> void:
	_bar.visible = false
	_page_top = 0.0
	_slide_body(0.0)


func set_place(where: String) -> void:
	_place.text = where


func place() -> String:
	return _place.text


func set_aside(what: String) -> void:
	_aside.text = what


func set_message(what: String, color := Colors.TERM) -> void:
	_message.text = what
	_message.add_theme_color_override("font_color", color)
	_fit_type(_message)
	_message.visible = what != ""


func message() -> String:
	return _message.text


func set_hint(what: String) -> void:
	_hint.text = what
	_fit_maker()


func show_maker(shown := true) -> void:
	_shows_maker = shown
	_fit_maker()


func has_maker() -> bool:
	return _maker.visible


func _fit_maker() -> void:
	var cells := _hint.text.length() + Names.COMPANY_FULL.length() + 6
	_maker.visible = _shows_maker and cells * CELL.x / 2.0 <= ProjectSettings.get_setting("display/window/size/viewport_width")


func _fit_type(line: Label) -> void:
	var fits := (line.text.length() + 2) * CELL.x <= get_viewport_rect().size.x if is_inside_tree() else true
	line.add_theme_font_size_override("font_size", LARGE if fits else SMALL)


func hint() -> String:
	return _hint.text


func add_tabs(titles: Array[String]) -> void:
	_place.visible = false
	var strip := HBoxContainer.new()
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_theme_constant_override("separation", 0)
	for title in titles:
		var tab := text(title, Colors.TERM_INK)
		strip.add_child(tab)
		_tabs.append(tab)
	_bar.add_child(strip)
	select_tab(0)


func select_tab(index: int) -> void:
	for i in _tabs.size():
		var up := i == index
		var ground := fill(Colors.TERM_GLASS if up else Color.TRANSPARENT)
		ground.content_margin_left = TAB_PAD
		ground.content_margin_right = TAB_PAD
		_tabs[i].add_theme_stylebox_override("normal", ground)
		_tabs[i].add_theme_color_override("font_color", Colors.TERM_HIGH if up else Colors.TERM_INK)


func animate_in(sound := true) -> void:
	if sound:
		Sfx.play("panel_in")
	if _fade and _fade.is_valid():
		_fade.kill()
	modulate.a = 0.0
	body.modulate.a = 1.0
	_slide_body(0.0)
	_slide(SLIDE_PX)
	_fade = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	_fade.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade.tween_property(self, "modulate:a", 1.0, FADE_TIME)
	_fade.tween_method(_slide, SLIDE_PX, 0.0, FADE_TIME * 1.5)


func turn_page() -> void:
	if _fade and _fade.is_valid() and _fade.is_running():
		return
	body.modulate.a = 0.0
	_fade = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	_fade.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade.tween_property(body, "modulate:a", 1.0, FADE_TIME)
	_fade.tween_method(_slide_body, SLIDE_PX, 0.0, FADE_TIME * 1.5)


func _slide(by: float) -> void:
	_window.offset_top = by
	_window.offset_bottom = by


func _slide_body(by: float) -> void:
	body.offset_top = _page_top + by
	body.offset_bottom = -FOOT + by

static var _theme: Theme

static func terminal_theme() -> Theme:
	if _theme == null:
		_theme = Theme.new()
		_theme.default_font = FONT
		_theme.default_font_size = LARGE
		_theme.set_font("bold_font", "RichTextLabel", BOLD)
		_theme.set_constant("line_spacing", "Label", 0)
		_theme.set_constant("line_separation", "RichTextLabel", 0)
		for kind in ["VBoxContainer", "HBoxContainer"]:
			_theme.set_constant("separation", kind, 0)
	return _theme


static func text(what: String, color := Colors.TERM, font_size := LARGE) -> Label:
	var l := Label.new()
	l.text = what
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


static func prose(font_size := LARGE) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("normal_font_size", font_size)
	l.add_theme_font_size_override("bold_font_size", font_size)
	l.add_theme_color_override("default_color", Colors.TERM)
	return l


static func row(what: String, right := "", picked := false, opts := {}) -> Control:
	var size: int = opts.get("size", LARGE)
	var cell := CELL.x * size / LARGE
	var dim: bool = opts.get("dim", false)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ground := fill(opts.get("bar", Colors.TERM_BAR) if picked else Color.TRANSPARENT)
	ground.content_margin_left = cell * (1 + int(opts.get("indent", 0)))
	ground.content_margin_right = cell
	panel.add_theme_stylebox_override("panel", ground)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", int(cell))
	panel.add_child(line)
	var ink := Colors.TERM_INK
	var color: Color = ink if picked else (Colors.TERM_DIM if dim else opts.get("color", Colors.TERM_HIGH))
	if opts.has("number"):
		var number := text(str(opts["number"]), color, size)
		number.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		line.add_child(number)
	var words := text(what, color, size)
	line.add_child(words)
	if right == "":
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return panel
	if opts.get("dots", false):
		var leader := text(".".repeat(200), Color(ink, 0.0) if picked else color, size)
		leader.clip_text = true
		leader.name = "Leader"
		leader.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(leader)
	else:
		line.add_child(TerminalWindow.spacer())
	var right_color := Colors.TERM_DIM if dim or opts.get("right_dim", false) else Colors.TERM_HIGH
	line.add_child(text(right, ink if picked else right_color, size))
	return panel


static func inset(what: Control, top := 0.0, bottom := 0.0) -> MarginContainer:
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.size_flags_vertical = what.size_flags_vertical
	m.add_theme_constant_override("margin_left", int(CELL.x))
	m.add_theme_constant_override("margin_right", int(CELL.x))
	m.add_theme_constant_override("margin_top", int(top))
	m.add_theme_constant_override("margin_bottom", int(bottom))
	m.add_child(what)
	return m


static func rule(vertical := false) -> ColorRect:
	var line := ColorRect.new()
	line.color = Colors.TERM_DIM
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.custom_minimum_size = Vector2(RULE, 0) if vertical else Vector2(0, RULE)
	return line


static func headline(what: String) -> Label:
	return text(what, Colors.TERM_HIGH, DOUBLE)


static func gap(height := CELL.y, ruled := false) -> Control:
	var c := column()
	c.alignment = BoxContainer.ALIGNMENT_CENTER
	c.custom_minimum_size.y = height
	if ruled:
		c.add_child(rule())
	return c


static func column(separation := 0) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.add_theme_constant_override("separation", separation)
	return c


static func clickable(what: Control, then: Callable) -> Control:
	what.mouse_filter = Control.MOUSE_FILTER_STOP
	what.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			then.call())
	return what


static func empty(list: Node) -> void:
	for row in list.get_children():
		list.remove_child(row)
		row.queue_free()


static func fill(color: Color) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.anti_aliasing = false
	return b


static func plain(what: String) -> String:
	return what.replace("[", "[lb]")


static func ink(what: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(false), what]
