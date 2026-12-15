extends GdUnitTestSuite

## The manual coming clean (UnlockShow): the page stays under its bars until the lock has shut,
## every word is found and has its beat, a key skips to the page's name, the save doesn't wait on
## any of it, and leaving the page takes the film off.

var _gs: GameState
var _log: LogUI


## Stands in for the UI's glass: what the film was last told.
class Glass extends Node:
	func fit_tube() -> void:
		pass
	var told := {}
	func film(values: Dictionary) -> void:
		told.merge(values, true)


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_gs.progress.set_stage(Progress.Stage.DAY_1)


func after_test() -> void:
	get_tree().paused = false


func _unlock() -> ManualTab:
	for spot in ["bench", "coat"]:
		MechBay.do(_gs.progress, spot)
	_log = auto_free(load("res://ui/log/LogUI.tscn").instantiate()) as LogUI
	add_child(_log)
	_log.open_log(LogUI.MANUAL_TAB)
	var tab := _log._tabs[LogUI.MANUAL_TAB] as ManualTab
	for i in Manual.PAGES.size():
		if tab.selected_id() != Manual.REGULATOR:
			_press(&"menu_down")
	_press(&"menu_accept")
	await await_idle_frame()
	tab.lock().pick("PICKLE")
	tab.lock().pick("214")
	tab.lock().act("SUBMIT")
	tab.unlock_show().set_process(false)  # the tests turn its clock
	return tab


func _press(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	_log._input(ev)


func _written(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "RichTextLabel", true, false):
		out += (label as RichTextLabel).get_parsed_text() + "\n"
	return out


func _run(show: UnlockShow, seconds: float) -> void:
	for i in ceili(seconds / 0.05):
		show._advance(0.05)


func test_the_key_is_saved_before_the_show() -> void:
	var tab: ManualTab = await _unlock()
	assert_bool(_gs.progress.flagged(Progress.SERVICE_KEY)).is_true()
	assert_bool(tab.unlock_show().is_playing()).is_true()
	assert_str(_written(tab)).not_contains("TAP")


func test_the_page_comes_clean_once_the_lock_has_shut() -> void:
	var tab: ManualTab = await _unlock()
	var show := tab.unlock_show()
	_run(show, UnlockShow.HIT - 0.1)
	assert_str(_written(tab)).not_contains("TAP")
	_run(show, 0.2)
	assert_str(_written(tab)).contains("TAP 3 TIMES")
	_run(show, 1.0)
	assert_bool(tab.lock().visible).is_false()


func test_every_word_under_a_bar_has_its_beat() -> void:
	var tab: ManualTab = await _unlock()
	var show := tab.unlock_show()
	var hidden := 0
	for text in Manual.texts(Manual.page(Manual.REGULATOR)):
		hidden += RegEx.create_from_string(Manual.BAR + "+").search_all(Manual.shown(text, true)).size()
	assert_int(show._words.size()).is_equal(hidden)
	_run(show, UnlockShow.HIT + 0.05)
	var words := show._words.map(func(w: Dictionary) -> String: return w["text"])
	assert_array(words.slice(0, 5)).is_equal(["BERTH", "CLEAR", "BOOST", "TAP", "TIMES"])
	assert_str(words[-1]).is_equal("BREAKS")
	var last := 0.0
	for beat in show._beats:
		assert_float(beat["at"]).is_greater(last)
		last = beat["at"]
	assert_str(show._beats[-1]["what"]).is_equal("name")


func test_any_key_skips_to_the_name_and_no_further() -> void:
	var tab: ManualTab = await _unlock()
	_press(&"menu_down")
	assert_str(tab.selected_id()).override_failure_message("the key only skips").is_equal(Manual.REGULATOR)
	assert_bool(tab.unlock_show().is_playing()).is_false()
	assert_bool(tab.lock().visible).is_false()
	assert_str(_written(tab)).contains("TAP 3 TIMES")
	_press(&"menu_down")
	assert_str(tab.selected_id()).is_not_equal(Manual.REGULATOR)


func test_the_film_lies_on_the_name_and_its_row_in_the_list() -> void:
	var tab: ManualTab = await _unlock()
	_run(tab.unlock_show(), UnlockShow.HIT + 0.1)
	var marks: Array = tab.unlock_show()._marks.call()
	assert_str((marks[0] as RichTextLabel).get_parsed_text()).is_equal("REGULATOR, REMOVAL")
	var row := (marks[1] as Control).find_children("*", "Label", true, false)
	assert_array(row.map(func(l: Label) -> String: return l.text)).contains(["8.3 REGULATOR, REMOVAL"])


func test_the_name_is_found_on_every_line_it_takes() -> void:
	var tab: ManualTab = await _unlock()
	var show := tab.unlock_show()
	_run(show, UnlockShow.HIT + 0.1)
	var title: RichTextLabel = show._marks.call()[0]
	title.autowrap_mode = TextServer.AUTOWRAP_WORD
	title.size.x = 12 * TerminalScreen.CELL.x
	assert_int(title.get_line_count()).is_equal(2)
	var second := show._letter_at(title, "REGULATOR, ".length())
	assert_float(second.x).is_equal(title.global_position.x)
	assert_float(second.y).is_greater(title.global_position.y)
	assert_float(show._name_rect(title).end.y).is_equal(second.y + TerminalScreen.CELL.y)
	assert_float(show._name_rect(title).size.x).is_equal("REGULATOR,".length() * TerminalScreen.CELL.x)


func test_the_name_keeps_the_film_until_the_page_is_left() -> void:
	var glass := auto_free(Glass.new()) as Glass
	glass.add_to_group("ui_glow")
	add_child(glass)
	var tab: ManualTab = await _unlock()
	_run(tab.unlock_show(), 20.0)
	assert_float(glass.told["film_title"]).is_equal_approx(UnlockShow.KEPT, 0.01)
	assert_float(glass.told["film_dim"]).is_equal_approx(0.0, 0.01)
	_press(&"menu_down")
	assert_float(glass.told["film_title"]).is_equal(0.0)
	assert_float(glass.told["film"]).is_equal(0.0)


func test_closing_the_log_in_the_middle_leaves_it_clean() -> void:
	var tab: ManualTab = await _unlock()
	_log.close_log()
	assert_bool(tab.unlock_show().is_playing()).is_false()
	_log.open_log(LogUI.MANUAL_TAB)
	assert_bool(tab.lock().visible).is_false()
	assert_str(_written(tab)).contains("TAP 3 TIMES")
