class_name TerminalWindow
extends Control

## Full-screen overlay with a centered, bordered terminal window: dimmed backdrop,
## a spaced title notched into the top border and a key hint in the bottom border.
## Put content in `body`. Shared by the Log and store screens.

const HEADER_SIZE := 12
const TEXT_SIZE := 10
const SMALL_SIZE := 8
const FADE_TIME := 0.15
const SLIDE_PX := 12.0
## The frame's line weight. The tab strip is built around it, so it is shared.
const BORDER_WIDTH := 2

# --- Tab strip ---------------------------------------------------------------
## A tab is a control, not a header, so it carries a plain word rather than the spaced
## letters of a title. Selection is carried by the notch itself -
## the lit one opens into the window - so the label needs no prefix marker.
const TAB_SELECTED_PREFIX := ""
const TAB_UNSELECTED_PREFIX := ""
const TAB_HEIGHT := 18
const TAB_INSET := 20.0
const TAB_GAP := 6
const TAB_PADDING := 10

var body: MarginContainer
var window_size: Vector2

var _window: Control
var _title: Label
var _hint: Label
var _fade: Tween
var _tab_labels: Array[Label] = []
var _tab_titles: Array[String] = []


func _init(size_px: Vector2, title: String, hint: String) -> void:
	window_size = size_px
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var dim := ColorRect.new()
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


## Tab notches broken into the top border's left corner, laid out left to right. Each
## one sits astride the frame line: an unselected tab closes itself off with a bottom
## edge, so the line reads as running straight through it, while the selected tab leaves
## that edge open into the window. Call `select_tab()` to light one — the notch styling
## belongs to the window, not to the caller.
func add_tabs(titles: Array[String]) -> void:
	_tab_titles = titles.duplicate()
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_TOP_LEFT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.offset_left = TAB_INSET
	row.offset_right = window_size.x
	# A tab's bottom edge lands on the inner edge of the frame's border, so a closed
	# tab's own bottom border falls exactly over the line it is sitting on.
	row.offset_top = -(TAB_HEIGHT - BORDER_WIDTH)
	row.offset_bottom = BORDER_WIDTH
	row.add_theme_constant_override("separation", TAB_GAP)
	for title in titles:
		var tab := label("", TEXT_SIZE, Colors.PRIMARY_DIM)
		tab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tab.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.custom_minimum_size.y = TAB_HEIGHT
		row.add_child(tab)
		_tab_labels.append(tab)
	_window.add_child(row)
	select_tab(0)

## Light `index`'s tab and close the rest: the selected one is the bright one and its
## notch opens into the window.
func select_tab(index: int) -> void:
	for i in _tab_labels.size():
		var lit := i == index
		var tab := _tab_labels[i]
		tab.text = (TAB_SELECTED_PREFIX if lit else TAB_UNSELECTED_PREFIX) + _tab_titles[i]
		tab.add_theme_color_override("font_color", Colors.PRIMARY if lit else Colors.PRIMARY_DIM)
		tab.add_theme_stylebox_override("normal", _tab_box(lit))

## The notch a tab sits in. Both break the frame line with a solid fill; the lit one
## leaves its bottom open into the window, the unlit one closes itself off.
static func _tab_box(lit: bool) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = Colors.UI_BACKGROUND_SOLID
	b.border_color = Colors.UI_BORDER
	b.border_width_left = BORDER_WIDTH
	b.border_width_top = BORDER_WIDTH
	b.border_width_right = BORDER_WIDTH
	b.border_width_bottom = 0 if lit else BORDER_WIDTH
	b.content_margin_left = TAB_PADDING
	b.content_margin_right = TAB_PADDING
	return b

func set_title(text: String) -> void:
	_title.text = text


func title() -> String:
	return _title.text


## Change the window's size in place, keeping it centered.
func resize(size_px: Vector2) -> void:
	window_size = size_px
	_place(0.0)


