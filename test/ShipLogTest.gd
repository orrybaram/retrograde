extends GdUnitTestSuite

## The ship's log (ShipLog, GameState.write_log): one line an entry, stamped with mission
## time, a status dot, saved; what writes to it on a new game, a find and a seating; the
## Records' page listing it oldest first; and the HUD's one cue that it changed (LogCue).

var _gs: GameState


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


func test_stamps_mission_time() -> void:
	assert_str(ShipLog.stamp(0.0)).is_equal("T+00:00")
	assert_str(ShipLog.stamp(100.4)).is_equal("T+01:40")
	assert_str(ShipLog.stamp(3725.0)).is_equal("T+1:02:05")


func test_status_is_a_colour_and_nothing_else() -> void:
	assert_object(ShipLog.status_color(ShipLog.ERR)).is_equal(Colors.DANGER)
	assert_object(ShipLog.status_color(ShipLog.WARN)).is_equal(Colors.PRIMARY)
	assert_object(ShipLog.status_color(ShipLog.INFO)).is_equal(Colors.TEXT_MUTED)


func test_round_trips_through_a_save() -> void:
	var log := ShipLog.new()
	log.add(12.5, ShipLog.SONAR, "SOLAR ARRAY", "LOCATED", ShipLog.INFO, 2)
	log.add(13.0, ShipLog.SYS, Names.STATION + " STATUS", "CRITICAL", ShipLog.ERR, 3)
	assert_array(ShipLog.from_array(log.to_array()).entries).is_equal(log.entries)


func test_a_save_from_before_days_loads_with_none() -> void:
	var old := [{"at": 5.0, "source": "DALLA", "name": "On me.", "value": "", "status": ShipLog.COMM}]
	_gs.ship_log = ShipLog.from_array(old)
	assert_int(_gs.ship_log.entries[0]["day"]).is_equal(0)
	assert_str("\n".join(_tab().lines())).not_contains("DAY")


func test_radio_lines_are_filed_with_no_cue() -> void:
	var cues := [0]
	var on_write := func(_e: Dictionary, _cue: bool) -> void: cues[0] += 1
	EventBus.ship_log_written.connect(on_write)
	for i in 2:  # a reminder says it twice: one entry
		RobotRadio.crew_line_started.emit(RadioLine.crew_line("DALLA", "On me."), {})
	EventBus.ship_log_written.disconnect(on_write)
	var said := _gs.ship_log.entries.filter(func(e: Dictionary) -> bool: return e["status"] == ShipLog.COMM)
	assert_int(said.size()).is_equal(1)
	assert_str(said[0]["source"]).is_equal("DALLA")
	assert_str(ShipLogPage.line_text(said[0])).is_equal("On me.")
	assert_int(cues[0]).is_equal(0)


func test_a_trophy_pays_about_twice_plain_scrap() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for grade in [HarvestTiming.Grade.GOOD, HarvestTiming.Grade.PERFECT]:
		var totals := {true: 0.0, false: 0.0}
		for trophy in [true, false]:
			var node := auto_free(load("res://entities/resources/Scrap1.tscn").instantiate()) as ScrapNode
			node.is_trophy = trophy
			var hits := ScrapNode.TROPHY_HITS if trophy else ScrapNode.NORMAL_HITS
			for run in 400:
				for h in hits:
					totals[trophy] += node.cut_value(GemData.drops_for_hit(grade, h == hits - 1, trophy, rng))
		assert_float(totals[true] / totals[false]).is_between(1.4, 3.0)


func test_keeps_only_the_newest() -> void:
	var log := ShipLog.new()
	for i in ShipLog.MAX_ENTRIES + 5:
		log.add(float(i), ShipLog.SYS, "N", str(i))
	assert_int(log.entries.size()).is_equal(ShipLog.MAX_ENTRIES)
	assert_str(log.entries[0]["value"]).is_equal("5")


func _seat(id: String) -> void:
	_gs.progress.mark(Progress.SEATED_SECTIONS, id)
	EventBus.section_seated.emit(id)


