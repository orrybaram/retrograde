extends Control
class_name PauseMenu

## The pause: a terminal the screen over, like the Log, with three pages. PAUSE has the two
## things to do (RESUME, and SAVE AND QUIT) over where the game stands, beside a chart of where
## the ship is; SETTINGS is SettingsPage; CONTROLS is ControlsUI. TAB turns the pages.
##
## Leaving saves. Where that is refused (Whereabouts.refusal) the row says QUIT TO MENU instead,
## and asks first, with what would be lost. There is nothing to load here: that is the start menu's.

signal resumed
signal quit_to_menu

enum Page { PAUSE, SETTINGS, CONTROLS }

const TABS: Array[String] = ["PAUSE", "SETTINGS", "CONTROLS"]
const READING_LABEL_WIDTH := 220.0
const READING_GAP := 4.0

var _frame: TerminalScreen
var _pause_page: HBoxContainer
var _rows: VBoxContainer
var _readings: VBoxContainer
var _chart: PauseChart
var _settings: SettingsPage
var _controls: ControlsUI
var _ask: AskBand
var _page := Page.PAUSE
var _selected := 0
## Why the game can't be saved here, or "": read as the pause comes up, with everything stopped.
var _refusal := ""
var _said := ""


func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("pause_menu")
	_build()
	Controls.device_changed.connect(func(_pad: bool) -> void: _update_foot())


func _build() -> void:
	_frame = TerminalScreen.new()
	_frame.small_keys = true
	add_child(_frame)
	_frame.add_tabs(TABS)

	_pause_page = HBoxContainer.new()
	_pause_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.body.add_child(_pause_page)
	var left := TerminalScreen.column()
	left.size_flags_stretch_ratio = 1.0
	left.clip_contents = true
	_pause_page.add_child(left)
	left.add_child(TerminalScreen.gap(20.0))
	_rows = TerminalScreen.column()
	left.add_child(_rows)
	left.add_child(TerminalScreen.gap(80.0))
	_readings = TerminalScreen.column(int(READING_GAP))
	left.add_child(TerminalScreen.inset(_readings))
	_pause_page.add_child(TerminalScreen.rule(true))
	_chart = PauseChart.new()
	_chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pause_page.add_child(_chart)

	_settings = SettingsPage.new()
	_settings.foot_changed.connect(_update_foot)
	_frame.body.add_child(_settings)
	_controls = ControlsUI.new(_frame)
	_frame.body.add_child(_controls)
	_ask = AskBand.new()
	_frame.add_child(_ask)
	_show_page(Page.PAUSE)


# --- Input -------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# PAUSE toggles; BACK steps back, and resumes from the top.
	if not visible:
		if event.is_action_pressed(&"pause") and _can_pause():
			_open()
			get_viewport().set_input_as_handled()
		return
	# The dev panel closes on its own ESC
	var dev_panel := get_tree().get_first_node_in_group("dev_panel") as DevPanel
	if dev_panel and dev_panel.visible:
		return

	var action := Controls.menu_action(event)
	if action == &"" and event.is_action_pressed(&"pause"):
		action = &"menu_back"
	if action == &"" and event.is_action_pressed(&"action"):
		action = &"menu_accept"
	if action == &"":
		return
	get_viewport().set_input_as_handled()
	if action == &"menu_back" and event.is_echo():
		return  # held: one press, one step back
	if _ask.visible:
		_ask.handle(action, event.is_echo())
		_update_foot()
		return
	if action == &"menu_tab_prev" or action == &"menu_tab_next":
		if not event.is_echo():
			_turn_to(posmod(_page + (-1 if action == &"menu_tab_prev" else 1), TABS.size()))
			Sfx.play("ui_move")
		return
	if _page == Page.SETTINGS and _settings.handle(action, event.is_echo()):
		return
	if action == &"menu_back":
		resume()
	elif _page == Page.PAUSE:
		match action:
			&"menu_up", &"menu_down":
				_selected = 1 - _selected
				_said = ""
				Sfx.play("ui_move")
				_draw_rows()
				_update_foot()
			&"menu_accept":
				if not event.is_echo():
					_activate(_selected)


## Whether the game is there to be paused: being played, with no other screen up (they close on
## the same key) and no launch, rest or transit half way through the dark.
func _can_pause() -> bool:
	for group in ["start_menu", "spaceport_dialogue", "gate_terminal", "core_terminal",
			"derelict_terminal", "system_map", "log_ui", "dev_panel"]:
		var screen := get_tree().get_first_node_in_group(group) as CanvasItem
		if screen and screen.visible:
			return false
	var main := get_tree().get_first_node_in_group("main")
	return not Session.is_launching() and not (main and (main.is_game_over() or main.is_dark()))


