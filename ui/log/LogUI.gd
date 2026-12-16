class_name LogUI
extends Control

## The Log: the player's own screen, kept by the ship, not by the Titan. A tabbed
## terminal, the screen over: the Map tab carries the star chart, then the Ship tab its manual;
## the Records tab holds the ship's log and what the pilot knows of people, ships and worlds.
## "M" or TAB opens it on the chart and "I" on the ship's log (Main); once it is up TAB turns the
## tabs, and "I", "M" on the chart or ESC closes it. The game is paused for as long as it is up.
##
## No Automaton speaks from inside the Log — it is the player's own instrument, read
## alone. UNIT-7 is met at SRV-7 and heard on the radio, never carried around in a menu.
##
## Built in code from TerminalScreen + LogTab subclasses; the .tscn is just the root.
## Adding a tab is one LogTab subclass plus one entry in TABS.

signal dialogue_closed

## The tabs, in the bar's order.
const TABS := [
	preload("res://ui/log/MapTab.gd"),
	preload("res://ui/log/ManualTab.gd"),
	preload("res://ui/log/RecordsTab.gd"),
]
## Where the star chart sits in TABS, for "M" to open straight onto it.
const MAP_TAB := 0
## The ship's manual (ManualTab).
const SHIP_TAB := 1
## The ship's log is at the top of it: what "I" opens on.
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

	# Key names in the hint follow the device in hand.
	Controls.device_changed.connect(_on_device_changed)
	Controls.bindings_changed.connect(_on_device_changed)

	# Live updates while open
	if gs:
		gs.stores_changed.connect(_refresh)
	# Records and log lines that land while the Log is up show without reopening it.
	EventBus.progress_marked.connect(_refresh)
	EventBus.ship_log_written.connect(_refresh)
	# The Log and its chart are instruments too: out in the Void they glitch with the HUD
	add_child(VoidGlitch.new())


## Opens on `tab`; the Records open on the ship's log.
func open_log(tab := RECORDS_TAB) -> void:
	get_tree().paused = true
	visible = true
	# The cues that point here stand still with the game, so they can't see it's up
	for cue in ["log_cue", "chart_cue"]:
		get_tree().call_group(cue, "clear_now")
	for t in _tabs:
		t.on_opened()
	if tab == RECORDS_TAB:
		(_tabs[tab] as RecordsTab).pick_log()
	_show_tab(tab)
	_frame.animate_in()


## Onto the star chart: open the Log there, or switch to it if the Log is already up.
func open_map() -> void:
	if visible:
		_show_tab(MAP_TAB)
		Sfx.play("ui_move")
	else:
		open_log(MAP_TAB)


## MOSS's data disk: the screen that is up snaps to the ship's manual, and the disk goes in there
## (ManualTab.install).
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
	# A pausing radio transmission keeps the game held until it's done.
	if not RobotRadio.is_pausing():
		get_tree().paused = false
	if _tabs.is_empty():
		return
	_tabs[_active].visible = false
	_tabs[_active].on_hidden()
	dialogue_closed.emit()


## Title of the tab currently up, e.g. "SHIP". For tests and playtests.
func active_tab_title() -> String:
	return _tabs[_active].tab_title() if not _tabs.is_empty() else ""


# --- Layout ------------------------------------------------------------------

func _build() -> void:
	_frame = TerminalScreen.new("", LogTab.shell_keys())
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


## Open `index`'s tab: light its word, hide the tab that was up, and hand the foot of
## the screen over to the one now in front.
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
	# The chart has been seen: its cue (ChartCue) is done for good
	if _active == MAP_TAB:
		_mark_chart_opened()
	var tab := _tabs[_active]
	tab.refresh()
	tab.on_shown()
	_update_foot(tab)
	if previous != _active:
		_frame.turn_page()


## What the tab that is up has to say, and its keys.
func _update_foot(tab: LogTab) -> void:
	if tab == _tabs[_active]:
		_frame.set_message(tab.message(), tab.message_color())
		_frame.set_hint(tab.hint())


func _mark_chart_opened() -> void:
	var game := get_tree().get_first_node_in_group("game_state") as GameState
	if game:
		game.progress.flag(Progress.CHART_OPENED)


# --- Content -----------------------------------------------------------------

## Signal args vary; ignore them.
func _refresh(_a: Variant = null, _b: Variant = null) -> void:
	if not visible or _tabs.is_empty():
		return
	_tabs[_active].refresh()
	_update_foot(_tabs[_active])


# --- Input -------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not visible:
		return
	# The dev panel owns every key while it is up
	var dev_panel := get_tree().get_first_node_in_group("dev_panel") as CanvasItem
	if dev_panel and dev_panel.visible:
		return
	# A menu's own keys come first, so TAB turns the tabs in here though it opened the Log
	var action := Controls.menu_action(event)
	if action == &"":
		return
	if _shutter.is_running():
		get_viewport().set_input_as_handled()
		return
	# A window up in the tab (the manual's service lock) has every key but the Log's own
	if not _tabs.is_empty() and _tabs[_active].holds_keys() and action != &"open_log":
		get_viewport().set_input_as_handled()
		# A held CONFIRM or DEL does it once: its repeats would pick or take off a row each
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
	# Everything else is the active tab's to take. An action it takes can change what its
	# hint offers (the chart's CLEAR comes and goes with a tracking point).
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
