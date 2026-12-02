extends GdUnitTestSuite

## The sky's calendar (scripts/Almanac.gd) and the N-body alignment queries it stands on
## (Calendar.spread_on, all_aligned_on, days_until_all_aligned, cycle_of). The five Sun
## planets of HomeSystem stand in line on day 1 and every 120 days after (the Grand
## Alignment), and across the Sun from TERRA-0 60 days later (the Opposition), and on no
## other day.

const HOME_SYSTEM := "res://scenes/HomeSystem.tscn"
const CYCLE := 120 * OrbitalMotion.DAY_SLOWDOWN

var _began: Array = []  # [event, day] pairs
var _system: Node2D = null


func before_test() -> void:
	_began.clear()
	Calendar.restore(Calendar.FIRST_DAY)


func after_test() -> void:
	if EventBus.sky_event_began.is_connected(_on_began):
		EventBus.sky_event_began.disconnect(_on_began)
	if is_instance_valid(_system):
		_system.free()
	_system = null
	Calendar.restore(Calendar.FIRST_DAY)


func _on_began(event: int, day: int) -> void:
	_began.append([event, day])


func _load_home() -> void:
	_system = (load(HOME_SYSTEM) as PackedScene).instantiate() as Node2D
	add_child(_system)
	await get_tree().process_frame


func _orbit(period: int, angle := 0.0) -> OrbitalMotion:
	var orbit := auto_free(OrbitalMotion.new()) as OrbitalMotion
	orbit.period_days = period
	orbit.initial_angle = angle
	return orbit


# --- Calendar queries ---------------------------------------------------------

func test_spread_is_the_narrowest_arc_holding_every_angle() -> void:
	var bodies := [_orbit(0, 0.1), _orbit(0, 0.4), _orbit(0, TAU - 0.2)]
	assert_float(Calendar.spread_on(bodies, 1)).is_equal_approx(0.6, 0.0001)


## Two bodies on opposite sides of the Sun are a line through it, not an alignment.
func test_bodies_on_opposite_sides_are_not_aligned() -> void:
	var bodies := [_orbit(0, 0.0), _orbit(0, PI)]
	assert_bool(Calendar.all_aligned_on(bodies, 0.1, 1)).is_false()


func test_all_aligned_finds_the_first_day_every_body_lines_up() -> void:
	# 4- and 6-day orbits both at angle 0: run DAY_SLOWDOWN times slower, they are back
	# together every 12 * k days, the first time k - 1 days short of that (day 1 already
	# sits one period-step on).
	var k := OrbitalMotion.DAY_SLOWDOWN
	var bodies := [_orbit(4), _orbit(6), _orbit(0)]
	var first := 12 * k - k + 1
	assert_int(Calendar.days_until_all_aligned(bodies, 0.01, 1)).is_equal(first)
	assert_int(Calendar.days_until_all_aligned(bodies, 0.01, first + 1)).is_equal(first + 12 * k)


## A line through the centre counts a body on either side; a plain alignment doesn't.
func test_a_line_through_the_centre_takes_either_side() -> void:
	var bodies := [_orbit(0, 0.2), _orbit(0, 0.2 + PI)]
	assert_float(Calendar.spread_on(bodies, 1, true)).is_equal_approx(0.0, 0.0001)
	assert_bool(Calendar.all_aligned_on(bodies, 0.1, 1, true)).is_true()
	assert_bool(Calendar.all_aligned_on(bodies, 0.1, 1)).is_false()


func test_the_cycle_is_the_lcm_of_the_periods() -> void:
	assert_int(Calendar.cycle_of([_orbit(8), _orbit(12), _orbit(20), _orbit(30), _orbit(60)])).is_equal(120 * OrbitalMotion.DAY_SLOWDOWN)
	assert_int(Calendar.cycle_of([_orbit(8), _orbit(13), _orbit(21), _orbit(34), _orbit(55)])) \
		.is_equal(Calendar.MAX_LOOKAHEAD)


func test_bodies_that_never_line_up_answer_minus_one() -> void:
	var bodies := [_orbit(0, 0.0), _orbit(0, 1.0)]
	assert_int(Calendar.days_until_all_aligned(bodies, 0.1, 1)).is_equal(-1)


# --- The sky over HomeSystem ----------------------------------------------------

const GRAND := Almanac.Event.GRAND_ALIGNMENT
const OPPOSITION := Almanac.Event.OPPOSITION


