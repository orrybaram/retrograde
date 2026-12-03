class_name RecordsTab
extends LogTab

## The Log's last tab: what the pilot knows of the People, Ships and Celestial Bodies out
## here. One list down the left, one cursor through all three sections, and the Record under it
## on the right: a picture, a name and a short paragraph (Records).
##
## Only what the player has earned is listed, never `? ? ?`: a row for anything else would
## say how much there is to find. Nothing speaks from inside the Log.

const TEXT_SIZE := TerminalWindow.SMALL_SIZE * 2
const SMALL_SIZE := TerminalWindow.HEADER_SIZE
const TITLE_SIZE := 28
const LIST_WIDTH := 270.0
const ROW_HEIGHT := 34.0
const MOON_INDENT := 22.0
const LINE_SPACING := 10
## The most paragraphs that fit under a full-size picture.
const ROOMY := 2

var gs: GameState = null

var _scroll: ScrollContainer
var _list: VBoxContainer
var _detail: VBoxContainer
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
	columns.add_theme_constant_override("separation", 32)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size.x = LIST_WIDTH
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	LogTab.style_scroll(_scroll)
	_list = _column(0)
	_scroll.add_child(_list)
	columns.add_child(_scroll)
	columns.add_child(TerminalWindow.rule(true))
	var page := ScrollContainer.new()
	page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	LogTab.style_scroll(page)
	_detail = _column(26)
	page.add_child(_detail)
	columns.add_child(page)
	add_child(columns)


static func _column(separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", separation)
	return box


func tab_title() -> String:
	return "RECORDS"


func hint() -> String:
	return "[%s] SELECT   %s" % [Controls.nav_label(), shell_keys()]


## The key of the Record the cursor is on. For tests and playtests.
func selected_key() -> String:
	return _records[_cursor]["key"] if _cursor < _records.size() else ""


func refresh() -> void:
	var held := selected_key()
	gs = get_tree().get_first_node_in_group("game_state") as GameState
	_records = Records.earned(gs)
	_cursor = 0
	for i in _records.size():
		if _records[i]["key"] == held:
			_cursor = i  # a Record earned while the Log is open never moves the cursor off one
	_redraw()


func handle_action(action: StringName) -> bool:
	if _records.is_empty():
		return false
	match action:
		&"menu_up":
			_move_cursor(-1)
			return true
		&"menu_down":
			_move_cursor(1)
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
			if section != "":
				_list.add_child(_gap(18.0))
			section = record["section"]
			_list.add_child(TerminalWindow.label(section, SMALL_SIZE, Colors.HULL_LIGHT))
			_list.add_child(_gap(8.0))
		var row := _row(record["title"], i == _cursor, record.get("moon_of", "") in keys)
		_list.add_child(row)
		_row_nodes.append(row)
	_draw_detail()
	_follow_cursor.call_deferred()


func _row(title: String, selected: bool, indented: bool) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = ROW_HEIGHT
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# As menu_row: a solid lit row blooms under the glow and its words wash out.
	var bg := TerminalWindow.box(Colors.PRIMARY_GHOST if selected else Color.TRANSPARENT, Colors.PRIMARY, 0)
	bg.border_width_left = 3 if selected else 0
	bg.content_margin_left = 12.0 + (MOON_INDENT if indented else 0.0)
	panel.add_theme_stylebox_override("panel", bg)
	var text := TerminalWindow.label(title, TEXT_SIZE, Colors.PRIMARY if selected else Colors.TEXT_SECONDARY)
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(text)
	return panel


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
	if _cursor >= _records.size():
		return
	var record := _records[_cursor]
	var parts := Records.paragraphs(record, gs)
	var head := _column(8)
	head.add_child(TerminalWindow.label(record["title"], TITLE_SIZE, Colors.PRIMARY))
	head.add_child(TerminalWindow.label(record["sub"], SMALL_SIZE, Colors.HULL_LIGHT))
	if parts.size() > ROOMY:
		# A long Record puts a smaller picture beside its name, so all of it fits the page
		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_theme_constant_override("separation", 24)
		top.add_child(RecordPicture.new(record, RecordPicture.SMALL))
		head.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(head)
		_detail.add_child(top)
	else:
		_detail.add_child(RecordPicture.new(record))
		_detail.add_child(head)
	for i in parts.size():
		var line := TerminalWindow.label(parts[i], TEXT_SIZE, Colors.TEXT if i == 0 else Colors.PRIMARY)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_theme_constant_override("line_spacing", LINE_SPACING)
		_detail.add_child(line)


static func _gap(height: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


## Rows are rebuilt on every cursor move, so they leave the tree at once.
func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.free()
