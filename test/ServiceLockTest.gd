extends GdUnitTestSuite

## The manual's service lock (ServiceLock) in the Log's MANUAL tab: CONFIRM on the regulator page
## brings it up on what has been found, it holds BACK and the tab keys while it is up, a wrong key
## is turned away and the right one clears the page for good. Nothing on the other pages.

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
	_log.open_log(LogUI.MANUAL_TAB)
	return _log._tabs[LogUI.MANUAL_TAB] as ManualTab


func _press(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	_log._input(ev)


func _to_regulator(tab: ManualTab) -> void:
	while tab.selected_id() != Manual.REGULATOR:
		_press(&"menu_down")


func _written(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "Label", true, false):
		out += (label as Label).text + "\n"
	return out


func test_confirm_on_the_locked_page_brings_it_up_on_the_manuals_pair() -> void:
	var tab := _open()
	assert_str(_written(tab)).not_contains("SECTION LOCKED")
	_press(&"menu_accept")
	assert_bool(tab.lock().is_open()).override_failure_message("4.1 has no lock").is_false()
	_to_regulator(tab)
	assert_str(_written(tab)).contains("SECTION LOCKED")
	assert_str(tab.hint()).contains("SERVICE KEY")
	_press(&"menu_accept")
	var lock := tab.lock()
	assert_bool(lock.is_open()).is_true()
	assert_str(_written(lock)).contains(Manual.KEY_HINT).contains("KEY>").contains("WORDS").contains("NUMBERS")
	assert_array(lock._columns).is_equal([["DEBA"], ["9"]])
	for action in ServiceLock.ACTIONS:
		assert_str(_written(lock)).contains(action)
	assert_str(lock.typed()).is_equal("")


func test_the_orbit_page_has_none() -> void:
	var tab := _open()
	while tab.selected_id() != Manual.ORBIT:
		_press(&"menu_down")
	assert_str(_written(tab)).not_contains("SECTION LOCKED")
	_press(&"menu_accept")
	assert_bool(tab.lock().is_open()).is_false()


func test_it_holds_back_and_the_tab_keys() -> void:
	var tab := _open()
	_to_regulator(tab)
	_press(&"menu_accept")
	_press(&"menu_tab_next")
	assert_str(_log.active_tab_title()).is_equal("MANUAL")
	_press(&"menu_back")
	assert_bool(tab.lock().is_open()).is_false()
	assert_bool(_log.visible).override_failure_message("BACK put the lock away, not the Log").is_true()
	_press(&"menu_back")
	assert_bool(_log.visible).is_false()


func test_it_offers_only_what_was_found() -> void:
	for spot in ["coat", "lockers", "bench"]:
		MechBay.do(_gs.progress, spot)
	var tab := _open()
	_to_regulator(tab)
	_press(&"menu_accept")
	assert_array(tab.lock()._columns).is_equal([["DEBA", "FOREMAN", "PICKLE"], ["9", "214", "3"]])


func test_a_wrong_key_is_turned_away() -> void:
	for spot in ["bench", "coat"]:
		MechBay.do(_gs.progress, spot)
	var tab := _open()
	_to_regulator(tab)
	_press(&"menu_accept")
	var lock := tab.lock()
	lock.pick("214")
	lock.pick("PICKLE")
	assert_str(lock.typed()).is_equal("214PICKLE")
	lock.act("SUBMIT")
	assert_str(lock.message()).is_equal(ServiceLock.REJECTED)
	assert_str(lock.typed()).is_equal("")
	assert_bool(lock.is_open()).is_true()
	assert_bool(_gs.progress.flagged(Progress.SERVICE_KEY)).is_false()


func test_del_takes_the_last_pick_off() -> void:
	MechBay.do(_gs.progress, "bench")
	var tab := _open()
	_to_regulator(tab)
	_press(&"menu_accept")
	var lock := tab.lock()
	lock.pick("PICKLE")
	lock.pick("9")
	_press(&"menu_clear")
	assert_str(lock.typed()).is_equal("PICKLE")
	lock.act("CLEAR")
	assert_str(lock.typed()).is_equal("")


func test_the_line_takes_so_many() -> void:
	var tab := _open()
	_to_regulator(tab)
	_press(&"menu_accept")
	for i in Manual.KEY_ROOM + 2:
		tab.lock().pick("DEBA")
	assert_str(tab.lock().typed()).is_equal("DEBA".repeat(Manual.KEY_ROOM))


## By the keys alone: down the words to PICKLE, across to the numbers, down to 214, then down off
## the foot to the actions and along to SUBMIT.
func test_the_right_key_by_the_keys_clears_the_page() -> void:
	for spot in ["bench", "coat"]:
		MechBay.do(_gs.progress, spot)
	var tab := _open()
	_to_regulator(tab)
	_press(&"menu_accept")
	var lock := tab.lock()
	_press(&"menu_down")
	assert_that(lock.cursor()).is_equal(Vector2i(0, 1))
	_press(&"menu_accept")
	_press(&"menu_right")
	_press(&"menu_down")
	assert_that(lock.cursor()).is_equal(Vector2i(1, 2))  # numbers: 9, 3, 214
	_press(&"menu_accept")
	assert_str(lock.typed()).is_equal("PICKLE214")
	_press(&"menu_down")
	assert_that(lock.cursor()).is_equal(Vector2i(ServiceLock.ACTION_ROW, ServiceLock.ACTIONS.size() - 1))
	_press(&"menu_accept")
	assert_bool(lock.is_open()).is_false()
	assert_bool(_gs.progress.flagged(Progress.SERVICE_KEY)).is_true()
	tab.unlock_show().skip()
	assert_str(_written(tab)).not_contains("SECTION LOCKED")
	var all := ""
	for label in tab.find_children("*", "RichTextLabel", true, false):
		all += (label as RichTextLabel).get_parsed_text()
	assert_str(all).contains("TAP 3 TIMES")
	_press(&"menu_accept")
	assert_bool(lock.is_open()).override_failure_message("clean for good: no lock").is_false()
