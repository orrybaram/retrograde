extends GdUnitTestSuite

## The Log's Records (Records, RecordsTab): what earns each one, what it says before and after
## the storm, and the one list they sit in.

var _gs: GameState


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


func _keys() -> Array:
	return Records.earned(_gs).map(func(r: Dictionary) -> String: return r["key"])


func _record(key: String) -> Dictionary:
	return Records.ALL.filter(func(r: Dictionary) -> bool: return r["key"] == key)[0]


func _earn_all() -> void:
	for who in CrewChannel.REGULARS:
		_gs.progress.mark(Progress.MET_CREW, who)
	_gs.progress.mark(Progress.MET_AUTOMATONS, Names.GUIDE)
	_gs.progress.mark(Progress.READ_COMPUTERS, BigDerelict.FIRST)
	_gs.progress.mark(Progress.IDENTIFIED_WRECKS, "hauler_Sun/Veld")
	_gs.progress.flag(Progress.SEEDS_FOUND)
	for id in GlobeParts.ALL:
		_gs.progress.mark(Progress.GLOBE_PARTS_UP, id)
	for r in Records.ALL:
		if r["section"] == Records.BODIES:
			_gs.progress.mark(Progress.VISITED_BODIES, r["key"])


func _tab() -> RecordsTab:
	var tab := auto_free(RecordsTab.new()) as RecordsTab
	add_child(tab)
	tab.refresh()
	return tab


## Past the log's rows, onto the first Record.
func _to_records(tab: RecordsTab) -> void:
	for i in RecordsTab.LOGS.size():
		tab.handle_action(&"menu_down")


func _text(node: Node) -> String:
	return "\n".join(ShipLogPage._texts(node))


func test_a_new_game_holds_only_the_two_ships_it_starts_with() -> void:
	assert_array(_keys()).is_equal([Records.HOME_SHIP, Records.OWN_SHIP])
	var text := _text(_tab())
	assert_str(text).not_contains(Loc.t(Records.PEOPLE)).not_contains(Loc.t(Records.BODIES))
	assert_str(text).not_contains("? ? ?")


func test_everything_can_be_earned() -> void:
	_earn_all()
	assert_int(_keys().size()).is_equal(Records.ALL.size())


func test_a_crew_member_is_met_when_they_speak() -> void:
	RobotRadio.crew_line_started.emit(RadioLine.crew_line("DALLA", "On me."), {})
	assert_array(_keys()).contains(["DALLA"]).not_contains(["BEX"])


## Roll call's empty slots after the storm say nothing: nobody is met by them.
func test_an_empty_line_meets_nobody() -> void:
	RobotRadio.crew_line_started.emit(RadioLine.crew_line("BEX", ""), {})
	assert_array(_keys()).not_contains(["BEX"])


func test_a_save_from_before_met_crew_reads_it_from_the_log() -> void:
	_gs.ship_log.add_comm(1.0, "OLLO", "Quiet out here today.")
	assert_array(_keys()).contains(["OLLO"]).not_contains(["DALLA"])


func test_the_hauler_needs_seeing_and_naming() -> void:
	_gs.progress.mark(Progress.IDENTIFIED_WRECKS, "hauler_Sun/Veld")
	assert_array(_keys()).not_contains([Records.HAULER])
	_gs.progress.mark(Progress.READ_COMPUTERS, BigDerelict.FIRST)
	assert_array(_keys()).contains([Records.HAULER, Records.CARRIER])


func test_the_storm_line_waits_for_the_pilot_to_be_home() -> void:
	var dalla := _record("DALLA")
	assert_bool(Records.has_storm_line(dalla, _gs)).is_false()
	_gs.progress.set_stage(Progress.Stage.HEADING)
	_gs.progress.flag(Progress.STORM_HIT)
	assert_bool(Records.has_storm_line(dalla, _gs)).override_failure_message("still inside the derelict").is_false()
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	assert_bool(Records.has_storm_line(dalla, _gs)).is_true()
	assert_array(Records.paragraphs(dalla, _gs)).contains([Loc.t(dalla["storm"])])


func test_the_robots_later_notes_follow_its_paragraph() -> void:
	var robot := _record(Names.GUIDE)
	assert_int(Records.paragraphs(robot, _gs).size()).is_equal(1)
	_gs.progress.mark(Progress.POWERED_GATES, "Sun/Veld")
	assert_int(Records.paragraphs(robot, _gs).size()).is_equal(2)


