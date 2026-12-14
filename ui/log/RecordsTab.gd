class_name RecordsTab
extends LogTab

## The Log's last tab: what the pilot knows of the People, Ships and Celestial Bodies out
## here. One list down the left, one cursor through all three sections, and the Record under it
## on the right: a name and a short paragraph (Records).
##
## A Record longer than the screen scrolls: the glide keys (LogTab.glide) or the wheel.
##
## Only what the player has earned is listed, never `? ? ?`: a row for anything else would
## say how much there is to find. Nothing speaks from inside the Log.

## The list, at half size so it can grow without scrolling.
const LIST_WIDTH := 350.0
const MARGIN := 20.0

var gs: GameState = null

var _scroll: ScrollContainer
var _list: VBoxContainer
var _detail: VBoxContainer
var _page: ScrollContainer
var _records: Array[Dictionary] = []
var _row_nodes: Array[Control] = []
var _cursor := 0


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var columns := HBoxContainer.new()
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 0)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size.x = LIST_WIDTH
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	LogTab.style_scroll(_scroll)
	_list = TerminalScreen.column()
	_scroll.add_child(_list)
	columns.add_child(_scroll)
	columns.add_child(TerminalScreen.rule(true))
	_page = ScrollContainer.new()
	_page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	LogTab.style_scroll(_page)
	_detail = TerminalScreen.column(int(MARGIN))
	_page.add_child(TerminalScreen.inset(_detail, MARGIN, MARGIN))
	columns.add_child(_page)
	_page.get_v_scroll_bar().changed.connect(foot_changed.emit)
	_page.get_v_scroll_bar().value_changed.connect(func(_at: float) -> void: foot_changed.emit())
	add_child(columns)


func tab_title() -> String:
	return "RECORDS"


## Whether the Record runs past the foot of the screen.
func can_scroll() -> bool:
	var bar := _page.get_v_scroll_bar()
	return bar.max_value > bar.page


func message() -> String:
	if not can_scroll():
		return ""
	var bar := _page.get_v_scroll_bar()
	return "MORE" if _page.scroll_vertical < int(bar.max_value - bar.page) else "END OF RECORD"


func hint() -> String:
	var scroll := "%s SCROLL   " % LogTab.glide_keys() if can_scroll() else ""
	return "%s SELECT   %s%s" % [Controls.nav_label(), scroll, shell_keys()]


func _process(delta: float) -> void:
	if is_visible_in_tree():
		LogTab.glide(_page, delta)


## The key of the Record the cursor is on. For tests and playtests.
func selected_key() -> String:
	return _records[_cursor]["key"] if _cursor < _records.size() else ""


func refresh() -> void:
	var held := selected_key()
	var at := _page.scroll_vertical
	gs = get_tree().get_first_node_in_group("game_state") as GameState
	_records = Records.earned(gs)
	_cursor = 0
	for i in _records.size():
		if _records[i]["key"] == held:
			_cursor = i  # a Record earned while the Log is open never moves the cursor off one
	_redraw()
	if selected_key() == held:
		_page.scroll_vertical = at


func handle_action(action: StringName) -> bool:
	if _records.is_empty():
		return false
	match action:
		&"menu_up":
			_move_cursor(-1)
			Sfx.play("ui_move")
			return true
		&"menu_down":
			_move_cursor(1)
			Sfx.play("ui_move")
			return true
	return false


func _move_cursor(direction: int) -> void:
	_cursor = posmod(_cursor + direction, _records.size())
	_redraw()


func _redraw() -> void:
	_clear(_list)
	_row_nodes.clear()
	var keys := _records.map(func(r: Dictionary) -> String: return r["key"])
	var section := ""
	for i in _records.size():
		var record := _records[i]
		if record["section"] != section:
			_list.add_child(TerminalScreen.gap(MARGIN))
			section = record["section"]
			_list.add_child(TerminalScreen.row(section, "", false, {"size": TerminalScreen.SMALL, "color": Colors.TERM_DIM}))
		var row := TerminalScreen.row(record["title"], "", i == _cursor, {"size": TerminalScreen.SMALL,
			"indent": 4 if record.get("moon_of", "") in keys else 2, "color": Colors.TERM})
		_list.add_child(row)
		_row_nodes.append(row)
	_draw_detail()
	_follow_cursor.call_deferred()


## The list keeps the cursor in view, and its section's heading with the first row.
func _follow_cursor() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if _cursor >= _row_nodes.size() or not is_instance_valid(_row_nodes[_cursor]):
		return
	if _cursor == 0:
		_scroll.scroll_vertical = 0
	else:
		_scroll.ensure_control_visible(_row_nodes[_cursor])


func _draw_detail() -> void:
	_clear(_detail)
	_page.scroll_vertical = 0
	if _cursor >= _records.size():
		return
	var record := _records[_cursor]
	var parts := Records.paragraphs(record, gs)
	var head := TerminalScreen.column()
	head.add_child(_title(record["title"]))
	head.add_child(TerminalScreen.text(record["sub"].to_upper(), Colors.TERM_DIM))
	_detail.add_child(head)
	for i in parts.size():
		var line := TerminalScreen.text(parts[i], Colors.TERM if i == 0 else Colors.TERM_HIGH)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail.add_child(line)


## The name at double height, or a long one at the page's own size on as many lines as it takes.
func _title(what: String) -> Label:
	var title := TerminalScreen.headline(what)
	if what.length() * TerminalScreen.CELL.x * 2.0 > get_viewport_rect().size.x - LIST_WIDTH - MARGIN * 3.0:
		title.add_theme_font_size_override("font_size", TerminalScreen.LARGE)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return title


## Rows are rebuilt on every cursor move, so they leave the tree at once.
func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.free()