func _record_writes(written: Array) -> Callable:
	var on_write := func(e: Dictionary, cue: bool) -> void: written.append([e, cue])
	EventBus.ship_log_written.connect(on_write)
	return on_write


func test_a_new_game_opens_critical_with_three_missing_silently() -> void:
	var written: Array = []
	var on_write := _record_writes(written)
	_gs.open_ship_log()
	EventBus.ship_log_written.disconnect(on_write)
	assert_int(written.size()).is_equal(2)
	assert_str(ShipLogPage.line_text(written[0][0])).starts_with(Names.STATION + " STATUS ").ends_with(" CRITICAL")
	assert_str(written[0][0]["status"]).is_equal(ShipLog.ERR)
	assert_str(written[1][0]["value"]).is_equal("3")
	assert_str(written[1][0]["status"]).is_equal(ShipLog.WARN)
	assert_bool(written[0][1] or written[1][1]).override_failure_message("no cue").is_false()


func test_parts_are_not_logged_until_the_fuel_tank_is_seated() -> void:
	assert_bool(_gs.find_section(Sections.FUEL_TANK, "CONTACT")).is_true()
	assert_bool(_gs.find_section(Sections.SOLAR_ARRAY, "LOCATED")) \
		.override_failure_message("still found, for the minimap").is_true()
	assert_int(_gs.ship_log.entries.size()) \
		.override_failure_message("but nothing logged before the fuel tank").is_equal(0)
	var written: Array = []
	var on_write := _record_writes(written)
	_seat(Sections.FUEL_TANK)
	EventBus.ship_log_written.disconnect(on_write)
	assert_int(written.size()).is_equal(2)
	assert_str(written[0][0]["name"]).is_equal("FUEL TANK")
	assert_str(written[0][0]["value"]).is_equal("SEATED")
	assert_str(written[1][0]["name"]).is_equal("SECTIONS MISSING")
	assert_str(written[1][0]["value"]).is_equal("2")
	assert_bool(written[0][1] and written[1][1]).override_failure_message("with the cue").is_true()


func test_a_section_is_found_once_and_never_once_home() -> void:
	_seat(Sections.FUEL_TANK)
	var before := _gs.ship_log.entries.size()
	assert_bool(_gs.find_section(Sections.SOLAR_ARRAY, "CONTACT")).is_true()
	assert_bool(_gs.find_section(Sections.SOLAR_ARRAY, "LOCATED")).is_false()
	assert_int(_gs.ship_log.entries.size()).is_equal(before + 1)
	assert_str(_gs.ship_log.entries[-1]["source"]).is_equal(ShipLog.SONAR)
	_gs.progress.mark(Progress.SEATED_SECTIONS, Sections.DORSAL_ARM)
	assert_bool(_gs.find_section(Sections.DORSAL_ARM, "CONTACT")).is_false()
	assert_bool(_gs.find_section(Sections.SOLAR_ARRAY_2, "CONTACT")) \
		.override_failure_message("the wing is never missing").is_false()


func test_seating_logs_it_and_the_count() -> void:
	_seat(Sections.FUEL_TANK)
	_seat(Sections.SOLAR_ARRAY)
	var e := _gs.ship_log.entries
	assert_str(e[-2]["source"]).is_equal(ShipLog.MOUNT)
	assert_str(e[-2]["name"]).is_equal("SOLAR ARRAY")
	assert_str(e[-2]["value"]).is_equal("SEATED")
	assert_str(e[-1]["value"]).is_equal("1")
	assert_str(e[-1]["status"]).is_equal(ShipLog.WARN)
	for id in [Sections.SOLAR_ARRAY, Sections.DORSAL_ARM]:
		_gs.progress.mark(Progress.SEATED_SECTIONS, id)
	EventBus.section_seated.emit(Sections.DORSAL_ARM)
	assert_str(_gs.ship_log.entries[-1]["value"]).is_equal("0")
	assert_str(_gs.ship_log.entries[-1]["status"]).is_equal(ShipLog.INFO)


func _tab() -> ShipLogPage:
	var tab := auto_free(ShipLogPage.new()) as ShipLogPage
	add_child(tab)
	tab.show_log(_gs.ship_log, ShipLogPage.Kind.ALL)
	return tab


