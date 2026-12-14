extends Control
class_name StartMenu

## The start menu, a terminal the screen over: the title, its rows, the version and the keys.
## UP/DOWN and ENTER, or a click.
##
## The only place a game is started or loaded. CONTINUE is whoever saved last; NEW GAME takes the
## first empty pilot (Pilots), and with all three in use asks which to erase; LOAD GAME lists
## them. SETTINGS is the pause's two pages, SettingsPage and ControlsUI, on a terminal of its own;
## TAB turns them.

## The pilot to fly as.
signal start_game(pilot: int)
signal load_game(pilot: int)

enum Screen { MAIN, LOAD, ERASE, SETTINGS, CONTROLS }

const VERSION := "V0.1"
## The pages of the settings terminal, SETTINGS and CONTROLS.
const TABS: Array[String] = ["SETTINGS", "CONTROLS"]
## The rows' width, centred under the title.
const ROWS_WIDTH := 1000.0
const ROWS_GAP := 40.0

var _frame: TerminalScreen
var _rows: VBoxContainer
var _selected_index: int = 0
var _menu_items: Array[Dictionary] = []  # [{action: Callable, enabled: bool, label: String, right: String}]
var _screen := Screen.MAIN
## The terminals over the title: the pilots, and the settings with the controls.
var _sub: TerminalScreen
var _cards: VBoxContainer
var _options: TerminalScreen
var _settings: SettingsPage
var _controls: ControlsUI
var _ask: AskBand
var _pilot := 1
var _said := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # Always process so button works when paused
	add_to_group("start_menu")

	_build()

	Controls.device_changed.connect(func(_pad: bool) -> void: _update_foot())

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

	_sub = TerminalScreen.new()
	_sub.visible = false
	add_child(_sub)
	_cards = TerminalScreen.column(int(PilotCard.GAP))
	_sub.body.add_child(_cards)
	_ask = AskBand.new(PilotCard.UNDER, 1, 15.5)  # whose it is stays in view
	_sub.add_child(_ask)

	_options = TerminalScreen.new()
	_options.visible = false
	add_child(_options)
	_options.add_tabs(TABS)
	_settings = SettingsPage.new()
	_settings.foot_changed.connect(_update_foot)
	_options.body.add_child(_settings)
	# While it is up it takes what isn't BACK or the tab keys first (it is a child).
	_controls = ControlsUI.new(_options, "BACK")
	_options.body.add_child(_controls)


func show_menu() -> void:
	visible = true
	_selected_index = 0
	_screen = Screen.MAIN
	_show_screen()


# --- Input -------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not visible:
		return
	var action := Controls.menu_action(event)
	if action == &"" and event.is_action_pressed(&"action"):
		action = &"menu_accept"
	if action == &"":
		return
	get_viewport().set_input_as_handled()
	if action == &"menu_back" and event.is_echo():
		return  # held: one press, one step back, and never on out of the game
	if _ask.visible:
		_ask.handle(action, event.is_echo())
		_update_foot()
	elif _options.visible and (action == &"menu_tab_prev" or action == &"menu_tab_next"):
		if not event.is_echo():
			_turn_options()
	elif _screen == Screen.CONTROLS:
		if action == &"menu_back":
			_back()
	elif _screen == Screen.SETTINGS:
		if not _settings.handle(action, event.is_echo()) and action == &"menu_back":
			_back()
	elif _screen == Screen.MAIN:
		_main_action(action, event.is_echo())
	else:
		_pilots_action(action, event.is_echo())


func _main_action(action: StringName, echo: bool) -> void:
	match action:
		&"menu_up", &"menu_down":
			_move_selection(1 if action == &"menu_down" else -1)
			Sfx.play("ui_move")
		&"menu_accept":
			if not echo:
				_activate_selection()
		&"menu_back":
			_on_quit_pressed()


func _pilots_action(action: StringName, echo: bool) -> void:
	match action:
		&"menu_up", &"menu_down":
			_pilot = posmod(_pilot - 1 + (1 if action == &"menu_down" else -1), Pilots.COUNT) + 1
			_said = ""
			Sfx.play("ui_move")
			_draw_cards()
		&"menu_accept":
			if not echo:
				_choose(_pilot)
		&"menu_clear":
			if _screen == Screen.LOAD and not echo and Pilots.exists(_pilot):
				Sfx.play("ui_select")
				_ask_erase(_pilot, _erased.bind(_pilot))
		&"menu_back":
			_back()


