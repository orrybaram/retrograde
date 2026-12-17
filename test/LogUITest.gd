extends GdUnitTestSuite


var _gs: GameState
var _log: LogUI


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


func after_test() -> void:
	get_tree().paused = false


func _log_in_tree() -> LogUI:
	_log = auto_free(load("res://ui/log/LogUI.tscn").instantiate()) as LogUI
	add_child(_log)
	return _log


func _press_tab(shift := false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_TAB
	ev.physical_keycode = KEY_TAB
	ev.pressed = true
	ev.shift_pressed = shift
	_log._input(ev)


func test_opens_on_the_ship_log() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	assert_bool(log_ui.visible).is_true()
	assert_str(log_ui.active_tab_title()).is_equal("RECORDS")
	assert_str(_records(log_ui).selected_key()).is_equal("log_all")


func test_tab_moves_through_every_tab_and_back() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	for title in ["MAP", "SHIP", "RECORDS"]:
		_press_tab()
		assert_str(log_ui.active_tab_title()).is_equal(title)


func test_shift_tab_reverses() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	_press_tab(true)
	assert_str(log_ui.active_tab_title()).is_equal("SHIP")
	_press_tab(true)
	assert_str(log_ui.active_tab_title()).is_equal("MAP")


func test_only_the_selected_notch_is_lit() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	_assert_notch_lit(log_ui, LogUI.RECORDS_TAB, true)
	_assert_notch_lit(log_ui, LogUI.SHIP_TAB, false)
	_press_tab()
	_assert_notch_lit(log_ui, LogUI.RECORDS_TAB, false)
	_assert_notch_lit(log_ui, LogUI.MAP_TAB, true)


func _assert_notch_lit(log_ui: LogUI, index: int, lit: bool) -> void:
	var notch: Label = log_ui._frame._tabs[index]
	assert_object(notch.get_theme_color("font_color")).is_equal(
			Colors.TERM_HIGH if lit else Colors.TERM_INK)
	var box: StyleBoxFlat = notch.get_theme_stylebox("normal")
	assert_object(box.bg_color).is_equal(Colors.TERM_GLASS if lit else Color.TRANSPARENT)


func test_a_notch_reads_as_a_label_not_a_heading() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	assert_str(log_ui._frame._tabs[0].text).is_equal("MAP")
	assert_str(log_ui._frame._tabs[1].text).is_equal("SHIP")
	assert_str(log_ui._frame._tabs[2].text).is_equal("RECORDS")


func test_reopens_on_the_ship_log() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	_records(log_ui).handle_action(&"menu_down")
	_press_tab()
	log_ui.close_log()
	assert_bool(log_ui.visible).is_false()
	log_ui.open_log()
	assert_str(_records(log_ui).selected_key()).is_equal("log_all")


func test_the_game_is_paused_while_the_log_is_up() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_map()
	assert_bool(get_tree().paused).is_true()
	_press(&"menu_back")
	assert_bool(log_ui.visible).is_false()
	assert_bool(get_tree().paused).is_false()


func test_its_own_keys_close_it() -> void:
	var log_ui := _log_in_tree()
	for action: StringName in [&"open_log", &"open_map", &"menu_back"]:
		log_ui.open_map()
		_press(action)
		assert_bool(log_ui.visible).override_failure_message(action).is_false()
	log_ui.open_log()
	_press(&"open_map")
	assert_bool(log_ui.is_on_map()).override_failure_message("M goes to the chart first").is_true()


func test_the_chart_opens_fully_zoomed_in_every_time() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_map()
	var map := _map(log_ui)
	assert_float(map.zoom_level).is_equal(100.0)
	map._zoom_to(4.0)
	for i in LogUI.TABS.size():
		_press_tab()
	assert_float(map.zoom_level).is_equal(4.0)
	log_ui.close_log()
	log_ui.open_map()
	assert_float(map.zoom_level).is_equal(100.0)


func test_hint_comes_from_the_active_tab() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	assert_str(log_ui._frame.hint()).is_equal(log_ui._tabs[LogUI.RECORDS_TAB].hint())
	_press_tab()
	assert_str(log_ui._frame.hint()).is_equal(log_ui._tabs[LogUI.MAP_TAB].hint())


func test_no_robot_on_the_log() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	assert_int(_count(log_ui, "RobotView")).is_equal(0)


func test_only_the_map_claims_left_and_right() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	for tab in log_ui._tabs:
		if tab is MapTab:
			continue
		assert_bool(tab.handle_action(&"menu_left")).is_false()
		assert_bool(tab.handle_action(&"menu_right")).is_false()
	log_ui.open_map()
	assert_bool(log_ui._tabs[LogUI.MAP_TAB].handle_action(&"menu_left")).is_true()
	assert_bool(log_ui._tabs[LogUI.MAP_TAB].handle_action(&"menu_right")).is_true()


func test_open_map_opens_on_the_chart() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_map()
	assert_bool(log_ui.visible).is_true()
	assert_bool(log_ui.is_on_map()).is_true()
	assert_str(log_ui.active_tab_title()).is_equal("MAP")
	assert_bool(_map(log_ui).visible).is_true()


func test_open_map_switches_from_another_tab() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	assert_bool(log_ui.is_on_map()).is_false()
	log_ui.open_map()
	assert_bool(log_ui.is_on_map()).is_true()


func test_the_chart_goes_down_with_its_tab() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_map()
	_press_tab()
	assert_bool(_map(log_ui).visible).is_false()
	log_ui.open_map()
	log_ui.close_log()
	assert_bool(_map(log_ui).visible).is_false()
	assert_bool(log_ui.is_on_map()).is_false()


func test_the_map_hint_carries_the_chart_keys() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_map()
	assert_str(log_ui._frame.hint()).contains("ZOOM")
	assert_str(log_ui._frame.hint()).contains(LogTab.shell_keys())


func _press(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	_log._input(ev)


func _records(log_ui: LogUI) -> RecordsTab:
	return log_ui._tabs[LogUI.RECORDS_TAB] as RecordsTab


func _map(log_ui: LogUI) -> SystemMap:
	return (log_ui._tabs[LogUI.MAP_TAB] as MapTab).map


func test_a_record_earned_while_the_log_is_open_is_listed() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log(LogUI.RECORDS_TAB)
	var records := log_ui._tabs[LogUI.RECORDS_TAB]
	assert_str(_text(records)).not_contains("ROOK")
	_gs.progress.mark(Progress.VISITED_BODIES, "Veld/Rook")
	assert_str(_text(records)).contains("ROOK")


func _text(node: Node) -> String:
	var out := PackedStringArray()
	if node is Label:
		out.append((node as Label).text)
	for child in node.get_children():
		out.append(_text(child))
	return "\n".join(out)


func _count(node: Node, class_string: String) -> int:
	var found := 0
	if node.get_script() != null and node.get_script().get_global_name() == class_string:
		found += 1
	for child in node.get_children():
		found += _count(child, class_string)
	return found
