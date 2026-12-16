extends GdUnitTestSuite

## The reserve running out: the last minute (PowerFail, the gauge's clock, the count), the ship
## adrift until the pilot calls (AdriftState), the slip, and how Dalla carries a ship.

var _world: Node2D
var _ship: Ship
var _gs: GameState


func before_test() -> void:
	RobotRadio.reset()
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_gs = auto_free(GameState.new()) as GameState
	_world.add_child(_gs)
	_ship = (load("res://entities/Ship/Ship.tscn") as PackedScene).instantiate() as Ship
	_world.add_child(_ship)
	_ship.gs = _gs


func after_test() -> void:
	Input.action_release("action")
	RobotRadio.reset()


func _power() -> PowerFail:
	var p := PowerFail.new()
	p.rng.seed = 7
	return p


func test_nothing_shows_until_the_last_minute() -> void:
	assert_float(PowerFail.share_for(INF)).is_equal(0.0)
	assert_float(PowerFail.share_for(61.0)).is_equal(0.0)
	assert_float(PowerFail.share_for(30.0)).is_equal_approx(0.5, 0.001)
	assert_float(PowerFail.share_for(0.0)).is_equal(1.0)


## More coughs in the last ten seconds than in the first, and none with the engine idle.
func test_the_engine_coughs_oftener_as_the_end_comes_and_only_under_thrust() -> void:
	var counts := []
	for span: Array in [[45.0, true], [10.0, true], [10.0, false]]:
		var p := _power()
		var n := [0]
		p.coughed.connect(func() -> void: n[0] += 1)
		for i in 60 * 30:
			p.tick(1.0 / 60.0, span[0], span[1])
		counts.append(n[0])
	assert_int(counts[0]).is_greater(0)
	assert_int(counts[1]).is_greater(counts[0])
	assert_int(counts[2]).is_equal(0)


func test_the_hull_dims_to_the_end_and_a_reset_lights_it() -> void:
	var p := _power()
	for i in 300:
		p.tick(1.0 / 60.0, 1.0, false)
	assert_float(p.hull_light()).is_between(PowerFail.LIGHT_LAST, 0.7)
	for i in 300:
		p.tick(1.0 / 60.0, INF, false, true)
	assert_float(p.hull_light()).is_equal_approx(PowerFail.LIGHT_OUT, 0.01)
	p.reset()
	assert_float(p.hull_light()).is_equal(1.0)


func test_rest_becomes_a_clock() -> void:
	assert_str(CellGauge.clock(59.2)).is_equal("1:00")
	assert_str(CellGauge.clock(4.1)).is_equal("0:05")
	assert_str(CellGauge.clock(0.0)).is_equal("0:00")
	var gauge := auto_free(CellGauge.new()) as CellGauge
	add_child(gauge)
	assert_str(gauge.tag()).is_equal("BAT")
	gauge.set_cell(0.0, Cell.Level.RESERVE, 0.5)
	assert_str(gauge.tag()).is_equal("REST")
	gauge.countdown = 42.0
	assert_str(gauge.tag()).is_equal("0:42")


func test_only_the_last_five_seconds_are_counted() -> void:
	assert_str(HudPowerFail.count_text(5.2)).is_equal("")
	assert_str(HudPowerFail.count_text(4.9)).is_equal("RESERVE OUT IN 5")
	assert_str(HudPowerFail.count_text(0.3)).is_equal("RESERVE OUT IN 1")
	assert_str(HudPowerFail.count_text(0.0)).is_equal("")


## The prologue's cell drains faster, so its reserve is shorter by the clock.
func test_the_seconds_left_count_the_drain() -> void:
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	assert_float(_gs.reserve_seconds()).is_equal(INF)
	_gs.cell.empty()
	assert_float(_gs.reserve_seconds()).is_equal(Cell.RESERVE)
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	assert_float(_gs.reserve_seconds()).is_equal(Cell.RESERVE / GameState.PROLOGUE_CELL_DRAIN)


