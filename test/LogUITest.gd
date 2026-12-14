extends GdUnitTestSuite

## The Log's shell (ui/log/LogUI.gd): which tab is up, how TAB moves between them and
## what the bottom border says. The tabs' contents are their own business.

var _gs: GameState
var _log: LogUI


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


## The Log pauses the game while it is up.
func after_test() -> void:
	get_tree().paused = false


func _log_in_tree() -> LogUI:
	_log = auto_free(load("res://ui/log/LogUI.tscn").instantiate()) as LogUI
	add_child(_log)
	return _log


## TAB, with or without shift held, through the Log's own input path.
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
	for title in ["MAP", "SHIP", "MANUAL", "RECORDS"]:
		_press_tab()
		assert_str(log_ui.active_tab_title()).is_equal(title)


func test_shift_tab_reverses() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	_press_tab(true)
	assert_str(log_ui.active_tab_title()).is_equal("MANUAL")
	_press_tab(true)
	assert_str(log_ui.active_tab_title()).is_equal("SHIP")


## Only the tab that is up is lit; the rest of the notches stay dim. Which one the
## player is on has to be readable at a glance, so it is said three ways at once and
## each of them is worth holding onto.
func test_only_the_selected_notch_is_lit() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	_assert_notch_lit(log_ui, LogUI.RECORDS_TAB, true)
	_assert_notch_lit(log_ui, LogUI.SHIP_TAB, false)
	_press_tab()
	_assert_notch_lit(log_ui, LogUI.RECORDS_TAB, false)
	_assert_notch_lit(log_ui, LogUI.MAP_TAB, true)


## The tab that is up is cut out of the title bar, its word bright on the dark glass; the rest
## are dark on the bar.
func _assert_notch_lit(log_ui: LogUI, index: int, lit: bool) -> void:
	var notch: Label = log_ui._frame._tabs[index]
	assert_object(notch.get_theme_color("font_color")).is_equal(
			Colors.TERM_HIGH if lit else Colors.TERM_INK)
	var box: StyleBoxFlat = notch.get_theme_stylebox("normal")
	assert_object(box.bg_color).is_equal(Colors.TERM_GLASS if lit else Color.TRANSPARENT)


## A tab is a control, not a header, so its notch reads as a word rather than as the
## spaced letters the headings inside the tab use.
func test_a_notch_reads_as_a_label_not_a_heading() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	assert_str(log_ui._frame._tabs[0].text).is_equal("MAP")
	assert_str(log_ui._frame._tabs[1].text).is_equal("SHIP")
	assert_str(log_ui._frame._tabs[2].text).is_equal("MANUAL")
	assert_str(log_ui._frame._tabs[3].text).is_equal("RECORDS")


## Closing on another tab and reopening puts the player back on the ship's log.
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


## Main is paused under the Log, so its own keys close it from inside.
func test_its_own_keys_close_it() -> void:
	var log_ui := _log_in_tree()
	for action: StringName in [&"open_log", &"open_map", &"menu_back"]:
		log_ui.open_map()
		_press(action)
		assert_bool(log_ui.visible).override_failure_message(action).is_false()
	log_ui.open_log()
	_press(&"open_map")
	assert_bool(log_ui.is_on_map()).override_failure_message("M goes to the chart first").is_true()


## The chart's zoom lasts while the Log is up, and the next time starts fully in.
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


## The picked part's number is boxed where it stands: no row moves.
func test_picking_a_part_moves_no_reading() -> void:
	var tab := auto_free(ShipTab.new()) as ShipTab
	tab.ship = auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	var names := func() -> Array: return tab.readings().map(func(r: Array) -> String: return r[0])
	var first: Array = names.call()
	for part in ShipFigure.PARTS.size():
		tab._picked = part
		assert_array(names.call()).is_equal(first)
		assert_int(tab.readings()[part].size()).is_equal(4)


## A shut boost is there, only regulated, and the tab says so.
func test_a_shut_boost_is_regulated() -> void:
	var tab := auto_free(ShipTab.new()) as ShipTab
	tab.ship = auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	tab.ship.gs = _gs
	tab._picked = ShipFigure.BOOST
	assert_bool(tab.ship.has_boost()).is_false()
	assert_str(tab.readings()[ShipFigure.BOOST][1]).is_equal("REGULATED")
	assert_str(tab.message()).is_equal("REGULATED FOR NOVICE PILOTS")


func test_the_ship_tab_reads_the_battery_and_its_condition() -> void:
	var tab := auto_free(ShipTab.new()) as ShipTab
	tab.ship = auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	tab.gs = auto_free(GameState.new()) as GameState
	var cell := tab.gs.cell
	assert_array(tab.readings()).contains([["BATTERY", "100%  OK"]])
	cell.set_left(cell.capacity * 0.2)
	assert_str(ShipTab.battery_text(cell)).is_equal("20%  LOW")
	cell.empty()
	assert_str(ShipTab.battery_text(cell)).is_equal("ON RESERVE")
	cell.spend(Cell.RESERVE)
	assert_str(ShipTab.battery_text(cell)).is_equal("SPENT")


## The foot of the screen is the active tab's hint(), not a constant on the frame.
func test_hint_comes_from_the_active_tab() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	assert_str(log_ui._frame.hint()).is_equal(log_ui._tabs[LogUI.RECORDS_TAB].hint())
	_press_tab()
	assert_str(log_ui._frame.hint()).is_equal(log_ui._tabs[LogUI.MAP_TAB].hint())


## The Log is the player's own instrument, read alone — no robot on this screen.
func test_no_robot_on_the_log() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	assert_int(_count(log_ui, "RobotView")).is_equal(0)


## Only the chart takes LEFT / RIGHT, to drive its mark; the other tabs leave them free
## for adjustable rows.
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


## "M" opens the Log straight onto the star chart, and the chart is up with it.
func test_open_map_opens_on_the_chart() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_map()
	assert_bool(log_ui.visible).is_true()
	assert_bool(log_ui.is_on_map()).is_true()
	assert_str(log_ui.active_tab_title()).is_equal("MAP")
	assert_bool(_map(log_ui).visible).is_true()


## From another tab, "M" switches to the chart rather than closing.
func test_open_map_switches_from_another_tab() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log()
	assert_bool(log_ui.is_on_map()).is_false()
	log_ui.open_map()
	assert_bool(log_ui.is_on_map()).is_true()


## Leaving the chart, by tab or by closing the Log, puts it away with it: everything that
## asks whether the chart is up (the void's shroud, the hull alarm) goes by the map itself.
func test_the_chart_goes_down_with_its_tab() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_map()
	_press_tab()
	assert_bool(_map(log_ui).visible).is_false()
	log_ui.open_map()
	log_ui.close_log()
	assert_bool(_map(log_ui).visible).is_false()
	assert_bool(log_ui.is_on_map()).is_false()


## The chart's own keys ride at the foot of the Log, beside the shell's.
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


## A Record earned while the Log is up shows with no closing and reopening.
func test_a_record_earned_while_the_log_is_open_is_listed() -> void:
	var log_ui := _log_in_tree()
	log_ui.open_log(LogUI.RECORDS_TAB)
	var records := log_ui._tabs[LogUI.RECORDS_TAB]
	assert_str(_text(records)).not_contains("ROOK")
	_gs.progress.mark(Progress.VISITED_BODIES, "Veld/Rook")
	assert_str(_text(records)).contains("ROOK")


## Every Label's text under `node`, joined in tree order.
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
