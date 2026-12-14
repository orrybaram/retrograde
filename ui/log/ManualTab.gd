class_name ManualTab
extends PagedTab

## The Log's MANUAL tab: the ship's handbook (Manual). Its pages down the left, the one the cursor
## is on beside them with its drawing (ManualFigure). What a page blacks out is drawn as bars and
## is nowhere in the text.

const STEP_GAP := 4
## Between wrapped lines, so the bars on one don't run into those on the next.
const LINE_GAP := 4
## Between the parts of a page: tight enough that the regulator's fits without scrolling.
const PART_GAP := 12

var gs: GameState = null

var _cursor := 0


func _init() -> void:
	super()
	_detail.add_theme_constant_override("separation", PART_GAP)


func tab_title() -> String:
	return "MANUAL"


## The page the cursor is on ("4.3"). For tests and playtests.
func selected_id() -> String:
	return Manual.PAGES[_cursor]["id"]


func refresh() -> void:
	gs = get_tree().get_first_node_in_group("game_state") as GameState
	var at := _page.scroll_vertical
	_redraw()
	_page.scroll_vertical = at


func handle_action(action: StringName) -> bool:
	if action != &"menu_up" and action != &"menu_down":
		return false
	_cursor = posmod(_cursor + (1 if action == &"menu_down" else -1), Manual.PAGES.size())
	Sfx.play("ui_move")
	_redraw()
	return true


func _redraw() -> void:
	_clear(_list)
	_clear(_detail)
	_page.scroll_vertical = 0
	var progress := gs.progress if gs else null
	_list.add_child(TerminalScreen.gap(MARGIN))
	for i in Manual.PAGES.size():
		var p := Manual.PAGES[i]
		_list.add_child(TerminalScreen.row("%s  %s" % [p["id"], Manual.shown(p["title"], Manual.is_dark(p, progress))],
			"", i == _cursor, {"size": TerminalScreen.SMALL, "color": Colors.TERM}))
	var page := Manual.PAGES[_cursor]
	var dark := Manual.is_dark(page, progress)
	var head := TerminalScreen.column()
	head.add_child(_text(Manual.shown(page["title"], dark), Colors.TERM_HIGH, TerminalScreen.DOUBLE))
	head.add_child(_text(Manual.shown(page["intro"], dark), Colors.TERM_DIM))
	_detail.add_child(head)
	var steps := TerminalScreen.column(STEP_GAP)
	for i in page["steps"].size():
		var step := HBoxContainer.new()
		step.mouse_filter = Control.MOUSE_FILTER_IGNORE
		step.add_theme_constant_override("separation", int(TerminalScreen.CELL.x))
		var number := TerminalScreen.text(str(i + 1), Colors.TERM_DIM)
		number.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		step.add_child(number)
		step.add_child(_text(Manual.shown(page["steps"][i], dark), Colors.TERM_HIGH))
		steps.add_child(step)
	_detail.add_child(steps)
	if page.get("figure", false):
		_detail.add_child(ManualFigure.new(page["id"], dark))
	_detail.add_child(_text(Manual.shown(page["foot"], dark), Colors.TERM_DIM))


## `what` as Manual.shown gives it, its bars (the font's solid block) in their own colour.
func _text(what: String, color: Color, font_size := TerminalScreen.LARGE) -> RichTextLabel:
	var line := TerminalScreen.prose(font_size)
	line.add_theme_constant_override("line_separation", LINE_GAP)
	line.add_theme_color_override("default_color", color)
	var bars := RegEx.create_from_string(Manual.BAR + "+")
	line.text = bars.sub(TerminalScreen.plain(what), TerminalScreen.ink("$0", ManualFigure.BAR_COLOR), true)
	return line
