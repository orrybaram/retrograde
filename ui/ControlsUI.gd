class_name ControlsUI
extends Control

## The CONTROLS section of the settings (SettingsPage): every action in `Controls.ACTIONS` with
## its two keyboard and two pad bindings, grouped as listed there. It can be read from the list of
## sections, with nothing picked and only the wheel taken, until it is stepped into (`enter`).
## UP/DOWN pick a row, LEFT/RIGHT a column, CONFIRM listens for the new input (ESC or
## START cancels), CLEAR empties the slot; the wheel scrolls. PAUSE and the MENUS
## keys are shown dimmed but can't be changed. The last row puts every default back.
##
## In the half-size type, the one section with this much on it. The row picked is
## a solid bar, its slot cut out of the bar until it is the one being changed.
##
## It leaves BACK and the tab keys to the terminal it is on, which shows `message` and `hint` at
## its foot whenever `foot_changed` says to.
##
## A new input another action already uses (live at the same time) swaps over: that
## action takes this slot's old one, and the line over the keys says so.

signal foot_changed

## Where each column starts, in cells of the small type: the action, then COLUMNS.
const STARTS := [2, 23, 42, 61, 79]
const END := 97
const WHEEL_STEP := 60
## Over each group's heading, and under it.
const GROUP_GAP := 30.0
const HEADING_GAP := 8.0
const KEY := 0
const PAD := 1
## [device, slot, heading] per column, left to right.
const COLUMNS := [[KEY, 0, "KEY"], [KEY, 1, "ALT KEY"], [PAD, 0, "PAD"], [PAD, 1, "ALT PAD"]]
const RESET := &"__reset"
const TITLE := "CONTROLS"

var _scroll: ScrollContainer
var _list: VBoxContainer
## One entry per line: {"group": name} or {"id": action} or {"id": RESET}.
var _entries: Array[Dictionary] = []
var _lines: Array[Control] = []
var _row := 0
var _col := 0
## Stepped into: a row is picked, and the keys are its own.
var _inside := false
var _capturing := false
var _said := ""


func _ready() -> void:
	visible = false
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("controls_ui")
	_build()


## From the top, to be read.
func open() -> void:
	visible = true
	_start(false)


func enter() -> void:
	visible = true
	_start(true)


func _start(inside: bool) -> void:
	_inside = inside
	_capturing = false
	_row = _first_selectable()
	_col = 0
	_redraw()
	_say("")


func is_capturing() -> bool:
	return _capturing


# --- Layout ------------------------------------------------------------------

func _build() -> void:
	var page := TerminalScreen.column()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(page)
	page.add_child(TerminalScreen.inset(TerminalScreen.headline(TITLE), 6.0, 24.0))
	page.add_child(_line([""] + COLUMNS.map(func(c: Array) -> String: return c[2]), Colors.TERM_DIM))

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	LogTab.style_scroll(_scroll)
	page.add_child(_scroll)
	_list = TerminalScreen.column()
	_scroll.add_child(_list)

	for group in Controls.GROUPS:
		_add_line({"group": group})
		for a in Controls.ACTIONS:
			if a["group"] == group:
				_add_line({"id": a["id"]})
	_add_line({"group": ""})
	_add_line({"id": RESET})


func _add_line(entry: Dictionary) -> void:
	_entries.append(entry)


## What it has to say over the keys; with nothing of its own, that it is ready.
func message() -> String:
	return _said if _said != "" else "READY"


func hint() -> String:
	if _capturing:
		return "ESC/START CANCEL"
	return "%s SELECT   %s REBIND   %s CLEAR   %s BACK" % [
		"D-PAD" if Controls.using_pad else "ARROWS",
		Controls.label(&"menu_accept"), Controls.label(&"menu_clear"), Controls.label(&"menu_back")]


func _say(what: String) -> void:
	_said = what
	foot_changed.emit()


func _redraw() -> void:
	for line in _lines:
		_list.remove_child(line)
		line.free()
	_lines.clear()
	for i in _entries.size():
		_lines.append(_make_line(i))
		_list.add_child(_lines[i])
	_follow.call_deferred()


## Keeps the picked row in view, and the first one's heading with it.
func _follow() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if _row >= _lines.size() or not is_instance_valid(_lines[_row]):
		return
	if _row == _first_selectable():
		_scroll.scroll_vertical = 0
	else:
		_scroll.ensure_control_visible(_lines[_row])


func _make_line(i: int) -> Control:
	var entry := _entries[i]
	var picked := _inside and i == _row
	if entry.has("group"):
		var heading := TerminalScreen.column()
		if i > 0:
			heading.add_child(TerminalScreen.gap(GROUP_GAP))
		if entry["group"] != "":
			heading.add_child(_line([entry["group"]], Colors.TERM_DIM))
			heading.add_child(TerminalScreen.gap(HEADING_GAP))
		return heading
	if entry["id"] == RESET:
		return _line(["RESET TO DEFAULTS"], Colors.TERM_HIGH, picked)
	var id: StringName = entry["id"]
	var fixed := Controls.is_fixed(id)
	var cells: Array = [Controls.info(id)["label"]]
	for spec in COLUMNS:
		var ev := Controls.event_at(id, spec[0], spec[1])
		cells.append(Controls.event_label(ev) if ev else "--")
	if picked and _capturing:
		cells[_col + 1] = "PRESS..."
	var slot := _col + 1 if picked and not fixed and not _capturing else -1
	return _line(cells, Colors.TERM_DIM if fixed else Colors.TERM, picked, slot)


