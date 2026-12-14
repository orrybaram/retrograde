extends GdUnitTestSuite

## The boost's regulator (#419): three taps and a 3 s hold shear its pin, and nothing short of that
## does. A knock per tap, a shake that builds through the hold, and starting over on letting go.

const STEP := 1.0 / 60.0

var _r: Regulator
var _knocks := 0
var _sheared := 0


func before_test() -> void:
	_r = Regulator.new()
	_knocks = 0
	_sheared = 0
	_r.knocked.connect(func() -> void: _knocks += 1)
	_r.sheared.connect(func() -> void: _sheared += 1)


func _run(held: bool, seconds: float) -> void:
	for i in roundi(seconds / STEP):
		_r.tick(STEP, held)


func _tap(times: int, press := 0.1, gap := 0.15) -> void:
	for i in times:
		_run(true, press)
		_run(false, gap)


func test_three_taps_and_the_hold_shear_it() -> void:
	_tap(3)
	assert_int(_knocks).is_equal(3)
	_run(true, Regulator.HOLD_TIME - 0.1)
	assert_int(_sheared).is_equal(0)
	_run(true, 0.2)
	assert_int(_sheared).is_equal(1)
	_run(true, 5.0)
	assert_int(_sheared).override_failure_message("once").is_equal(1)


func test_anything_less_does_not() -> void:
	for taps in [0, 1, 2]:
		_r.reset()
		_tap(taps)
		_run(true, 6.0)
		_run(false, 1.0)
		assert_int(_sheared).override_failure_message("%d taps and a hold" % taps).is_equal(0)
	_tap(3)
	_run(true, 2.0)
	_run(false, 0.1)
	_run(true, 2.0)
	assert_int(_sheared).override_failure_message("let go early: it starts over").is_equal(0)


func test_slow_taps_and_long_gaps_do_not_count() -> void:
	_tap(3, 0.5)
	_run(true, 4.0)
	assert_int(_sheared).override_failure_message("half-second presses").is_equal(0)
	_run(false, 1.0)
	_tap(3)
	_run(false, 0.6)
	_run(true, 4.0)
	assert_int(_sheared).override_failure_message("waited too long to hold").is_equal(0)


func test_the_shake_builds_through_the_hold_and_stops_with_it() -> void:
	assert_float(_r.shake().length()).is_equal(0.0)
	_tap(3)
	_run(true, 0.2)
	assert_bool(_r.is_straining()).is_true()
	assert_float(_peak()).is_less(1.5)
	_run(true, 2.2)
	assert_float(_r.progress()).is_greater(0.8)
	assert_float(_peak()).is_greater(2.5)
	_run(false, 0.3)
	assert_float(_r.progress()).is_equal(0.0)
	assert_float(_r.shake().length()).is_equal(0.0)


## The furthest the camera goes over the next tenth of a second of holding.
func _peak() -> float:
	var most := 0.0
	for i in 6:
		_r.tick(STEP, true)
		most = maxf(most, _r.shake().length())
	return most


## A bare ship with the boost shut, docked or landed: what was tapped is forgotten.
func test_a_reset_forgets_the_taps() -> void:
	_tap(3)
	_r.reset()
	_run(true, 4.0)
	assert_int(_sheared).is_equal(0)
