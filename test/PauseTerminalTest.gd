extends GdUnitTestSuite

## The pause terminal, the settings page and the start menu's pilots, by their keys.

var _was_active := false
var _was_file := ""
var _port: Control


func before_test() -> void:
	# Pilot files of the test's own, as a playtest has
	_was_active = Playtest.active
	_was_file = Pilots.save_file
	Playtest.active = true
	Pilots.save_file = "user://pause_terminal_test.cfg"
	Playtest._erase_pilots()
	Pilots.current = 1
	_port = auto_free(Control.new()) as Control
	_port.size = Vector2(1280, 720)
	add_child(_port)


func after_test() -> void:
	for section in Settings.SECTIONS.size():
		Settings.reset(section)
	Playtest._erase_pilots()
	Playtest.active = _was_active
	Pilots.save_file = _was_file
	get_tree().paused = false
	await await_idle_frame()  # rows drawn over are freed a frame late


func _press(node: Node, action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	node._input(event)


## The key still down, repeating.
func _held(node: Node, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	event.echo = true
	node._input(event)


func _text(node: Node) -> String:
	var out := ""
	if node is CanvasItem and not (node as CanvasItem).visible:
		return out
	if node is Label or node is RichTextLabel:
		out += str(node.get("text")) + "\n"
	for child in node.get_children():
		out += _text(child)
	return out


func _save(pilot: int, day := 1) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("calendar", "day", day)
	cfg.set_value(SaveSnapshot.PILOT_SECTION, SaveSnapshot.SAVED_AT_KEY, 100.0 * pilot)
	cfg.save(Pilots.save_path(pilot))


func _ship() -> Ship:
	var ship := load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	ship.name = "Ship"
	_port.add_child(ship)
	return ship


# --- Settings ---

func test_a_level_is_turned_and_enter_takes_it_round() -> void:
	var page := SettingsPage.new()
	_port.add_child(page)
	page.open()
	assert_bool(page.handle(&"menu_back")).is_false()  # the terminal's, from the sections
	page.handle(&"menu_accept")
	page.handle(&"menu_accept")
	assert_int(Settings.choice(&"master")).is_equal(0)
	page.handle(&"menu_left")
	assert_int(Settings.choice(&"master")).is_equal(0)
	page.handle(&"menu_right")
	assert_int(Settings.choice(&"master")).is_equal(1)
	assert_bool(page.handle(&"menu_back")).is_true()
	assert_bool(page.is_inside()).is_false()


func test_every_setting_is_on_a_page_and_every_section_resets() -> void:
	var page := SettingsPage.new()
	_port.add_child(page)
	page.open()
	for i in Settings.SECTIONS.size():
		var rows: Array = Settings.SECTIONS[i]["rows"]
		for r in rows:
			assert_str(_text(page)).contains(Loc.t(r["label"]))
			Settings.step(r["id"], -1)
		page.handle(&"menu_accept")
		for r in rows:
			assert_str(page.message()).is_equal(Loc.t(r["help"]))
			page.handle(&"menu_down")
		page.handle(&"menu_accept")
		for r in rows:
			assert_int(Settings.choice(r["id"])).is_equal(r["default"])
		page.handle(&"menu_back")
		page.handle(&"menu_down")


# --- Pause ---

func test_quitting_where_saving_is_refused_asks_and_starts_on_no() -> void:
	var gs := auto_free(GameState.new()) as GameState
	_port.add_child(gs)
	var ship := _ship()
	ship.state_machine.current_state = ship.state_machine.states["HarvestingState"]
	gs.mission_time = 400.0
	var pause := (load("res://ui/PauseMenu.tscn") as PackedScene).instantiate() as PauseMenu
	_port.add_child(pause)
	var quits := [0]
	pause.quit_to_menu.connect(func() -> void: quits[0] += 1)
	_press(pause, &"pause")
	assert_bool(pause.visible).is_true()
	assert_str(_text(pause)).contains("QUIT TO MENU").not_contains("SAVE AND QUIT")
	_press(pause, &"menu_down")
	_press(pause, &"menu_accept")
	assert_str(_text(pause)).contains("NO SAVING MID-CUT. QUIT AND LOSE 6 MIN?")
	_press(pause, &"menu_accept")
	assert_int(quits[0]).is_equal(0)
	assert_bool(pause.visible).is_true()
	_press(pause, &"menu_accept")
	_press(pause, &"menu_up")
	_press(pause, &"menu_accept")
	assert_int(quits[0]).is_equal(1)
	assert_bool(Pilots.exists(1)).is_false()


func test_quitting_anywhere_calm_saves() -> void:
	var gs := auto_free(GameState.new()) as GameState
	_port.add_child(gs)
	_ship()
	gs.stores = 31
	var pause := (load("res://ui/PauseMenu.tscn") as PackedScene).instantiate() as PauseMenu
	_port.add_child(pause)
	_press(pause, &"pause")
	_press(pause, &"menu_down")
	_press(pause, &"menu_accept")
	assert_bool(pause.visible).is_false()
	assert_int(Pilots.card(1)["credits"]).is_equal(31)


func test_the_pause_holds_off_while_a_launch_is_under_way() -> void:
	var pause := (load("res://ui/PauseMenu.tscn") as PackedScene).instantiate() as PauseMenu
	_port.add_child(pause)
	Session._launching = true
	_press(pause, &"pause")
	Session._launching = false
	assert_bool(pause.visible).is_false()


## The Log's chart is the one everything else looks for.
func test_the_chart_beside_it_is_not_the_system_map() -> void:
	var pause := (load("res://ui/PauseMenu.tscn") as PackedScene).instantiate() as PauseMenu
	_port.add_child(pause)
	for node in get_tree().get_nodes_in_group("system_map"):
		assert_bool(pause.is_ancestor_of(node)).is_false()


# --- Start menu ---

func _start_menu() -> StartMenu:
	var menu := (load("res://ui/StartMenu.tscn") as PackedScene).instantiate() as StartMenu
	_port.add_child(menu)
	return menu


func test_no_continue_or_load_game_with_no_pilots() -> void:
	var menu := _start_menu()
	var text := _text(menu)
	assert_str(text).not_contains("CONTINUE").not_contains("LOAD GAME")
	assert_str(text).contains("NEW GAME").contains("SETTINGS").contains("QUIT")
	assert_str(menu._menu.selected_label()).is_equal("NEW GAME")


func test_erasing_the_last_pilot_hides_continue_and_load_game() -> void:
	_save(1)
	var menu := _start_menu()
	assert_str(_text(menu)).contains("CONTINUE").contains("LOAD GAME")
	_press(menu, &"menu_down")
	_press(menu, &"menu_down")
	_press(menu, &"menu_accept")
	_press(menu, &"menu_clear")
	_press(menu, &"menu_up")
	_press(menu, &"menu_accept")
	_press(menu, &"menu_back")
	assert_str(_text(menu)).not_contains("CONTINUE").not_contains("LOAD GAME")
	assert_str(menu._menu.selected_label()).is_equal("NEW GAME")


func test_new_game_takes_the_first_empty_pilot() -> void:
	_save(1)
	var menu := _start_menu()
	var started: Array[int] = []
	menu.start_game.connect(func(pilot: int) -> void: started.append(pilot))
	assert_str(_text(menu)).contains("PILOT 1  DAY 1")
	_press(menu, &"menu_down")
	_press(menu, &"menu_accept")
	assert_array(started).is_equal([2])


func test_new_game_with_three_pilots_erases_only_after_yes() -> void:
	for pilot in [1, 2, 3]:
		_save(pilot, pilot)
	var menu := _start_menu()
	var started: Array[int] = []
	menu.start_game.connect(func(pilot: int) -> void: started.append(pilot))
	_press(menu, &"menu_down")
	_press(menu, &"menu_accept")
	_press(menu, &"menu_accept")
	_press(menu, &"menu_accept")  # NO
	assert_array(started).is_empty()
	assert_bool(Pilots.exists(1)).is_true()
	_press(menu, &"menu_accept")
	_press(menu, &"menu_up")
	_press(menu, &"menu_accept")
	assert_array(started).is_equal([1])
	assert_bool(Pilots.exists(1)).is_false()
	assert_bool(Pilots.exists(2)).is_true()


func test_load_game_flies_the_pilot_picked() -> void:
	_save(1, 4)
	_save(3, 9)
	var menu := _start_menu()
	var loaded: Array[int] = []
	menu.load_game.connect(func(pilot: int) -> void: loaded.append(pilot))
	_press(menu, &"menu_down")
	_press(menu, &"menu_down")
	_press(menu, &"menu_accept")
	assert_str(_text(menu)).contains("DAY 9").contains("EMPTY. START A NEW GAME HERE.")
	_press(menu, &"menu_down")  # it starts on whoever flew last
	_press(menu, &"menu_accept")
	assert_array(loaded).is_equal([1])


func test_back_held_down_steps_back_once() -> void:
	_save(1)
	var menu := _start_menu()
	for i in 3:
		_press(menu, &"menu_down")
	_press(menu, &"menu_accept")
	assert_int(menu._screen).is_equal(StartMenu.Screen.SETTINGS)
	_held(menu, KEY_ESCAPE)
	assert_int(menu._screen).is_equal(StartMenu.Screen.SETTINGS)
	_press(menu, &"menu_back")
	assert_int(menu._screen).is_equal(StartMenu.Screen.MAIN)


func test_the_controls_are_the_last_section_of_the_settings() -> void:
	_save(1)
	var menu := _start_menu()
	assert_str(_text(menu)).not_contains("CONTROLS")
	for i in 3:
		_press(menu, &"menu_down")
	_press(menu, &"menu_accept")
	var controls := menu._settings._controls
	assert_str(_text(menu)).contains("CONTROLS").not_contains("THRUST")
	_press(menu, &"menu_up")
	assert_bool(controls.is_visible_in_tree()).is_true()
	assert_str(_text(menu)).contains("THRUST").contains("ENTER OPEN")
	_press(menu, &"menu_accept")
	assert_bool(menu._settings.is_inside()).is_true()
	assert_str(_text(menu)).contains("ENTER REBIND").contains("READY")
	_press(menu, &"menu_back")
	assert_bool(menu._settings.is_inside()).is_false()
	assert_int(menu._screen).is_equal(StartMenu.Screen.SETTINGS)
	_press(menu, &"menu_down")
	assert_bool(controls.is_visible_in_tree()).is_false()
	assert_str(_text(menu)).contains("MASTER")
	_press(menu, &"menu_back")
	assert_int(menu._screen).is_equal(StartMenu.Screen.MAIN)