## One line of the table: `cells` from the action on, all of it a solid bar when `picked`, with
## the cell at `slot` cut out of the bar.
func _line(cells: Array, color: Color, picked := false, slot := -1) -> Control:
	var unit := TerminalScreen.SMALL / 2.0
	var bar := ColorRect.new()
	bar.color = Colors.TERM_BAR if picked else Color.TRANSPARENT
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size.y = TerminalScreen.SMALL
	for c in cells.size():
		var ink := color
		if picked:
			ink = Colors.TERM_INK
		elif cells[c] == "--":
			ink = Colors.TERM_DIM
		var label := TerminalScreen.text(cells[c], ink, TerminalScreen.SMALL)
		label.position.x = STARTS[c] * unit
		label.size.x = (STARTS[c + 1] if c + 1 < STARTS.size() else END) * unit - label.position.x - unit
		label.clip_text = true
		if c == slot:
			label.add_theme_color_override("font_color", Colors.TERM_HIGH)
			var hole := ColorRect.new()
			hole.color = Colors.TERM_GLASS
			hole.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hole.position = Vector2(label.position.x - unit, 2.0)
			hole.size = Vector2(label.size.x, TerminalScreen.SMALL - 4.0)
			bar.add_child(hole)
		bar.add_child(label)
	return bar


# --- Input -------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if not _capturing:
		if event is InputEventMouse:
			_scroll_by(event)  # the rest of the mouse is for the list of sections
			return
		if not _inside:
			return
		for owned in [&"menu_back", &"menu_tab_prev", &"menu_tab_next", &"pause"]:
			if event.is_action_pressed(owned):
				return
	# Every other key stops here, short of the page and the menu it is on.
	get_viewport().set_input_as_handled()
	if _capturing:
		_capture(event)
		return
	match Controls.menu_action(event):
		&"menu_up":
			_move_row(-1)
			Sfx.play("ui_move")
		&"menu_down":
			_move_row(1)
			Sfx.play("ui_move")
		&"menu_left":
			_move_col(-1)
			Sfx.play("ui_move")
		&"menu_right":
			_move_col(1)
			Sfx.play("ui_move")
		&"menu_accept":
			if event.is_echo():
				return
			Sfx.play("ui_select")
			_activate()
		&"menu_clear":
			Sfx.play("ui_select")
			_clear()


func _scroll_by(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed:
		return
	match button.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			_scroll.scroll_vertical -= WHEEL_STEP
		MOUSE_BUTTON_WHEEL_DOWN:
			_scroll.scroll_vertical += WHEEL_STEP


func _capture(event: InputEvent) -> void:
	if Controls.cancels_capture(event):
		_end_capture("")
		return
	var binding := Controls.capture(event, _kind())
	if binding == null:
		return
	var id := _selected_id()
	var result := Controls.rebind(id, _kind(), _slot(), binding)
	var what: String = Controls.info(id)["label"]
	var input := Controls.event_label(binding)
	if result["blocked"] != &"":
		_end_capture("%s IS KEPT FOR %s" % [input, Controls.info(result["blocked"])["label"]])
	elif result["swapped"] != &"":
		_end_capture("%s NOW ON %s   %s TOOK ITS OLD INPUT" % [what, input, Controls.info(result["swapped"])["label"]])
	else:
		_end_capture("%s NOW ON %s" % [what, input])


func _end_capture(what: String) -> void:
	_capturing = false
	_say(what)
	_redraw()


func _activate() -> void:
	var id := _selected_id()
	if id == RESET:
		Controls.reset_to_defaults()
		_say("DEFAULTS RESTORED")
		_redraw()
		return
	if Controls.is_fixed(id):
		return
	_capturing = true
	_say("PRESS THE NEW %s" % ("PAD INPUT" if _kind() == PAD else "KEY"))
	_redraw()


func _clear() -> void:
	var id := _selected_id()
	if id == RESET or Controls.is_fixed(id):
		return
	Controls.clear_binding(id, _kind(), _slot())
	_say("%s CLEARED" % Controls.info(id)["label"])
	_redraw()


func _move_row(direction: int) -> void:
	var i := _row
	for _step in _entries.size():
		i = (i + direction + _entries.size()) % _entries.size()
		if _selectable(i):
			break
	_row = i
	_say("")
	_redraw()


func _move_col(direction: int) -> void:
	_col = clampi(_col + direction, 0, COLUMNS.size() - 1)
	_redraw()


## Fixed rows are selectable too, so what they are bound to can be read; they just
## can't be changed.
func _selectable(i: int) -> bool:
	return _entries[i].has("id")


func _first_selectable() -> int:
	for i in _entries.size():
		if _selectable(i):
			return i
	return 0


func _selected_id() -> StringName:
	return _entries[_row].get("id", &"")


func _kind() -> int:
	return COLUMNS[_col][0]


func _slot() -> int:
	return COLUMNS[_col][1]
