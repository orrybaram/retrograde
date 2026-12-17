extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## Dalla's flight check (FlightCheck): one control at a time, counted only once her line has
## been heard.

func before_test() -> void:
	RobotRadio.crew_off = false
	RobotRadio.silence()


func after_test() -> void:
	RobotRadio.silence()


func _do(c: FlightCheck, marks: Array) -> void:
	for mark in marks:
		c.use(mark)
	c.tick(0.1, false)


func test_she_asks_for_each_control_in_turn_and_passes_the_ship() -> void:
	var c := FlightCheck.new()
	c.start()
	for i in FlightCheck.STEPS.size():
		assert_int(c.step).is_equal(i)
		var line := RobotRadio.crew_channel.current_line()
		assert_str(line.callsign).is_equal("DALLA")
		assert_str(line.display_text()).is_equal(Said.t(CrewLines.FLIGHT_CHECK[FlightCheck.STEPS[i]["line"]]))
		c.tick(0.1, false)
		_do(c, FlightCheck.STEPS[i]["marks"])
	assert_bool(c.is_done()).is_true()
	assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal(Said.t(CrewLines.FLIGHT_CHECK["PASS"]))


func test_a_control_used_before_she_has_asked_does_not_count() -> void:
	var c := FlightCheck.new()
	c.start()
	c.tick(0.1, true)  # still typing
	_do(c, [BootChecklist.THRUST])
	assert_int(c.step).is_equal(0)
	_do(c, [BootChecklist.THRUST])
	assert_int(c.step).is_equal(1)


func test_turning_needs_both_ways() -> void:
	var c := FlightCheck.new(2)
	c.start()
	c.tick(0.1, false)
	_do(c, [BootChecklist.TURN_LEFT])
	assert_int(c.step).is_equal(2)
	_do(c, [BootChecklist.TURN_RIGHT])
	assert_int(c.step).is_equal(3)


func test_a_step_passes_after_her_line_has_gone_and_she_nudges_if_it_drags() -> void:
	var c := FlightCheck.new()
	c.start()
	RobotRadio.crew_advance()
	c.tick(FlightCheck.REMIND_AFTER, false)
	assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal(Said.t(CrewLines.FLIGHT_CHECK_NUDGE["THRUST"]))
	RobotRadio.crew_advance()
	_do(c, [BootChecklist.THRUST])
	assert_int(c.step).is_equal(1)


func test_a_half_done_step_gets_a_nudge_for_the_side_still_to_do() -> void:
	var c := FlightCheck.new(2)
	c.start()
	c.tick(0.1, false)
	_do(c, [BootChecklist.TURN_LEFT])
	RobotRadio.crew_advance()
	c.tick(FlightCheck.REMIND_AFTER, false)
	assert_int(c.step).is_equal(2)
	assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal(Said.t(CrewLines.FLIGHT_CHECK_NUDGE["turn_right"]))


func test_every_step_has_a_nudge() -> void:
	for s in FlightCheck.STEPS:
		assert_bool(CrewLines.FLIGHT_CHECK_NUDGE.has(s["line"])).is_true()
		if s["marks"].size() > 1:
			for mark in s["marks"]:
				assert_bool(CrewLines.FLIGHT_CHECK_NUDGE.has(String(mark))).is_true()


func test_only_the_controls_she_has_asked_for_are_open() -> void:
	var c := FlightCheck.new()
	c.start()
	assert_array(c.open_controls()).is_empty()
	c.tick(0.1, true)  # still typing
	assert_array(c.open_controls()).is_empty()
	c.tick(0.1, false)
	assert_array(c.open_controls()).contains_exactly([BootChecklist.THRUST])
	_do(c, [BootChecklist.THRUST])
	assert_array(c.open_controls()).contains_exactly([BootChecklist.THRUST])
	c.tick(0.1, false)
	assert_array(c.open_controls()).contains_exactly([BootChecklist.THRUST, BootChecklist.REVERSE])


func test_the_whole_stick_is_open_once_she_passes_the_ship() -> void:
	var c := FlightCheck.new(FlightCheck.STEPS.size())
	assert_int(c.open_controls().size()).is_equal(6)


func test_working_a_locked_control_gets_a_word_once_she_has_asked() -> void:
	var c := FlightCheck.new(1)
	c.start()
	c.reach()  # she is still on her line: nothing
	assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal(Said.t(CrewLines.FLIGHT_CHECK["REVERSE"]))
	c.tick(0.1, false)  # typed out: heard, still on air
	c.reach()
	assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal(Said.t(CrewLines.FLIGHT_CHECK_EAGER["REVERSE"]))


func test_she_does_not_talk_over_the_rest_of_the_crew() -> void:
	var c := FlightCheck.new()
	c.start()
	c.tick(0.1, false)
	RobotRadio.crew_advance()
	RobotRadio.crew("BEX", "Go easy on them.")
	c.reach()
	assert_str(RobotRadio.crew_channel.current_line().callsign).is_equal("BEX")


func test_she_does_not_repeat_the_telling_off_straight_away() -> void:
	var c := FlightCheck.new()
	c.start()
	c.tick(0.1, false)
	RobotRadio.crew_advance()
	c.reach()
	RobotRadio.crew_advance()
	c.reach()
	assert_bool(RobotRadio.crew_channel.is_active()).is_false()
	c.tick(FlightCheck.EAGER_GAP, false)
	c.reach()
	assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal(Said.t(CrewLines.FLIGHT_CHECK_EAGER["THRUST"]))
