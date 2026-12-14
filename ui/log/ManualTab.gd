class_name ManualTab
extends LogTab

## The Log's MANUAL tab: the ship's handbook (Manual). Its pages down the left, the one the cursor
## is on beside them with its drawing (ManualFigure). What a page blacks out is drawn as bars and
## is nowhere in the text.

const TEXT_SIZE := TerminalWindow.SMALL_SIZE * 2
const LIST_SIZE := TerminalWindow.HEADER_SIZE
const TITLE_SIZE := 24
const LIST_WIDTH := 300.0
const ROW_HEIGHT := 34.0
const NUMBER_WIDTH := 36.0
const LINE_SPACING := 10

var gs: GameState = null

var _list: VBoxContainer
var _page: VBoxContainer
var _cursor := 0


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var columns := HBoxContainer.new()
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 32)
	_list = _column(0)
	_list.custom_minimum_size.x = LIST_WIDTH
	_list.size_flags_horizontal = Control.SIZE_FILL
	columns.add_child(_list)
	columns.add_child(TerminalWindow.rule(true))
	_page = _column(22)
	columns.add_child(_page)
	add_child(columns)


static func _column(separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", separation)
	return box


func tab_title() -> String:
	return "MANUAL"


func hint() -> String:
	return "[%s] SELECT   %s" % [Controls.nav_label(), shell_keys()]


## The page the cursor is on ("4.3"). For tests and playtests.
func selected_id() -> String:
	return Manual.PAGES[_cursor]["id"]


func refresh() -> void:
	gs = get_tree().get_first_node_in_group("game_state") as GameState
	_redraw()


func handle_action(action: StringName) -> bool:
	if action != &"menu_up" and action != &"menu_down":
		return false
	_cursor = posmod(_cursor + (1 if action == &"menu_down" else -1), Manual.PAGES.size())
	Sfx.play("ui_move")
	_redraw()
	return true


func _redraw() -> void:
	_clear(_list)
	_clear(_page)
	var progress := gs.progress if gs else null
	for i in Manual.PAGES.size():
		var p := Manual.PAGES[i]
		_list.add_child(_row("%s  %s" % [p["id"], Manual.shown(p["title"], Manual.is_dark(p, progress))], i == _cursor))
	var page := Manual.PAGES[_cursor]
	var dark := Manual.is_dark(page, progress)
	_page.add_child(_text("%s  %s" % [page["id"], Manual.shown(page["title"], dark)], TITLE_SIZE, Colors.PRIMARY))
	_page.add_child(_text(Manual.shown(page["intro"], dark), TEXT_SIZE, Colors.TEXT))
	var steps := _column(16)
	for i in page["steps"].size():
		var step := HBoxContainer.new()
		step.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var number := TerminalWindow.label(str(i + 1), TEXT_SIZE, Colors.HULL_LIGHT)
		number.custom_minimum_size.x = NUMBER_WIDTH
		number.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		step.add_child(number)
		step.add_child(_text(Manual.shown(page["steps"][i], dark), TEXT_SIZE, Colors.TEXT))
		steps.add_child(step)
	_page.add_child(steps)
	_page.add_child(_text(Manual.shown(page["foot"], dark), LIST_SIZE, Colors.HULL_LIGHT))
	if page.get("figure", false):
		_page.add_child(ManualFigure.new(page["id"], dark))


## `text` as Manual.shown gives it, each run of bars a solid block in the font's own widths (a BAR
## is not in the game's font).
func _text(text: String, font_size: int, color: Color) -> RichTextLabel:
	var line := RichTextLabel.new()
	line.bbcode_enabled = true
	line.fit_content = true
	line.scroll_active = false
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_theme_font_size_override("normal_font_size", font_size)
	line.add_theme_color_override("default_color", color)
	line.add_theme_constant_override("line_separation", LINE_SPACING)
	var bars := RegEx.create_from_string(Manual.BAR + "+")
	var ink := Colors.hex(ManualFigure.BAR_COLOR)
	var out := text
	for m: RegExMatch in _reversed(bars.search_all(text)):
		out = out.left(m.get_start()) + "[bgcolor=#%s][color=#%s]%s[/color][/bgcolor]" % [
			ink, ink, "0".repeat(m.get_string().length())] + out.substr(m.get_end())
	line.text = out
	return line


static func _reversed(found: Array[RegExMatch]) -> Array[RegExMatch]:
	found.reverse()
	return found


func _row(title: String, selected: bool) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = ROW_HEIGHT
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# As the Records': a solid lit row blooms under the glow and its words wash out.
	var bg := TerminalWindow.box(Colors.PRIMARY_GHOST if selected else Color.TRANSPARENT, Colors.PRIMARY, 0)
	bg.border_width_left = 3 if selected else 0
	bg.content_margin_left = 12.0
	panel.add_theme_stylebox_override("panel", bg)
	var text := _text(title, LIST_SIZE, Colors.PRIMARY if selected else Colors.TEXT_SECONDARY)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override("line_separation", 0)
	panel.add_child(text)
	return panel


func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.free()
