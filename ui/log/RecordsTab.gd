class_name RecordsTab
extends PagedTab

const LOG_SECTION := &"RECORD_SECTION_LOGS"
const LOGS: Array[Dictionary] = [
	{"section": LOG_SECTION, "key": "log_all", "title": &"RECORD_LOG_ALL", "log": ShipLogPage.Kind.ALL},
	{"section": LOG_SECTION, "key": "log_convos", "title": &"RECORD_LOG_CONVOS", "log": ShipLogPage.Kind.CONVOS},
	{"section": LOG_SECTION, "key": "log_system", "title": &"RECORD_LOG_SYSTEM", "log": ShipLogPage.Kind.SYSTEM},
]

var gs: GameState = null

var _records: Array[Dictionary] = []
var _row_nodes: Array[Control] = []
var _cursor := 0
var _log: ShipLogPage


func _init() -> void:
	super()
	_log = ShipLogPage.new()
	_log.visible = false
	_columns.add_child(_log)
	_log.scroll.get_v_scroll_bar().changed.connect(foot_changed.emit)


func tab_title() -> String:
	return Loc.t(&"RECORD_TAB")


func page_word() -> String:
	return Loc.t(&"RECORD_PAGE_WORD")


func page_scroll() -> ScrollContainer:
	return _log.scroll if _log.visible else super()


func message() -> String:
	return _log.message() if _log.visible else super()


func on_shown() -> void:
	_log.to_end()


func pick_log() -> void:
	_cursor = 0
	if not _records.is_empty():
		_redraw()


func selected_key() -> String:
	return _records[_cursor]["key"] if _cursor < _records.size() else ""


func refresh() -> void:
	var held := selected_key()
	var at := _page.scroll_vertical
	gs = get_tree().get_first_node_in_group("game_state") as GameState
	_records = LOGS + Records.earned(gs)
	_cursor = 0
	for i in _records.size():
		if _records[i]["key"] == held:
			_cursor = i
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
			_list.add_child(TerminalScreen.row(Loc.t(section), "", false, {"size": TerminalScreen.SMALL, "color": Colors.TERM_DIM}))
		var row := TerminalScreen.row(Loc.t(record["title"]), "", i == _cursor, {"size": TerminalScreen.SMALL,
			"indent": 4 if record.get("moon_of", "") in keys else 2, "color": Colors.TERM})
		_list.add_child(row)
		_row_nodes.append(row)
	_draw_detail()
	_follow_cursor.call_deferred()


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
	var log_kind: int = _records[_cursor].get("log", -1) if _cursor < _records.size() else -1
	_page.visible = log_kind < 0
	if log_kind >= 0:
		_log.show_log(gs.ship_log if gs else null, log_kind as ShipLogPage.Kind)
		foot_changed.emit()
		return
	_log.visible = false
	_page.scroll_vertical = 0
	if _cursor >= _records.size():
		return
	var record := _records[_cursor]
	var parts := Records.paragraphs(record, gs)
	var head := TerminalScreen.column()
	head.add_child(_title(Loc.t(record["title"])))
	head.add_child(TerminalScreen.text(Loc.t(record["sub"]).to_upper(), Colors.TERM_DIM))
	_detail.add_child(head)
	for i in parts.size():
		var line := TerminalScreen.text(parts[i], Colors.TERM if i == 0 else Colors.TERM_HIGH, TerminalScreen.READ)
		line.custom_minimum_size.x = TerminalScreen.READ_WIDTH
		line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail.add_child(line)


func _title(what: String) -> Label:
	var title := TerminalScreen.headline(what)
	if what.length() * TerminalScreen.CELL.x * 2.0 > get_viewport_rect().size.x - LIST_WIDTH - MARGIN * 3.0:
		title.add_theme_font_size_override("font_size", TerminalScreen.LARGE)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return title
