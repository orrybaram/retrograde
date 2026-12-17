extends GdUnitTestSuite

## MOSS's data disk going into the ship (DiskInstall, ManualTab.install): the page stays clean till
## it has been read, the pen draws what's new once, and the rows with something new on them glow
## till the pilot has been on their pages.

var _gs: GameState
var _tab: ManualTab


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	_gs.progress.flag(Progress.SALVAGE_TAUGHT)
	_gs.progress.flag(Progress.MANUAL_MARKED)
	_tab = auto_free(ManualTab.new()) as ManualTab
	add_child(_tab)
	_tab.refresh()
	_tab.install()
	_tab.disk().set_process(false)  # the tests turn its clock


func _run(seconds: float) -> void:
	for i in ceili(seconds / 0.05):
		_tab.disk()._advance(0.05)


func test_the_page_is_clean_till_the_disk_is_read() -> void:
	assert_str(_tab.selected_id()).is_equal(Manual.HARVESTING)
	assert_bool(_tab.holds_keys()).is_true()
	assert_str(_tab.pen().page_id()).is_empty()
	assert_array(_tab._new_rows).is_empty()
	assert_str(_tab.message()).is_equal("DISK IN DRIVE")
	_run(1.0)
	assert_str(_tab.message()).is_equal("READING DISK")
	_run(_tab.disk().end_time())
	assert_bool(_tab.disk().is_running()).is_false()
	assert_float(_tab.disk().progress()).is_equal(1.0)
	assert_str(_tab.pen().page_id()).is_equal(Manual.HARVESTING)
	assert_bool(_tab.pen().is_writing()).is_true()
	assert_array(_tab._new_rows).has_size(2)


func test_it_sticks_once_and_gets_past_it() -> void:
	_run(_tab.disk()._stuck_at + 0.3)
	assert_bool(_tab.disk().is_stuck()).is_true()
	assert_str(_tab.message()).is_equal("READ ERROR. RETRYING")
	var at := _tab.disk().progress()
	_run(0.5)
	assert_float(_tab.disk().progress()).is_equal(at)
	_run(1.5)
	assert_bool(_tab.disk().is_stuck()).is_false()
	assert_float(_tab.disk().progress()).is_greater(at)


## One key to the end of the disk, the next to the end of the pen, and then the keys are the tab's.
func test_any_key_skips() -> void:
	_tab.handle_action(&"menu_back")
	assert_bool(_tab.disk().is_running()).is_false()
	assert_bool(_tab.pen().is_writing()).is_true()
	assert_bool(_tab.holds_keys()).is_true()
	_tab.handle_action(&"menu_down")
	assert_bool(_tab.pen().is_writing()).is_false()
	assert_bool(_tab.holds_keys()).is_false()
	assert_str(_tab.selected_id()).is_equal(Manual.HARVESTING)


func test_a_row_glows_till_its_page_has_been_seen() -> void:
	_tab.disk().skip()
	_tab.pen().finish()
	assert_array(_tab._new_rows).has_size(2)
	_tab.handle_action(&"menu_down")
	assert_str(_tab.selected_id()).is_equal(Manual.TOWING)
	assert_bool(_tab.pen().is_writing()).is_true()
	assert_array(_tab._new_rows).has_size(1)
	_tab.handle_action(&"menu_up")
	assert_array(_tab._new_rows).is_empty()
	assert_bool(_tab.pen().is_writing()).override_failure_message("drawn once").is_false()
	assert_bool(_gs.progress.resumed().holds(Progress.MARKS_SEEN, Manual.TOWING)).is_true()


## Closed half way, what's on it is still new the next time.
func test_left_before_it_is_read() -> void:
	_run(2.0)
	_tab.on_hidden()
	assert_bool(_tab.disk().is_running()).is_false()
	assert_bool(_gs.progress.holds(Progress.MARKS_SEEN, Manual.HARVESTING)).is_false()
	_tab.refresh()
	assert_array(_tab._new_rows).has_size(2)
	assert_bool(_tab.pen().is_writing()).is_true()


## Every sector is read by the end, each in its own turn.
func test_the_scatter_meets_every_sector_once() -> void:
	var n := DiskInstall.SECTORS.x * DiskInstall.SECTORS.y
	var turns := {}
	for i in n:
		turns[i * DiskInstall.SCATTER % n] = true
	assert_int(turns.size()).is_equal(n)


## Sitting in the tree before a disk is installed, it doesn't tick or play sounds on its own.
func test_idle_disk_does_not_process_on_ready() -> void:
	var idle := auto_free(DiskInstall.new()) as DiskInstall
	add_child(idle)
	assert_bool(idle.is_processing()).is_false()
	assert_bool(idle.is_running()).is_false()
	await await_idle_frame()
	assert_float(idle._t).is_equal(0.0)