## Every Body's key is one the home system really has, or its Record can never be earned.
func test_every_body_in_the_home_system_has_a_record() -> void:
	var system := auto_free(load("res://scenes/HomeSystem.tscn").instantiate()) as Node
	var found: Array = []
	_collect(system, found)
	var written := Records.ALL.filter(func(r: Dictionary) -> bool: return r["section"] == Records.BODIES)
	assert_int(written.size()).is_equal(found.size())
	for r in written:
		assert_array(found).contains([r["key"]])


func _collect(node: Node, out: Array) -> void:
	for child in node.get_children():
		if child is Planet:
			out.append(child.name if not node is Planet else "%s/%s" % [node.name, child.name])
		_collect(child, out)


func test_blurbs_stay_short() -> void:
	for r in Records.ALL:
		assert_int(Loc.t(r["text"]).split(" ").size()).override_failure_message(r["key"]).is_less(60)


func test_the_cursor_runs_through_every_section_and_wraps() -> void:
	_earn_all()
	var tab := _tab()
	_to_records(tab)
	for r in Records.ALL:
		assert_str(tab.selected_key()).is_equal(r["key"])
		assert_str(_text(tab._detail)).contains(Loc.t(r["title"]))
		assert_bool(tab.handle_action(&"menu_down")).is_true()
	assert_str(tab.selected_key()).is_equal("log_all")


func test_earning_a_record_keeps_the_cursor_where_it_was() -> void:
	var tab := _tab()
	_to_records(tab)
	tab.handle_action(&"menu_down")
	_gs.progress.mark(Progress.MET_CREW, "DALLA")
	tab.refresh()
	assert_str(tab.selected_key()).is_equal(Records.OWN_SHIP)


## A Record too long for the screen, such as the robot's with every Note it gains, scrolls:
## held, the key goes to the last of it, and the foot says there is more until then.
func test_a_long_record_scrolls_to_its_end() -> void:
	_earn_all()
	for i in 5:
		_gs.progress.mark(Progress.POWERED_GATES, "gate_%d" % i)
	var tab := _tab()
	tab.size = Vector2(1280, 720.0 - TerminalScreen.CELL.y - TerminalScreen.FOOT)
	_gs.progress.flag(Progress.STORM_HIT)
	tab.refresh()
	_to_records(tab)
	var scrolled := 0
	for r in Records.ALL:
		for frame in 4:
			await get_tree().process_frame
		var bar := tab._page.get_v_scroll_bar()
		if tab.can_scroll():
			scrolled += 1
			assert_str(tab.message()).is_equal("MORE")
			assert_str(tab.hint()).contains("SCROLL")
			Input.action_press(&"menu_page_down")
			await _until(func() -> bool: return tab._page.scroll_vertical >= int(bar.max_value - bar.page))
			Input.action_release(&"menu_page_down")
			assert_str(tab.message()).is_equal("END OF RECORD")
		else:
			assert_str(tab.message()).is_empty()
		tab.handle_action(&"menu_down")
		assert_int(tab._page.scroll_vertical).override_failure_message("the next one starts at its top").is_equal(0)
	assert_int(scrolled).is_greater(0)


## Waits until `done` holds, two seconds at most.
func _until(done: Callable) -> void:
	var timeout := Time.get_ticks_msec() + 2000
	while not done.call() and Time.get_ticks_msec() < timeout:
		await get_tree().process_frame
	assert_bool(done.call()).is_true()


func test_the_logs_are_whole_then_talk_then_system() -> void:
	_gs.ship_log.add_comm(1.0, "BEX", "Said.", 1)
	_gs.ship_log.add(2.0, ShipLog.SYS, "HULL", "FIXED", ShipLog.INFO, 1)
	var tab := _tab()
	for want in [["log_all", true, true, "2 LINES"], ["log_convos", true, false, "1 LINE"], ["log_system", false, true, "1 LINE"]]:
		assert_str(tab.selected_key()).is_equal(want[0])
		var shown := "\n".join(tab._log.lines())
		assert_bool(shown.contains("Said.")).is_equal(want[1])
		assert_bool(shown.contains("FIXED")).is_equal(want[2])
		assert_str(tab.message()).is_equal(want[3])
		tab.handle_action(&"menu_down")
	assert_bool(tab._log.visible).override_failure_message("a Record in its place").is_false()
