extends Control
class_name StartMenu

signal start_game(pilot: int)
signal load_game(pilot: int)

enum Screen { MAIN, LOAD, ERASE, SETTINGS }

const VERSION := "V0.1"
const ROWS_WIDTH := 1000.0
const ROWS_GAP := 40.0

var _frame: TerminalScreen
var _menu: TerminalMenu
var _screen := Screen.MAIN
var _sub: TerminalScreen
var _cards: VBoxContainer
var _options: TerminalScreen
var _settings: SettingsPage
var _ask: AskBand
var _pilot := 1
var _said := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	_menu = TerminalMenu.new()
	_menu.clickable = true
	_menu.custom_minimum_size.x = ROWS_WIDTH
	_menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	page.add_child(_menu)

	_sub = TerminalScreen.new()
	_sub.visible = false
	add_child(_sub)
	_cards = TerminalScreen.column(int(PilotCard.GAP))
	_sub.body.add_child(_cards)
	_ask = AskBand.new(PilotCard.UNDER, 1, 15.5)
	_sub.add_child(_ask)

	_options = TerminalScreen.new(Loc.t(&"MENU_SETTINGS"))
	_options.visible = false
	add_child(_options)
	_settings = SettingsPage.new()
	_settings.foot_changed.connect(_update_foot)
	_options.body.add_child(_settings)


func show_menu() -> void:
	visible = true
	_menu.clear()
	_screen = Screen.MAIN
	_show_screen()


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
		return
	if _ask.visible:
		_ask.handle(action, event.is_echo())
		_update_foot()
	elif _screen == Screen.SETTINGS:
		if not _settings.handle(action, event.is_echo()) and action == &"menu_back":
			_back()
	elif _screen == Screen.MAIN:
		if action == &"menu_back":
			_on_quit_pressed()
		else:
			_menu.handle(action, event.is_echo())
	else:
		_pilots_action(action, event.is_echo())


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


func _update_display() -> void:
	var last := Pilots.last_flown()
	var items: Array[Dictionary] = []
	if last > 0:
		var flown := Loc.t(&"MENU_PILOT_DAY") % [last, Pilots.card(last)["day"]]
		items.append({"label": Loc.t(&"MENU_CONTINUE"), "action": _load.bind(last), "right": flown})
	items.append({"label": Loc.t(&"COMMON_NEW_GAME"), "action": _on_new_game})
	if last > 0:
		items.append({"label": Loc.t(&"MENU_LOAD_GAME"), "action": _open.bind(Screen.LOAD)})
	items.append({"label": Loc.t(&"MENU_SETTINGS"), "action": _open.bind(Screen.SETTINGS)})
	items.append({"label": Loc.t(&"MENU_QUIT"), "action": _on_quit_pressed, "gap_before": true})
	if _menu.items().size() != items.size():
		_menu.clear()
	_menu.show_items(items)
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


func _open(screen: Screen) -> void:
	_screen = screen
	_show_screen()
	(_options if _options.visible else _sub).animate_in()


func _back() -> void:
	Sfx.play("ui_back")
	_screen = Screen.MAIN
	_show_screen()


func _show_screen() -> void:
	_said = ""
	_ask.visible = false
	_sub.visible = _screen == Screen.LOAD or _screen == Screen.ERASE
	_sub.set_place(Loc.t(&"MENU_LOAD_GAME") if _screen == Screen.LOAD else Loc.t(&"COMMON_NEW_GAME"))
	_options.visible = _screen == Screen.SETTINGS
	match _screen:
		Screen.MAIN:
			_update_display()
		Screen.SETTINGS:
			_settings.open()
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
	_ask.ask(Loc.t(&"MENU_ERASE_PILOT_DAY_IT_CANNOT_BE") % [pilot, Pilots.card(pilot)["day"]], Loc.t(&"MENU_ERASE"), then)
	_update_foot()


func _erased(pilot: int) -> void:
	Pilots.erase(pilot)
	_said = Loc.t(&"MENU_PILOT_ERASED") % pilot
	_draw_cards()


func _update_foot() -> void:
	_frame.set_hint(Loc.t(&"MENU_SELECT_CONFIRM") % [Controls.nav_label(), Controls.label(&"menu_accept")])
	if _ask.visible:
		_sub.set_message("")
		_sub.set_hint(_ask.hint())
		return
	match _screen:
		Screen.SETTINGS:
			_options.set_message(_settings.message())
			_options.set_hint(_settings.hint(Loc.t(&"COMMON_BACK")))
		Screen.ERASE:
			_sub.set_message(Loc.t(&"MENU_ALL_THREE_ARE_IN_USE_CHOOSE"))
			_sub.set_hint(Controls.menu_hint(Loc.t(&"MENU_ERASE"), Loc.t(&"COMMON_BACK")))
		Screen.LOAD:
			_sub.set_message(_said)
			_sub.set_hint(Controls.menu_hint(Loc.t(&"MENU_FLY") if Pilots.exists(_pilot) else Loc.t(&"COMMON_NEW_GAME"), Loc.t(&"COMMON_BACK"))
				+ ("   " + Loc.t(&"MENU_ERASE_HINT") % Controls.label(&"menu_clear") if Pilots.exists(_pilot) else ""))

class PilotCard extends ColorRect:
	const HEIGHT := 112.0
	const GAP := 12.0
	const DAY_X := 240.0
	const UNDER := 440.0

	func _init(pilot: int, card: Dictionary, picked: bool) -> void:
		custom_minimum_size.y = HEIGHT
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		color = Colors.TERM_BAR_PANEL if picked else Color.TRANSPARENT
		var high := Colors.TERM_INK if picked else Colors.TERM_HIGH
		var plain := Colors.TERM_INK if picked else Colors.TERM
		var dim := Colors.TERM_INK if picked else Colors.TERM_DIM
		_put(Loc.t(&"MENU_PILOT") % pilot, Vector2(TerminalScreen.CELL.x, 4), high)
		if card.is_empty():
			_put(Loc.t(&"MENU_EMPTY_START_A_NEW_GAME_HERE"), Vector2(TerminalScreen.CELL.x, 46), dim)
			return
		_put(Loc.t(&"COMMON_DAY") % card["day"], Vector2(DAY_X, 4), high)
		_put(card["place"], Vector2(TerminalScreen.CELL.x, 44), plain)
		_put(Loc.t(&"MENU_PLAYED_SAVED") % [Pilots.span(card["played"]), Pilots.ago(card["at"])],
			Vector2(TerminalScreen.CELL.x, 86), dim, TerminalScreen.SMALL)
		var credits := _put(Loc.t(&"COMMON_CREDITS") % card["credits"], Vector2.ZERO, high)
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