func test_adrift_the_ship_takes_no_hits_sends_no_ping_and_is_not_towed_twice() -> void:
	_ship.linear_velocity = Vector2(200, 0)
	_ship.lose_power()
	assert_bool(_ship.is_adrift()).is_true()
	assert_bool(_ship.can_be_towed()).is_false()
	assert_bool((_ship.state_machine.current_state as ShipState).allows_sonar()).is_false()
	_ship.take_damage(Ship.FATAL_DAMAGE)
	assert_bool(_ship.is_gone()).is_false()


func test_what_was_on_the_nose_drifts_off() -> void:
	var load_ := Freight.spawn(_world, Vector2(60, 0))
	assert_bool(_ship.carry(load_, true)).is_true()
	_ship.lose_power()
	assert_bool(_ship.is_carrying()).is_false()
	assert_bool(_ship.is_adrift()).is_true()
	assert_bool(load_.is_loose()).is_true()


## Nothing calls for the pilot, and a key held as the power went is no call.
func test_it_waits_for_the_pilot_to_call() -> void:
	var called := [0]
	_ship.tow_called.connect(func() -> void: called[0] += 1)
	Input.action_press("action")
	_ship.lose_power()
	var adrift := _ship.state_machine.current_state as AdriftState
	adrift.physics_process(1.0)
	assert_bool(adrift.is_waiting()).is_false()
	adrift.physics_process(60.0)
	assert_bool(adrift.is_waiting()).is_true()
	assert_int(called[0]).is_equal(0)
	Input.action_release("action")
	adrift.physics_process(0.1)
	Input.action_press("action")
	adrift.physics_process(0.1)
	adrift.physics_process(0.1)
	assert_int(called[0]).is_equal(1)
	assert_bool(adrift.is_waiting()).is_false()


func test_no_call_gets_out_or_in_without_power() -> void:
	RobotRadio.guide_awake = true
	RobotRadio.dead_air = true
	RobotRadio.crew("DALLA", "Sprout?")
	assert_bool(RobotRadio.crew_channel.is_active()).is_false()
	assert_int(RobotRadio.request(RobotRadio.MSG_TOWED)).is_equal(RadioQueue.Result.REJECTED)
	RobotRadio.dead_air = false
	assert_int(RobotRadio.request(RobotRadio.MSG_TOWED)).is_equal(RadioQueue.Result.STARTED)


func test_the_crew_are_about_until_the_storm() -> void:
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	assert_bool(_gs.progress.crew_about()).is_true()
	_gs.progress.flag(Progress.STORM_HIT)
	assert_bool(_gs.progress.crew_about()).is_false()
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	assert_bool(_gs.progress.crew_about()).is_false()


func test_the_slip_lines_its_values_up() -> void:
	var beat := preload("res://ui/DayBeat.gd")
	var slip: String = beat.slip_text(2, [["TOWED HOME"], ["TOW", "-60 CR", Colors.DANGER], ["BATTERY", "75%", Colors.SAGE]])
	var lines := slip.split("\n")
	assert_str(lines[0]).is_equal("DAY 002")
	assert_str(lines[2]).is_equal("TOWED HOME")
	assert_str(lines[3]).starts_with("TOW       [color=")
	assert_str(lines[4]).starts_with("BATTERY   [color=")


## The pilot's flank sits on the tip of her nose, the ship lying across it.
func test_dalla_holds_the_ship_by_its_flank() -> void:
	var pose := RideHome.held_pose()
	var nose := CrewShip.NOSE * CrewShip.HULL_SCALE
	assert_vector(pose * RideHome.HELD_BY).is_equal_approx(nose, Vector2(0.01, 0.01))
	assert_float(absf(pose.get_rotation())).is_equal_approx(PI / 2.0, 0.001)
	assert_float(pose.origin.x).is_greater(nose.x)