func _open() -> void:
	get_tree().paused = true
	_refusal = Whereabouts.refusal(_ship())
	_selected = 0
	_said = ""
	_ask.visible = false
	visible = true
	_frame.set_aside("DAY %d" % Calendar.day)
	_draw_readings()
	_draw_rows()
	_show_page(Page.PAUSE)
	_frame.animate_in(false)
	Sfx.play("pause")


# --- Pages -------------------------------------------------------------------

func _turn_to(page: int) -> void:
	if page == _page:
		return
	_show_page(page)
	_frame.turn_page()


func _show_page(page: int) -> void:
	_page = page as Page
	_said = ""
	_pause_page.visible = page == Page.PAUSE
	_settings.visible = page == Page.SETTINGS
	if page == Page.PAUSE and visible:
		_chart.open_map()
	else:
		_chart.close_map()
	if page == Page.SETTINGS:
		_settings.open()
	_frame.select_tab(page)
	if page == Page.CONTROLS:
		_controls.open()  # says its own at the foot
	else:
		_controls.visible = false
		_update_foot()


func page_title() -> String:
	return TABS[_page]


func _update_foot() -> void:
	if not is_node_ready() and _ask == null:
		return
	if _ask.visible:
		_frame.set_message("")
		_frame.set_hint(_ask.hint())
		return
	var switch := "   %s SWITCH" % Controls.label(&"menu_tab_next")
	match _page:
		Page.PAUSE:
			_frame.set_message(_said)
			_frame.set_hint(Controls.menu_hint("CONFIRM", "RESUME") + switch)
		Page.SETTINGS:
			_frame.set_message(_settings.message())
			_frame.set_hint(_settings.hint("RESUME") + ("" if _settings.is_inside() else switch))


func _draw_rows() -> void:
	TerminalScreen.empty(_rows)
	var labels := ["RESUME", "SAVE AND QUIT" if _refusal == "" else "QUIT TO MENU"]
	for i in labels.size():
		_rows.add_child(TerminalScreen.clickable(TerminalScreen.row(labels[i], "", i == _selected), _click.bind(i)))


func _draw_readings() -> void:
	TerminalScreen.empty(_readings)
	var gs := _game_state()
	var card := Pilots.card(Pilots.current)
	for reading in [
		["WHERE", Whereabouts.of(_ship())],
		["PILOT", str(Pilots.current)],
		["CREDITS", "%d CR" % (gs.stores if gs else 0)],
		["PLAYED", Pilots.span(gs.mission_time if gs else 0.0)],
		["LAST SAVE", "NONE YET" if card.is_empty() else Pilots.ago(card["at"])],
	]:
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var what := TerminalScreen.text(reading[0], Colors.TERM_DIM)
		what.custom_minimum_size.x = READING_LABEL_WIDTH
		line.add_child(what)
		line.add_child(TerminalScreen.text(reading[1], Colors.TERM_HIGH))
		_readings.add_child(line)


# --- What the rows do ----------------------------------------------------------

func _click(i: int) -> void:
	_selected = i
	_draw_rows()
	_activate(i)


func _activate(i: int) -> void:
	if i == 0:
		resume()
		return
	Sfx.play("ui_select")
	if _refusal != "":
		_ask_to_leave(_refusal)
	elif Save.save(_game_state(), _ship()) == OK:
		_leave()
	else:
		_ask_to_leave("THE SAVE COULD NOT BE WRITTEN.")


func _ask_to_leave(why: String) -> void:
	_ask.ask("%s QUIT AND LOSE %s?" % [why, _unsaved()], "QUIT", _leave)
	_update_foot()


## How much play the pilot's save hasn't got.
func _unsaved() -> String:
	var gs := _game_state()
	var card := Pilots.card(Pilots.current)
	return Pilots.span((gs.mission_time if gs else 0.0) - float(card.get("played", 0.0)))


func resume() -> void:
	_put_away()
	Sfx.play("ui_back")
	# A pausing radio transmission keeps the game held until it's done.
	if not RobotRadio.is_pausing():
		get_tree().paused = false
	resumed.emit()


func _leave() -> void:
	_put_away()
	get_tree().paused = false
	quit_to_menu.emit()


func _put_away() -> void:
	visible = false
	_ask.visible = false
	_controls.visible = false
	_chart.close_map()


func _ship() -> Ship:
	return get_tree().get_first_node_in_group("ship") as Ship


func _game_state() -> GameState:
	return get_tree().get_first_node_in_group("game_state") as GameState