func test_the_tab_reads_oldest_first_under_its_days() -> void:
	_gs.ship_log.add(1.0, ShipLog.SYS, "A", "ONE", ShipLog.INFO, 1)
	_gs.ship_log.add(2.0, ShipLog.SYS, "B", "TWO", ShipLog.INFO, 2)
	var lines := _tab().lines()
	assert_int(lines.size()).is_equal(4)
	assert_str(lines[0]).is_equal("DAY 1")
	assert_str(lines[1]).contains("ONE")
	assert_str(lines[2]).is_equal("DAY 2")
	assert_str(lines[3]).contains("TWO")


## A solid bar is a picked row, and nothing in the log can be picked.
func test_a_critical_line_is_bright_not_a_bar() -> void:
	_gs.ship_log.add(1.0, ShipLog.SYS, "PILOT", "EXHAUSTED - REST", ShipLog.ERR, 1)
	var row := _tab()._rows.get_child(-1) as PanelContainer
	assert_object((row.get_theme_stylebox("panel") as StyleBoxFlat).bg_color).is_equal(Color.TRANSPARENT)
	var words := row.get_child(0).get_child(0) as Label
	assert_object(words.get_theme_color("font_color")).is_equal(Colors.TERM_HIGH)


func test_one_speakers_lines_in_a_row_sit_under_one_name() -> void:
	_gs.ship_log.add_comm(1.0, "BEX", "First.", 1)
	_gs.ship_log.add_comm(5.0, "BEX", "Second.", 1)
	_gs.ship_log.add_comm(9.0, "DALLA", "Third.", 1)
	_gs.ship_log.add_comm(9.0 + ShipLogPage.SPEECH_GAP + 1.0, "DALLA", "Later.", 1)
	var lines := _tab().lines()
	assert_int(lines.size()).is_equal(4)
	assert_str(lines[1]).contains("First.").contains("Second.")
	assert_str(lines[2]).contains("Third.").not_contains("Later.")
	assert_str(lines[3]).contains("Later.")


func test_an_event_between_lines_breaks_the_speech() -> void:
	_gs.ship_log.add_comm(1.0, "BEX", "First.", 1)
	_gs.ship_log.add(2.0, ShipLog.SYS, "ARTIFACT", "STORED", ShipLog.INFO, 1)
	_gs.ship_log.add_comm(3.0, "BEX", "Second.", 1)
	assert_int(_tab().lines().size()).is_equal(4)


func test_the_cue_waits_until_it_can_show() -> void:
	var cue := auto_free(LogCue.new()) as LogCue
	add_child(cue)
	assert_bool(cue.is_pending()).is_false()
	_gs.write_log(ShipLog.SYS, "X", "Y", ShipLog.INFO, false)
	assert_bool(cue.is_pending()).override_failure_message("a silent line").is_false()
	_gs.write_log(ShipLog.SYS, "X", "Y")
	assert_bool(cue.is_pending()).is_true()
	cue.clear_now()
	assert_bool(cue.is_pending()).is_false()
	assert_str(LogCue.full_text()).starts_with(Loc.t(LogCue.TEXT))


## The wheel moves the list with no action of ours; a line landing after it stays put.
func test_a_new_line_leaves_a_scrolled_reader_where_they_were() -> void:
	for i in 60:
		_gs.ship_log.add(float(i), ShipLog.SYS, "N", str(i), ShipLog.INFO, 1)
	var tab := _tab()
	tab.size = Vector2(1100, 500)
	tab.to_end()
	for frame in 3:
		await get_tree().process_frame
	assert_int(tab.scroll.scroll_vertical).is_greater(300)
	tab.scroll.scroll_vertical = 200
	_gs.ship_log.add(61.0, ShipLog.SYS, "N", "new", ShipLog.INFO, 1)
	tab.show_log(_gs.ship_log, ShipLogPage.Kind.ALL)
	for frame in 3:
		await get_tree().process_frame
	assert_int(tab.scroll.scroll_vertical).is_equal(200)