func _move_selection(direction: int) -> void:
	var new_index := _selected_index
	for attempt in _menu_items.size():
		new_index = posmod(new_index + direction, _menu_items.size())
		if _menu_items[new_index]["enabled"]:
			_selected_index = new_index
			break
	_update_display()


func _activate_selection() -> void:
	var item := _menu_items[_selected_index]
	if item["enabled"]:
		Sfx.play("ui_select")
		item["action"].call()


func _click(index: int) -> void:
	if _menu_items[index]["enabled"]:
		_selected_index = index
		_update_display()
		_activate_selection()


# --- The title's rows ----------------------------------------------------------

func _update_display() -> void:
	var last := Pilots.last_flown()
	var flown := "PILOT %d  DAY %d" % [last, Pilots.card(last)["day"]] if last > 0 else ""
	_menu_items = [
		{"label": "CONTINUE", "enabled": last > 0, "action": _load.bind(last), "right": flown},
		{"label": "NEW GAME", "enabled": true, "action": _on_new_game},
		{"label": "LOAD GAME", "enabled": last > 0, "action": _open.bind(Screen.LOAD)},
		{"label": "SETTINGS", "enabled": true, "action": _open.bind(Screen.SETTINGS)},
		{"label": "QUIT", "enabled": true, "action": _on_quit_pressed},
	]
	while not _menu_items[_selected_index]["enabled"]:
		_selected_index = (_selected_index + 1) % _menu_items.size()

	TerminalScreen.empty(_rows)
	for i in _menu_items.size():
		if i == _menu_items.size() - 1:
			_rows.add_child(TerminalScreen.gap(TerminalScreen.CELL.y / 2.0))
		var item := _menu_items[i]
		_rows.add_child(TerminalScreen.clickable(TerminalScreen.row(item["label"], item.get("right", ""),
			i == _selected_index, {"dim": not item["enabled"]}), _click.bind(i)))
	_update_foot()


func _on_new_game() -> void:
	var empty := Pilots.first_empty()
	if empty > 0:
		_start(empty)
	else:
		_open(Screen.ERASE)


func _start(pilot: int) -> void:
	start_game.emit(pilot)
	visible = false


func _load(pilot: int) -> void:
	load_game.emit(pilot)
	visible = false


func _on_quit_pressed() -> void:
	get_tree().quit()


# --- The screens over it -------------------------------------------------------

func _open(screen: Screen) -> void:
	_screen = screen
	_show_screen()
	(_options if _options.visible else _sub).animate_in()


## To the other of the settings terminal's two pages.
func _turn_options() -> void:
	_screen = Screen.CONTROLS if _screen == Screen.SETTINGS else Screen.SETTINGS
	Sfx.play("ui_move")
	_show_screen()
	_options.turn_page()


func _back() -> void:
	Sfx.play("ui_back")
	_screen = Screen.MAIN
	_show_screen()


func _show_screen() -> void:
	_said = ""
	_ask.visible = false
	_sub.visible = _screen == Screen.LOAD or _screen == Screen.ERASE
	_sub.set_place("LOAD GAME" if _screen == Screen.LOAD else "NEW GAME")
	_options.visible = _screen == Screen.SETTINGS or _screen == Screen.CONTROLS
	_options.select_tab(1 if _screen == Screen.CONTROLS else 0)
	_settings.visible = _screen == Screen.SETTINGS
	_controls.visible = _screen == Screen.CONTROLS
	match _screen:
		Screen.MAIN:
			_update_display()
		Screen.SETTINGS:
			_settings.open()
		Screen.CONTROLS:
			_controls.open()  # says its own at the foot
		_:
			_pilot = maxi(Pilots.last_flown(), 1) if _screen == Screen.LOAD else 1
			_draw_cards()


