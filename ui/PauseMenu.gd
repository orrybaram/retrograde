extends Control
class_name PauseMenu

## The pause menu: a small flat panel of the terminal's over the stopped game, no glass on it.
## UP/DOWN and ENTER, or a click; LEFT/RIGHT turn the sound.

signal resumed
signal quit_to_menu

const WIDTH := 560.0

var _rows: VBoxContainer
var _selected_index: int = 0
var _menu_items: Array[Dictionary] = []
var _controls: ControlsUI

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("pause_menu")

	_build()

	# Opened over the menu; while it is up it takes every input first (it is a child).
	_controls = ControlsUI.new()
	add_child(_controls)

	_build_menu_items()

func _build() -> void:
	theme = TerminalScreen.terminal_theme()
	var dim := ColorRect.new()
	dim.color = Colors.MODAL_DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = WIDTH
	panel.add_theme_stylebox_override("panel", TerminalScreen.fill(Colors.TERM_GLASS))
	center.add_child(panel)
	var column := TerminalScreen.column()
	panel.add_child(column)
	column.add_child(TerminalScreen.row("PAUSED", "", true, {"bar": Colors.TERM_BAR_PANEL}))
	column.add_child(TerminalScreen.gap(20.0))
	_rows = TerminalScreen.column()
	column.add_child(_rows)
	column.add_child(TerminalScreen.gap(20.0))

func _input(event: InputEvent) -> void:
	# PAUSE toggles; BACK also resumes once paused.
	if event.is_action_pressed(&"pause") or (visible and event.is_action_pressed(&"menu_back")):
		# The dev panel closes on its own ESC; don't pause behind it.
		var dev_panel = get_tree().get_first_node_in_group("dev_panel") as DevPanel
		if dev_panel and dev_panel.visible:
			return
		# If the Log or the map is visible, let them handle it instead
		var log_screen = get_tree().get_first_node_in_group("log_ui") as LogUI
		if log_screen and log_screen.visible:
			return
		var system_map = get_tree().get_first_node_in_group("system_map") as SystemMap
		if system_map and system_map.visible:
			return

		if visible:
			_on_resume_pressed()
			get_viewport().set_input_as_handled()
		else:
			_show_pause_menu()
			# Only consume ESC if we actually paused; otherwise let the open
			# dialogue/store close itself.
			if visible:
				get_viewport().set_input_as_handled()
		return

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
		&"menu_left", &"menu_right":
			if _menu_items[_selected_index].get("adjust"):
				_menu_items[_selected_index]["adjust"].call(1 if Controls.menu_action(event) == &"menu_right" else -1)
			get_viewport().set_input_as_handled()
		_:
			if event.is_action_pressed(&"action"):
				_activate_selection()
				get_viewport().set_input_as_handled()

func _show_pause_menu() -> void:
	# Don't pause if we're on the start menu
	var start_menu = get_tree().get_first_node_in_group("start_menu") as StartMenu
	if start_menu and start_menu.visible:
		return

	# Don't pause on game over (the robot's relaunch call is up)
	var main = get_tree().get_first_node_in_group("main")
	if main and main.is_game_over():
		return

	# Don't pause if another dialogue is open
	var spaceport = get_tree().get_first_node_in_group("spaceport_dialogue") as SpacePortDialogue
	if spaceport and spaceport.visible:
		return
	var gate_terminal = get_tree().get_first_node_in_group("gate_terminal") as GateTerminal
	if gate_terminal and gate_terminal.visible:
		return
	var core_terminal = get_tree().get_first_node_in_group("core_terminal") as CoreTerminal
	if core_terminal and core_terminal.visible:
		return
	var derelict_terminal := get_tree().get_first_node_in_group("derelict_terminal") as CanvasItem
	if derelict_terminal and derelict_terminal.visible:
		return
	var system_map = get_tree().get_first_node_in_group("system_map") as SystemMap
	if system_map and system_map.visible:
		return
	var log_screen = get_tree().get_first_node_in_group("log_ui") as LogUI
	if log_screen and log_screen.visible:
		return
	var dev_panel = get_tree().get_first_node_in_group("dev_panel") as DevPanel
	if dev_panel and dev_panel.visible:
		return

	visible = true
	get_tree().paused = true
	_selected_index = 0
	_update_menu_display()
	Sfx.play("pause")

func _move_selection(direction: int) -> void:
	if _menu_items.is_empty():
		return

	var new_index = _selected_index
	var attempts = 0

	while attempts < _menu_items.size():
		new_index = (new_index + direction + _menu_items.size()) % _menu_items.size()
		if _menu_items[new_index]["enabled"]:
			break
		attempts += 1

	if _menu_items[new_index]["enabled"]:
		_selected_index = new_index
		_update_menu_display()

func _activate_selection() -> void:
	if _selected_index >= 0 and _selected_index < _menu_items.size():
		var item = _menu_items[_selected_index]
		if item["enabled"] and item["action"]:
			# RESUME sounds its own close, SOUND its new level
			if item["action"] != _on_resume_pressed and not item.get("adjust"):
				Sfx.play("ui_select")
			item["action"].call()

func _on_item_gui_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if index >= 0 and index < _menu_items.size() and _menu_items[index]["enabled"]:
			_selected_index = index
			_update_menu_display()
			_activate_selection()

func _build_menu_items() -> void:
	_menu_items.clear()
	_menu_items.append({"action": _on_resume_pressed, "enabled": true, "label": "RESUME"})
	_menu_items.append({"action": _controls.open, "enabled": true, "label": "CONTROLS"})
	# Left/right turn it; accept (or a click) steps it up, wrapping from full to silent
	_menu_items.append({"action": _cycle_volume, "adjust": _adjust_volume, "enabled": true, "label": "SOUND"})
	_menu_items.append({"action": _on_quit_pressed, "enabled": true, "label": "QUIT TO MENU"})

func _update_menu_display() -> void:
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()  # a click on it may still be under way
	for i in _menu_items.size():
		if i == _menu_items.size() - 1:
			_rows.add_child(TerminalScreen.gap(20.0))
		var item := _menu_items[i]
		var row := TerminalScreen.row(item["label"], volume_text() if item.get("adjust") else "", i == _selected_index,
			{"dim": not item["enabled"], "bar": Colors.TERM_BAR_PANEL})
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.gui_input.connect(_on_item_gui_input.bind(i))
		_rows.add_child(row)

## The SOUND row's right side: "< 60% >" (OFF at 0).
static func volume_text() -> String:
	var pct := int(round(Sfx.volume * 100.0))
	return "< %s >" % ("OFF" if pct == 0 else "%d%%" % pct)

func _adjust_volume(dir: int) -> void:
	Sfx.step_volume(dir)
	_update_menu_display()
	Sfx.play("ui_move")  # heard at the new level

func _cycle_volume() -> void:
	Sfx.set_volume(0.0 if Sfx.volume >= 1.0 else Sfx.volume + Sfx.VOLUME_STEP)
	_update_menu_display()
	Sfx.play("ui_move")  # heard at the new level

func _on_resume_pressed() -> void:
	visible = false
	Sfx.play("ui_back")
	# A pausing radio transmission keeps the game held until it's done.
	if not RobotRadio.is_pausing():
		get_tree().paused = false
	resumed.emit()

func _on_quit_pressed() -> void:
	visible = false
	get_tree().paused = false
	quit_to_menu.emit()