func _days_of(event: int, last: int) -> Array[int]:
	var days: Array[int] = []
	for d in range(1, last + 1):
		if Almanac.happens_on(event, d):
			days.append(d)
	return days


func test_the_five_planets_stand_in_line_on_day_one() -> void:
	await _load_home()
	assert_array(Almanac.line_bodies()).has_size(5)
	assert_bool(Almanac.happens_on(GRAND, 1)).is_true()
	assert_float(Calendar.spread_on(Almanac.line_bodies(), 1)).is_less(0.001)


func test_the_grand_alignment_comes_back_every_120_days_and_on_no_day_between() -> void:
	await _load_home()
	assert_int(Calendar.cycle_of(Almanac.line_bodies())).is_equal(CYCLE)
	assert_array(_days_of(GRAND, 2 * CYCLE + 1)).is_equal([1, 1 + CYCLE, 1 + 2 * CYCLE])


## Day 61: four planets back on the line, TERRA-0 exactly across the Sun from them.
func test_the_opposition_falls_halfway_with_terra_across_the_sun() -> void:
	await _load_home()
	var half := 1 + CYCLE / 2
	assert_array(_days_of(OPPOSITION, 2 * CYCLE + 1)).is_equal([half, half + CYCLE])
	var bodies := Almanac.line_bodies()
	assert_float(Calendar.spread_on(bodies.slice(1), half)).is_less(0.001)
	var terra := Calendar.angle_of(bodies[0], half)
	var veld := Calendar.angle_of(bodies[4], half)
	assert_float(absf(angle_difference(terra, veld))).is_equal_approx(PI, 0.001)


func test_an_event_day_has_only_its_own_event() -> void:
	await _load_home()
	assert_array(Almanac.events_on(1)).is_equal([GRAND])
	assert_array(Almanac.events_on(1 + CYCLE / 2)).is_equal([OPPOSITION])
	assert_array(Almanac.events_on(2)).is_empty()


func test_the_forecast_names_the_next_day_of_each() -> void:
	await _load_home()
	assert_int(Almanac.next_day(GRAND, 1)).is_equal(1)
	assert_int(Almanac.next_day(GRAND, 2)).is_equal(1 + CYCLE)
	assert_int(Almanac.next_day(OPPOSITION, 2)).is_equal(1 + CYCLE / 2)
	# Past this cycle's opposition
	Calendar.restore(CYCLE / 2 + 10)
	assert_int(Almanac.next_day(GRAND)).is_equal(1 + CYCLE)
	assert_int(Almanac.next_day(OPPOSITION)).is_equal(1 + CYCLE / 2 + CYCLE)


## Day 1 keeps its start: the line points the way Veld already faced, so Veld (and Rook's
## station with it) is where it was before the periods changed (3.5 + TAU / 55).
func test_the_line_points_where_veld_always_started() -> void:
	await _load_home()
	var veld: Object = Almanac.line_bodies()[4]
	assert_float(Calendar.angle_of(veld, 1)).is_equal_approx(3.5 + TAU / 55.0, 0.001)


func test_a_rest_into_an_event_day_announces_it() -> void:
	await _load_home()
	EventBus.sky_event_began.connect(_on_began)
	Calendar.set_day(CYCLE / 2)
	assert_array(_began).is_empty()
	Calendar.end_day()
	assert_array(_began).is_equal([[OPPOSITION, 1 + CYCLE / 2]])
	Calendar.set_day(CYCLE)
	Calendar.end_day()
	Calendar.end_day()
	assert_array(_began).is_equal([[OPPOSITION, 1 + CYCLE / 2], [GRAND, 1 + CYCLE]])


## A load restores the day without starting one: silent, but the sky still says so.
func test_loading_onto_an_event_day_is_silent_but_still_true() -> void:
	await _load_home()
	EventBus.sky_event_began.connect(_on_began)
	Calendar.restore(1 + CYCLE)
	assert_array(_began).is_empty()
	assert_bool(Almanac.happens_on(GRAND)).is_true()


func test_without_the_home_system_nothing_happens() -> void:
	assert_array(Almanac.line_bodies()).is_empty()
	assert_bool(Almanac.happens_on(GRAND, 1)).is_false()
	assert_array(Almanac.events_on(1)).is_empty()
	assert_int(Almanac.next_day(GRAND, 1)).is_equal(-1)