func _draw_cards() -> void:
	TerminalScreen.empty(_cards)
	_cards.add_child(TerminalScreen.gap(20.0 - PilotCard.GAP))
	for pilot in range(1, Pilots.COUNT + 1):
		_cards.add_child(TerminalScreen.clickable(PilotCard.new(pilot, Pilots.card(pilot), pilot == _pilot), _click_card.bind(pilot)))
	_update_foot()


func _click_card(pilot: int) -> void:
	_pilot = pilot
	_said = ""
	_draw_cards()
	_choose(pilot)


func _choose(pilot: int) -> void:
	Sfx.play("ui_select")
	if not Pilots.exists(pilot):
		_start(pilot)
	elif _screen == Screen.ERASE:
		_ask_erase(pilot, func() -> void:
			Pilots.erase(pilot)
			_start(pilot))
	else:
		_load(pilot)


func _ask_erase(pilot: int, then: Callable) -> void:
	_ask.ask("ERASE PILOT %d, DAY %d? IT CANNOT BE UNDONE." % [pilot, Pilots.card(pilot)["day"]], "ERASE", then)
	_update_foot()


func _erased(pilot: int) -> void:
	Pilots.erase(pilot)
	_said = "PILOT %d ERASED." % pilot
	_draw_cards()


func _update_foot() -> void:
	_frame.set_hint("%s SELECT   %s CONFIRM" % [Controls.nav_label(), Controls.label(&"menu_accept")])
	if _ask.visible:
		_sub.set_message("")
		_sub.set_hint(_ask.hint())
		return
	match _screen:
		Screen.SETTINGS:
			_options.set_message(_settings.message())
			_options.set_hint(_settings.hint("BACK")
				+ ("" if _settings.is_inside() else "   %s SWITCH" % Controls.label(&"menu_tab_next")))
		Screen.ERASE:
			_sub.set_message("ALL THREE ARE IN USE. CHOOSE ONE TO ERASE.")
			_sub.set_hint(Controls.menu_hint("ERASE", "BACK"))
		Screen.LOAD:
			_sub.set_message(_said)
			_sub.set_hint(Controls.menu_hint("FLY" if Pilots.exists(_pilot) else "NEW GAME", "BACK")
				+ ("   %s ERASE" % Controls.label(&"menu_clear") if Pilots.exists(_pilot) else ""))


## One pilot's row, tall enough for what their save says (Pilots.card), or that it is empty.
class PilotCard extends ColorRect:
	const HEIGHT := 112.0
	const GAP := 12.0
	const DAY_X := 240.0
	## The screen's y under the three of them.
	const UNDER := 440.0

	func _init(pilot: int, card: Dictionary, picked: bool) -> void:
		custom_minimum_size.y = HEIGHT
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		color = Colors.TERM_BAR_PANEL if picked else Color.TRANSPARENT
		var high := Colors.TERM_INK if picked else Colors.TERM_HIGH
		var plain := Colors.TERM_INK if picked else Colors.TERM
		var dim := Colors.TERM_INK if picked else Colors.TERM_DIM
		_put("PILOT %d" % pilot, Vector2(TerminalScreen.CELL.x, 4), high)
		if card.is_empty():
			_put("EMPTY. START A NEW GAME HERE.", Vector2(TerminalScreen.CELL.x, 46), dim)
			return
		_put("DAY %d" % card["day"], Vector2(DAY_X, 4), high)
		_put(card["place"], Vector2(TerminalScreen.CELL.x, 44), plain)
		_put("PLAYED %s   SAVED %s" % [Pilots.span(card["played"]), Pilots.ago(card["at"])],
			Vector2(TerminalScreen.CELL.x, 86), dim, TerminalScreen.SMALL)
		var credits := _put("%d CR" % card["credits"], Vector2.ZERO, high)
		credits.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		credits.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		credits.offset_left = -TerminalScreen.CELL.x
		credits.offset_right = -TerminalScreen.CELL.x
		credits.offset_top = 4
		credits.offset_bottom = 4

	func _put(what: String, at: Vector2, ink: Color, font_size := TerminalScreen.LARGE) -> Label:
		var label := TerminalScreen.text(what, ink, font_size)
		label.position = at
		add_child(label)
		return label
