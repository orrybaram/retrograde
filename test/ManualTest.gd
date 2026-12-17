extends GdUnitTestSuite


var _gs: GameState
var _log: LogUI


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_gs.progress.set_stage(Progress.Stage.DAY_1)


func after_test() -> void:
	get_tree().paused = false


func _open() -> ManualTab:
	_log = auto_free(load("res://ui/log/LogUI.tscn").instantiate()) as LogUI
	add_child(_log)
	_log.open_log(LogUI.SHIP_TAB)
	return _log._tabs[LogUI.SHIP_TAB] as ManualTab


func _written(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "Label", true, false):
		out += (label as Label).text + "\n"
	for label in node.find_children("*", "RichTextLabel", true, false):
		out += (label as RichTextLabel).get_parsed_text() + "\n"
	return out


func test_bars_are_as_long_as_the_words_under_them() -> void:
	assert_str(Manual.shown("HOLD {BOOST}. {COUNT THREE}.", true)).is_equal("HOLD █████. █████ █████.")
	assert_str(Manual.shown("HOLD {BOOST}. {COUNT THREE}.", false)).is_equal("HOLD BOOST. COUNT THREE.")


func test_which_pages_are_dark() -> void:
	var p := _gs.progress
	assert_bool(Manual.is_dark(Manual.page(Manual.CONTROLS), p)).is_false()
	assert_bool(Manual.is_dark(Manual.page(Manual.REGULATOR), p)).is_true()
	assert_bool(Manual.is_dark(Manual.page(Manual.ORBIT), p)).is_true()
	p.flag(Progress.SERVICE_KEY)
	assert_bool(Manual.is_dark(Manual.page(Manual.REGULATOR), p)).is_false()
	assert_bool(Manual.is_dark(Manual.page(Manual.ORBIT), p)).override_failure_message("the key is only the regulator's").is_true()


func test_the_key_is_kept_in_the_save() -> void:
	var p := Progress.new(Progress.MemoryStore.new())
	assert_str(Progress.SERVICE_KEY).is_equal("manual_disc")
	p.flag(Progress.SERVICE_KEY)
	assert_bool(Manual.is_dark(Manual.page(Manual.REGULATOR), p.resumed())).is_false()


func test_the_tab_never_writes_what_the_bars_hide() -> void:
	var tab := _open()
	assert_str(_log.active_tab_title()).is_equal("SHIP")
	assert_str(tab.selected_id()).is_equal(Manual.SHIP)
	tab.handle_action(&"menu_down")
	assert_str(tab.selected_id()).is_equal(Manual.CONTROLS)
	assert_str(_written(tab)).contains("MAIN DRIVE").contains("REGULATED").not_contains("ORBIT")
	tab.handle_action(&"menu_down")
	assert_str(tab.selected_id()).is_equal(Manual.ORBIT)
	for word in ["ORBIT", "RING", "DUST", "STRAFE", "FINS"]:
		assert_str(_written(tab)).not_contains(word)
	tab.handle_action(&"menu_down")
	assert_str(tab.selected_id()).is_equal(Manual.REGULATOR)
	for word in ["TAP", "BOOST", "HOLD", "SHAKE", "PIN"]:
		assert_str(_written(tab)).not_contains(word)
	assert_str(_written(tab)).contains("REGULATOR, REMOVAL").contains("DO NOT").contains("CAUTION")
	for label in tab._detail.find_children("*", "RichTextLabel", true, false):
		var expected := TerminalScreen.LARGE if label == tab._title else TerminalScreen.SMALL
		assert_int((label as RichTextLabel).get_theme_font_size("normal_font_size")).is_equal(expected)
	tab.handle_action(&"menu_down")
	assert_str(tab.selected_id()).is_equal(Manual.SHIP)


func test_the_printed_stats_are_the_ships() -> void:
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	assert_array(Manual.page(Manual.SHIP)["stats"].map(func(s: Array) -> Array: return s.map(Loc.t))).contains([["THRUST", "%d" % ship.thrust_power],
		["CRUISE SPEED", "%d" % ship.cruise_speed], ["BOOST CELL", "%d" % Drive.CAPACITY],
		["ANTENNA RANGE", "%d" % SonarPulse.END_RADIUS]])