func set_hint(text: String) -> void:
	_hint.text = text


## Fade in with a short upward slide, and a CRT click unless `sound` is false.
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


## A notch anchored into the window's right border, top or bottom.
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


## A label on solid background, so it breaks the border line it sits on.
static func _notch(text: String, font_size: int, color: Color) -> Label:
	var tab := label(text, font_size, color)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Colors.UI_BACKGROUND_SOLID
	bg.content_margin_left = 8
	bg.content_margin_right = 8
	tab.add_theme_stylebox_override("normal", bg)
	return tab


# --- Shared building blocks --------------------------------------------------

## "STORE NAME" -> "/ S T O R E   N A M E /"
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


## One selectable menu row, as the dock's terminals draw it: `> LABEL ......... right`,
## the selected one lit with a bar down its left edge. A row that can't be taken
## (`enabled` false) is drawn dim, and is never the selected one.
static func menu_row(text: String, right: String, selected: bool, height := 26.0, right_width := 130.0, enabled := true) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = height
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := box(Colors.PRIMARY_GHOST if selected else Color.TRANSPARENT, Colors.PRIMARY_DIM, 0)
	if selected:
		bg.border_width_left = 2
		bg.border_color = Colors.PRIMARY
	bg.content_margin_left = 10
	bg.content_margin_right = 10
	panel.add_theme_stylebox_override("panel", bg)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)

	var caret := label(">" if selected else " ", TEXT_SIZE, Colors.PRIMARY)
	caret.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caret)
	var name_label := label(text, TEXT_SIZE, Colors.PRIMARY if enabled else Colors.PRIMARY_DIM)
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_label)
	row.add_child(spacer())
	var aside := label(right, TEXT_SIZE, Colors.PRIMARY_DIM)
	aside.custom_minimum_size.x = right_width
	aside.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	aside.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(aside)
	return panel


## A row picked by a solid bar, as a conversation's replies and a trader's stock are: the
## selected one filled in PRIMARY with its text dark, the rest plain. `right` sits flush right
## (a price), joined to `text` by a dotted leader when `dots`. The colours are a plain row's;
## on the bar everything is dark, and a `right` drawn PRIMARY_DIM (can't pay yet) stays faded.
static func pick_row(text: String, right: String, selected: bool, font_size := TEXT_SIZE,
		text_color := Colors.CREAM, right_color := Colors.PRIMARY, dots := false) -> Control:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := box(Colors.PRIMARY if selected else Color.TRANSPARENT, Colors.PRIMARY, 0)
	bg.content_margin_left = PICK_PAD
	bg.content_margin_right = PICK_PAD
	bg.content_margin_top = 3
	bg.content_margin_bottom = 3
	panel.add_theme_stylebox_override("panel", bg)
	var ink := Colors.SPACE_BG
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var name_label := label(text, font_size, ink if selected else text_color)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if right == "" else TextServer.AUTOWRAP_OFF
	if right == "":
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	if right == "":
		return panel
	if dots:
		var leader := label(".".repeat(160), font_size, Color(ink, 0.35) if selected else Colors.PRIMARY_SUBTLE)
		leader.clip_text = true
		leader.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(leader)
	else:
		row.add_child(spacer())
	var faded := right_color == Colors.PRIMARY_DIM
	row.add_child(label(right, font_size, Color(ink, 0.5 if faded else 1.0) if selected else right_color))
	return panel


## The inset of a pick_row's text from its bar's left edge.
const PICK_PAD := 8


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


## A blank of `height` px between rows with a faint rule across its middle: what sets
## DEPART apart from the rows above.
static func gap(height: float) -> Control:
	var c := VBoxContainer.new()
	c.custom_minimum_size = Vector2(0, height)
	c.alignment = BoxContainer.ALIGNMENT_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := rule()
	line.color = Colors.PRIMARY_SUBTLE
	c.add_child(line)
	return c


static func filler() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c
