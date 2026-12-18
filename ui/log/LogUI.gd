class_name LogUI
extends Control

signal dialogue_closed

const TABS := [
	preload("res://ui/log/MapTab.gd"),
	preload("res://ui/log/ManualTab.gd"),
	preload("res://ui/log/RecordsTab.gd"),
]
const MAP_TAB := 0
const SHIP_TAB := 1
const RECORDS_TAB := 2

var gs: GameState = null

var _frame: TerminalScreen
var _tabs: Array[LogTab] = []
var _active := 0
var _shutter: Shutter


func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("log_ui")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	gs = get_tree().get_first_node_in_group("game_state") as GameState

	Controls.device_changed.connect(_on_device_changed)
	Controls.bindings_changed.connect(_on_device_changed)

	if gs:
		gs.stores_changed.connect(_refresh)
	EventBus.progress_marked.connect(_refresh)
	EventBus.ship_log_written.connect(_refresh)
	add_child(VoidGlitch.new())


func open_log(tab := RECORDS_TAB) -> void:
	get_tree().paused = true
	visible = true
	for cue in ["log_cue", "chart_cue"]:
		get_tree().call_group(cue, "clear_now")
	for t in _tabs:
		t.on_opened()
	if tab == RECORDS_TAB:
		(_tabs[tab] as RecordsTab).pick_log()
	_show_tab(tab)
	_frame.animate_in()


func open_map() -> void:
	if visible:
		_show_tab(MAP_TAB)
		Sfx.play("ui_move")
	else:
		open_log(MAP_TAB)


func install_disk() -> void:
	get_tree().paused = true
	visible = true
	_frame.visible = false
	Sfx.play("panel_in")
	_shutter.run(func() -> void:
		_frame.visible = true
		for t in _tabs:
			t.on_opened()
		_show_tab(SHIP_TAB)
		(_tabs[SHIP_TAB] as ManualTab).install())


func is_on_map() -> bool:
	return visible and _active == MAP_TAB


func close_log() -> void:
	if not visible:
		return
	visible = false
	_shutter.drop()
	_frame.visible = true
	# A pausing transmission still holds the game.
	if not RobotRadio.is_pausing():
		get_tree().paused = false
	if _tabs.is_empty():
		return
	_tabs[_active].visible = false
	_tabs[_active].on_hidden()
	dialogue_closed.emit()


func active_tab_title() -> String:
	return _tabs[_active].tab_title() if not _tabs.is_empty() else ""


func _build() -> void:
	_frame = TerminalScreen.new("", LogTab.shell_keys())
	_frame.show_maker()
	add_child(_frame)

	var titles: Array[String] = []
	for script in TABS:
		var tab: LogTab = script.new()
		tab.visible = false
		_tabs.append(tab)
		_frame.body.add_child(tab)
		titles.append(tab.tab_title())
		tab.foot_changed.connect(_update_foot.bind(tab))
	_frame.add_tabs(titles)
	_shutter = Shutter.new()
	add_child(_shutter)


func _show_tab(index: int) -> void:
	if _tabs.is_empty():
		return
	var previous := _active
	_active = clampi(index, 0, _tabs.size() - 1)
	if previous != _active and _tabs[previous].visible:
		_tabs[previous].visible = false
		_tabs[previous].on_hidden()
	for i in _tabs.size():
		_tabs[i].visible = i == _active
	_frame.select_tab(_active)
	if _active == MAP_TAB:
		_mark_chart_opened()
	var tab := _tabs[_active]
	tab.refresh()
	tab.on_shown()
	_update_foot(tab)
	if previous != _active:
		_frame.turn_page()


func _update_foot(tab: LogTab) -> void:
	if tab == _tabs[_active]:
		_frame.set_message(tab.message(), tab.message_color())
		_frame.set_hint(tab.hint())


func _mark_chart_opened() -> void:
	var game := get_tree().get_first_node_in_group("game_state") as GameState
	if game:
		game.progress.flag(Progress.CHART_OPENED)


func _refresh(_a: Variant = null, _b: Variant = null) -> void:
	if not visible or _tabs.is_empty():
		return
	_tabs[_active].refresh()
	_update_foot(_tabs[_active])


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var dev_panel := get_tree().get_first_node_in_group("dev_panel") as CanvasItem
	if dev_panel and dev_panel.visible:
		return
	# Menu keys first: TAB also opens the Log.
	var action := Controls.menu_action(event)
	if action == &"":
		return
	if _shutter.is_running():
		get_viewport().set_input_as_handled()
		return
	if not _tabs.is_empty() and _tabs[_active].holds_keys() and action != &"open_log":
		get_viewport().set_input_as_handled()
		if event.is_echo() and action in [&"menu_accept", &"menu_clear"]:
			return
		_tabs[_active].handle_action(action)
		_update_foot(_tabs[_active])
		return
	if action in [&"open_log", &"open_map", &"menu_back"]:
		get_viewport().set_input_as_handled()
		if event.is_echo():
			return
		if action == &"open_map" and not is_on_map():
			open_map()
		else:
			Sfx.play("ui_back")
			close_log()
		return
	if action == &"menu_tab_prev" or action == &"menu_tab_next":
		if not event.is_echo():
			_cycle_tab(-1 if action == &"menu_tab_prev" else 1)
			Sfx.play("ui_move")
		get_viewport().set_input_as_handled()
		return
	if not _tabs.is_empty() and _tabs[_active].handle_action(action):
		_update_foot(_tabs[_active])
		get_viewport().set_input_as_handled()


func _on_device_changed(_pad: bool = false) -> void:
	if visible and not _tabs.is_empty():
		_frame.set_hint(_tabs[_active].hint())


func _cycle_tab(direction: int) -> void:
	if _tabs.is_empty():
		return
	_show_tab((_active + direction + _tabs.size()) % _tabs.size())
