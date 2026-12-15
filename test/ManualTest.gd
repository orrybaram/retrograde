extends GdUnitTestSuite

## The ship's manual (#420): the preflight page clean, the regulator and orbit pages under bars that
## hide every word they cover, the regulator's lifted for good by the Foreman's service key, and
## the Log's MANUAL tab showing just that.

var _gs: GameState
var _log: LogUI


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_gs.progress.set_stage(Progress.Stage.DAY_1)


## The Log pauses the game while it is up.
func after_test() -> void:
	get_tree().paused = false


func _open() -> ManualTab:
	_log = auto_free(load("res://ui/log/LogUI.tscn").instantiate()) as LogUI
	add_child(_log)
	_log.open_log(LogUI.MANUAL_TAB)
	return _log._tabs[LogUI.MANUAL_TAB] as ManualTab


## Everything written on the tab.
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


## A save from when the disc did it ("manual_disc") keeps the page clean.
func test_the_key_is_kept_in_the_save() -> void:
	var p := Progress.new(Progress.MemoryStore.new())
	assert_str(Progress.SERVICE_KEY).is_equal("manual_disc")
	p.flag(Progress.SERVICE_KEY)
	assert_bool(Manual.is_dark(Manual.page(Manual.REGULATOR), p.resumed())).is_false()


func test_the_tab_never_writes_what_the_bars_hide() -> void:
	var tab := _open()
	assert_str(_log.active_tab_title()).is_equal("MANUAL")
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
	tab.handle_action(&"menu_down")
	assert_str(tab.selected_id()).is_equal(Manual.CONTROLS)


## Pages run in the order of their numbers, each section headed once, a dark title under its bars.
func test_the_list_groups_the_pages_by_section() -> void:
	var tab := _open()
	var rows: Array = tab._list.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	assert_array(rows).is_equal(["4  NORMAL PROCEDURES", "4.1 PREFLIGHT", "4.6 █████, ENTRY",
		"8  SERVICING", "8.3 REGULATOR, REMOVAL"])


## Flagged while the Log is up: the page clears in front of the pilot.
func test_the_page_clears_with_the_key() -> void:
	var tab := _open()
	while tab.selected_id() != Manual.REGULATOR:
		tab.handle_action(&"menu_down")
	_gs.progress.flag(Progress.SERVICE_KEY)
	assert_str(_written(tab)).contains("TAP 3 TIMES").contains("HOLD 3 SECONDS").contains("REGULATOR, REMOVAL")


## What the clean page says is what shears the pin.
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
