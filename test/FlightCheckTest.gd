extends GdUnitTestSuite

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
		assert_str(line.text).is_equal(CrewLines.FLIGHT_CHECK[FlightCheck.STEPS[i]["line"]])
		c.tick(0.1, false)
		_do(c, FlightCheck.STEPS[i]["marks"])
	assert_bool(c.is_done()).is_true()
	assert_str(RobotRadio.crew_channel.current_line().text).is_equal(CrewLines.FLIGHT_CHECK["PASS"])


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


func test_a_step_passes_after_her_line_has_gone_and_is_said_again_if_it_drags() -> void:
	var c := FlightCheck.new()
	c.start()
	RobotRadio.crew_advance()
	c.tick(FlightCheck.REMIND_AFTER, false)
	assert_str(RobotRadio.crew_channel.current_line().text).is_equal(CrewLines.FLIGHT_CHECK["THRUST"])
	RobotRadio.crew_advance()
	_do(c, [BootChecklist.THRUST])
	assert_int(c.step).is_equal(1)
