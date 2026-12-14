class_name RecordsTab
extends PagedTab

## The Log's last tab: what the pilot knows of the People, Ships and Celestial Bodies out
## here. One list down the left, one cursor through all three sections, and the Record under it
## on the right: a name and a short paragraph (Records).
##
## Only what the player has earned is listed, never `? ? ?`: a row for anything else would
## say how much there is to find. Nothing speaks from inside the Log.

var gs: GameState = null

var _records: Array[Dictionary] = []
var _row_nodes: Array[Control] = []
var _cursor := 0


func tab_title() -> String:
	return "RECORDS"


func page_word() -> String:
	return "RECORD"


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
		var line := TerminalScreen.text(parts[i], Colors.TERM if i == 0 else Colors.TERM_HIGH, TerminalScreen.READ)
		line.custom_minimum_size.x = TerminalScreen.READ_WIDTH
		line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail.add_child(line)


## The name at double height, or a long one at the page's own size on as many lines as it takes.
func _title(what: String) -> Label:
	var title := TerminalScreen.headline(what)
	if what.length() * TerminalScreen.CELL.x * 2.0 > get_viewport_rect().size.x - LIST_WIDTH - MARGIN * 3.0:
		title.add_theme_font_size_override("font_size", TerminalScreen.LARGE)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return title
