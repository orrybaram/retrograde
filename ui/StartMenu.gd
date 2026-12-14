extends Control
class_name StartMenu

## The start menu, a terminal the screen over: the title, its rows, the version and the keys.
## UP/DOWN and ENTER, or a click.

## The pilot to fly as.
signal start_game(pilot: int)
signal load_game(pilot: int)

const VERSION := "V0.1"
## The rows' width, centred under the title.
const ROWS_WIDTH := 1000.0
const ROWS_GAP := 40.0

var _frame: TerminalScreen
var _rows: VBoxContainer
var _save_exists: bool = false
var _selected_index: int = 0
var _menu_items: Array[Dictionary] = []  # [{action: Callable, enabled: bool, label: String}]
var _controls: ControlsUI

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # Always process so button works when paused
	add_to_group("start_menu")

	_build()

	# Opened over the menu; while it is up it takes every input first (it is a child).
	_controls = ControlsUI.new()
	add_child(_controls)
	Controls.device_changed.connect(func(_pad: bool) -> void: _update_footer())
	_update_footer()

	_update_display()

func _build() -> void:
	_frame = TerminalScreen.new()
	add_child(_frame)
	_frame.hide_bar()
	_frame.set_message(VERSION)
	var page := TerminalScreen.column(int(ROWS_GAP))
	page.alignment = BoxContainer.ALIGNMENT_CENTER
	_frame.body.add_child(page)
	page.add_child(TitleArt.new())
	_rows = TerminalScreen.column()
	_rows.custom_minimum_size.x = ROWS_WIDTH
	_rows.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	page.add_child(_rows)

func _input(event: InputEvent) -> void:
	if not visible:
		return

	match Controls.menu_action(event):
		&"menu_up":
			_move_selection(-1)
			Sfx.play("ui_move")
			get_viewport().set_input_as_handled()
		&"menu_down":
			_move_selection(1)
			Sfx.play("ui_move")
			get_viewport().set_input_as_handled()
		&"menu_accept":
			if not event.is_echo():
				_activate_selection()
			get_viewport().set_input_as_handled()
		&"menu_back":
			_on_quit_pressed()
			get_viewport().set_input_as_handled()
		_:
			if event.is_action_pressed(&"action"):
				_activate_selection()
				get_viewport().set_input_as_handled()

func _move_selection(direction: int) -> void:
	if _menu_items.is_empty():
		return

	var new_index = _selected_index
	var attempts = 0

	# Find next enabled item in direction
	while attempts < _menu_items.size():
		new_index = (new_index + direction + _menu_items.size()) % _menu_items.size()
		if _menu_items[new_index]["enabled"]:
			break
		attempts += 1

	if _menu_items[new_index]["enabled"]:
		_selected_index = new_index
		_update_display()

func _activate_selection() -> void:
	if _selected_index >= 0 and _selected_index < _menu_items.size():
		var item = _menu_items[_selected_index]
		if item["enabled"] and item["action"]:
			Sfx.play("ui_select")
			item["action"].call()

func _on_item_gui_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if index >= 0 and index < _menu_items.size() and _menu_items[index]["enabled"]:
			_selected_index = index
			_update_display()
			_activate_selection()

func _update_display() -> void:
	_save_exists = Pilots.last_flown() > 0

	# Build menu items list
	_menu_items.clear()
	_menu_items.append({"action": _on_load_pressed, "enabled": _save_exists, "label": "CONTINUE"})
	_menu_items.append({"action": _on_start_pressed, "enabled": true, "label": "NEW GAME"})
	_menu_items.append({"action": _controls.open, "enabled": true, "label": "CONTROLS"})
	_menu_items.append({"action": _on_quit_pressed, "enabled": true, "label": "QUIT"})

	# Ensure selected index is on an enabled item
	if not _menu_items[_selected_index]["enabled"]:
		_move_selection(1)

	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()  # a click on it may still be under way
	for i in _menu_items.size():
		if i == _menu_items.size() - 1:
			_rows.add_child(TerminalScreen.gap(TerminalScreen.CELL.y / 2.0))
		var item := _menu_items[i]
		var row := TerminalScreen.row(item["label"], "", i == _selected_index, {"dim": not item["enabled"]})
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.gui_input.connect(_on_item_gui_input.bind(i))
		_rows.add_child(row)

func _update_footer() -> void:
	_frame.set_hint("%s SELECT   %s CONFIRM" % [Controls.nav_label(), Controls.label(&"menu_accept")])

func _on_start_pressed() -> void:
	start_game.emit(maxi(Pilots.first_empty(), 1))
	visible = false

func _on_load_pressed() -> void:
	if _save_exists:
		load_game.emit(Pilots.last_flown())
		visible = false

func _on_quit_pressed() -> void:
	get_tree().quit()

func show_menu() -> void:
	visible = true
	_selected_index = 0
	_update_display()
