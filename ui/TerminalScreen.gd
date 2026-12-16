class_name TerminalScreen
extends Control

## A menu as a whole terminal: the screen filled edge to edge, a solid bar across the top
## with where you are on the left and the day or the like on the right, the page (`body`)
## under it, and at the foot a thin rule, a line the machine talks on (`set_message`) and the
## keys (`set_hint`). While one is up the glass goes over the picture (UIGlow.fit_tube).
##
## Everything sits on a grid of CELL, the font's own cell at LARGE. Text comes in four sizes
## and no others: LARGE for what is picked from or read at a glance, READ for what is read
## through (talk, the logs, a record), which also keeps to a column READ_WIDTH wide, SMALL for
## the keys at the foot and pages with a lot on them (only ServiceLock's hint is smaller), DOUBLE for the one thing a page is about.
## One colour at three strengths (Colors.TERM, TERM_HIGH, TERM_DIM); what is picked is a solid
## bar (`row`). Only a person's name has a colour of its own, and in a talk (TalkLog) the scene
## and the words that matter.
##
## The rows and labels are static, so a panel over the game (PauseMenu, RadioPanel) can be
## built of them too, under `terminal_theme()`.

const FONT := preload("res://assets/fonts/glass_tty_filled.ttf")
## Its bold, on the same cell, so a word in it keeps the grid.
const BOLD := preload("res://assets/fonts/glass_tty_filled_bold.ttf")
const SMALL := 20
const LARGE := 40
const DOUBLE := 80
const READ := 30
## How wide text to be read through runs, so the eye never crosses the screen: about half of it.
const READ_WIDTH := 660.0
## A character at LARGE.
const CELL := Vector2(20, 40)
## The foot of the screen: the rule, the message and the keys.
const FOOT := 100.0
const RULE := 2.0
const FADE_TIME := 0.15
const SLIDE_PX := 12.0
## Between two tabs' words, half on each side.
const TAB_PAD := 20.0

## The page. As wide as the screen, so a picked row's bar runs edge to edge: what isn't a row
## stands in from the edge by a cell (`inset`).
var body: MarginContainer

var _window: Control
var _bar: ColorRect
var _place: Label
var _aside: Label
var _message: Label
var _hint: Label
var _tabs: Array[Label] = []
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


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_ENTER_TREE:
		if is_inside_tree():
			get_tree().call_group("ui_glow", "fit_tube")
	elif what == NOTIFICATION_EXIT_TREE:
		get_tree().call_group.call_deferred("ui_glow", "fit_tube")


## The screen without its bar, the page running up to the top, for one that isn't a place
## (the start menu, the intro).
func hide_bar() -> void:
	_bar.visible = false
	_page_top = 0.0
	_slide_body(0.0)


## Where the pilot is, at the left of the bar.
func set_place(where: String) -> void:
	_place.text = where


func place() -> String:
	return _place.text


## The day and the like, at the right of the bar.
func set_aside(what: String) -> void:
	_aside.text = what


## What the machine has to say, over the keys, with its cursor after it.
func set_message(what: String, color := Colors.TERM) -> void:
	_message.text = what
	_message.add_theme_color_override("font_color", color)
	_fit_type(_message)
	_message.visible = what != ""  # and its cursor: nothing to say while text types above


func message() -> String:
	return _message.text


func set_hint(what: String) -> void:
	_hint.text = what


## A line at the foot too long for the screen goes in the small type.
func _fit_type(line: Label) -> void:
	var fits := (line.text.length() + 2) * CELL.x <= get_viewport_rect().size.x if is_inside_tree() else true
	line.add_theme_font_size_override("font_size", LARGE if fits else SMALL)


func hint() -> String:
	return _hint.text


## Tabs in place of the bar's left side, for a screen of several pages. The one that is up
## is cut out of the bar, its word bright (`select_tab`).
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


## Fade in with a short upward slide, and a CRT click unless `sound` is false.
func animate_in(sound := true) -> void:
	if sound:
		Sfx.play("panel_in")
	if _fade and _fade.is_valid():
		_fade.kill()
	modulate.a = 0.0
	body.modulate.a = 1.0  # a page turn cut short
	_slide_body(0.0)
	_slide(SLIDE_PX)
	_fade = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	_fade.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade.tween_property(self, "modulate:a", 1.0, FADE_TIME)
	_fade.tween_method(_slide, SLIDE_PX, 0.0, FADE_TIME * 1.5)


## The page alone, for a change of page with the bar and foot standing still.
func turn_page() -> void:
	if _fade and _fade.is_valid() and _fade.is_running():
		return  # the whole screen is still coming in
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


# --- What a page is made of ----------------------------------------------------

static var _theme: Theme

## The menus' font at LARGE for everything under it, with no space of a Control's own added
## between lines, so text keeps to the grid.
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


## Text that wraps, in from both edges of the screen, marked up with BBCode.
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


## One row of a list: `what` at the left, `right` flush right, joined by a dotted leader when
## `dots`. Picked, it is a solid bar with dark text. `dim`: it can't be taken, or is done with;
## `right_dim` fades the right side alone (a price out of reach); `bar` is the bar's colour. Long text wraps.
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


## `what` in from the screen's edges by a cell, to line up with the rows.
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


## A page's one big thing, at the top of it.
static func headline(what: String) -> Label:
	return text(what, Colors.TERM_HIGH, DOUBLE)


## `height` px of nothing; with `ruled`, a line across its middle.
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


## `what` doing `then` when clicked.
static func clickable(what: Control, then: Callable) -> Control:
	what.mouse_filter = Control.MOUSE_FILTER_STOP
	what.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			then.call())
	return what


## Everything off `list`, to be drawn again. Freed later: a click on a row may still be under way.
static func empty(list: Node) -> void:
	for row in list.get_children():
		list.remove_child(row)
		row.queue_free()


static func fill(color: Color) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.anti_aliasing = false
	return b


## `what` with its square brackets read as written, not as markup.
static func plain(what: String) -> String:
	return what.replace("[", "[lb]")


## `what` in `color`, for BBCode.
static func ink(what: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(false), what]