func test_the_ships_page() -> void:
	var tab := _open()
	assert_str(_written(tab)).contains("1.1 DEBA MK 5").contains("DEBA MARK 5").contains("OPERATING MANUAL, REVISION 9").contains("ION PULSE")
	assert_int(_written(tab).count("MARK 5")).is_equal(1)


func test_the_list_groups_the_pages_by_section() -> void:
	var tab := _open()
	var rows: Array = tab._list.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	assert_array(rows).is_equal(["1  INTRODUCTION", "1.1 DEBA MK 5", "4  NORMAL PROCEDURES", "4.1 PREFLIGHT", "4.6 █████, ENTRY",
		"8  SERVICING", "8.3 REGULATOR, REMOVAL"])


func test_the_page_clears_with_the_key() -> void:
	var tab := _open()
	while tab.selected_id() != Manual.REGULATOR:
		tab.handle_action(&"menu_down")
	_gs.progress.flag(Progress.SERVICE_KEY)
	assert_str(_written(tab)).contains("TAP 3 TIMES").contains("HOLD 3 SECONDS").contains("REGULATOR, REMOVAL")


func test_the_page_agrees_with_the_regulator() -> void:
	assert_int(Regulator.TAPS).is_equal(3)
	assert_float(Regulator.HOLD_TIME).is_equal(3.0)


func test_only_the_regulator_page_is_locked() -> void:
	var p := _gs.progress
	assert_bool(Manual.is_locked(Manual.page(Manual.REGULATOR), p)).is_true()
	assert_bool(Manual.is_locked(Manual.page(Manual.CONTROLS), p)).is_false()
	assert_bool(Manual.is_locked(Manual.page(Manual.ORBIT), p)).is_false()
	p.flag(Progress.SERVICE_KEY)
	assert_bool(Manual.is_locked(Manual.page(Manual.REGULATOR), p)).is_false()


func test_the_key_is_the_name_then_the_shift() -> void:
	assert_bool(Manual.fits(["PICKLE", "214"])).is_true()
	assert_bool(Manual.fits(["214", "PICKLE"])).is_false()
	assert_bool(Manual.fits(["PICKLE", "1039"])).is_false()
	assert_bool(Manual.fits(["PICKLE", "214", "9"])).is_false()
	assert_bool(Manual.fits([])).is_false()


func _ids() -> Array:
	return Manual.pages(_gs.progress).map(func(p: Dictionary) -> String: return p["id"])


func test_the_salvage_pages_come_with_the_lesson() -> void:
	assert_array(_ids()).is_equal([Manual.SHIP, Manual.CONTROLS, Manual.ORBIT, Manual.REGULATOR])
	_gs.progress.flag(Progress.SALVAGE_TAUGHT)
	assert_array(_ids()).is_equal([Manual.SHIP, Manual.CONTROLS, Manual.ORBIT, Manual.HARVESTING, Manual.TOWING, Manual.REGULATOR])


func test_a_save_past_the_first_day_has_the_salvage_pages() -> void:
	_gs.progress.set_stage(Progress.Stage.ORDINARY)
	assert_array(_ids()).contains([Manual.HARVESTING, Manual.TOWING])


func test_the_pages_are_clean_until_the_marked_copy_is_bought() -> void:
	_gs.progress.flag(Progress.SALVAGE_TAUGHT)
	var tab := _open()
	for i in 3:
		tab.handle_action(&"menu_down")
	assert_str(tab.selected_id()).is_equal(Manual.HARVESTING)
	assert_str(_written(tab)).contains("STOP IN THE BAND").contains("SCRAP PAYS MORE THAN PLATING.")
	assert_str(tab.pen().page_id()).is_empty()
	_gs.progress.flag(Progress.MANUAL_MARKED)
	assert_str(tab.pen().page_id()).is_equal(Manual.HARVESTING)
	tab.handle_action(&"menu_down")
	assert_str(tab.pen().page_id()).is_equal(Manual.TOWING)
	assert_str(_written(tab)).contains("CAPACITY").contains("1 BLOCK")
	tab.handle_action(&"menu_down")
	assert_str(tab.selected_id()).is_equal(Manual.REGULATOR)
	assert_str(tab.pen().page_id()).is_empty()
