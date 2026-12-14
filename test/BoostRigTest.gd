extends GdUnitTestSuite

## The boost, shut and open (#325, #419): a stock ship has no Burn and no tank on the gauge until its
## regulator is off (Gear.BOOST; the pin itself is RegulatorTest's).
## The buried artifact is not spawned for now (#350: day 2 is a trophy alone), but its code is
## kept for a later chapter: buried (BuriedArtifact.ensure) it lies on Rook's far side, answers a
## Sweep from far off, holds against the Aux, and only the Burn tears it free. A bare ledger is
## POST_STORM and owns everything, so every stock-ship case here sets a prologue stage first.

const STEP := 1.0 / 60.0

var _seen: PackedStringArray
var _radio_path: String


func before_test() -> void:
	_seen = RobotRadio.seen_ids()
	_radio_path = RobotRadio.save_path
	RobotRadio.save_path = ""  # never write the player's save


func after_test() -> void:
	RobotRadio.load_seen(_seen)
	RobotRadio.save_path = _radio_path
	get_tree().paused = false  # the Log pauses the game


func _gs(stage: Progress.Stage) -> GameState:
	var gs := auto_free(GameState.new()) as GameState
	gs.set_process(false)
	add_child(gs)
	gs.progress.set_stage(stage)
	return gs


func _ship(gs: GameState) -> Ship:
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(ship)
	ship.set_physics_process(false)
	ship.gs = gs
	return ship


## Boost held with thrust on, for one flight step.
func _hold_boost(ship: Ship) -> void:
	ship.want_boost = true
	ship.want_thrust = true
	ship.tick_drive(STEP)


# --- The Burn ----------------------------------------------------------------------------

func test_a_shut_drive_never_lights_spends_or_coughs() -> void:
	var drive := Drive.new()
	drive.rng.seed = 7
	drive.fitted = false
	drive.fuel = Drive.CAPACITY * 0.05  # critical: a tried Burn would cough
	var coughs := [0]
	drive.coughed.connect(func() -> void: coughs[0] += 1)
	for i in 300:
		drive.tick(STEP, true)
		assert_bool(drive.is_lit()).is_false()
		assert_bool(drive.try_burn(STEP)).is_false()
	assert_int(coughs[0]).override_failure_message("nothing was tried, so nothing coughs").is_equal(0)
	assert_float(drive.fuel).is_equal(Drive.CAPACITY * 0.05)
	drive.recharge(10.0)
	assert_float(drive.fuel).override_failure_message("holding boost doesn't hold the recharge back").is_greater(Drive.CAPACITY * 0.05)


func test_a_new_game_ship_has_no_burn() -> void:
	var gs := _gs(Progress.Stage.DAY_1)
	var ship := _ship(gs)
	assert_bool(ship.has_boost()).is_false()
	var tank := ship.drive.fuel
	_hold_boost(ship)
	assert_bool(ship.drive.is_lit()).is_false()
	assert_bool(ship.drive.try_burn(1.0)).is_false()
	assert_float(ship.drive.fuel).is_equal(tank)
	ship.gs = null


## Tapped three times and held, with thrust on throughout: the pin shears, the ledger has it, and
## the Burn lights under the same press.
func test_shearing_the_pin_lights_the_burn_at_once() -> void:
	var gs := _gs(Progress.Stage.ORDINARY)
	var ship := _ship(gs)
	_hold_boost(ship)
	assert_bool(ship.drive.is_lit()).is_false()
	ship.regulator.reset()
	for held: bool in [true, false, true, false, true, false]:
		ship.want_boost = held
		for i in 6:
			ship.tick_drive(STEP)
	for i in int(Regulator.HOLD_TIME / STEP) - 5:
		_hold_boost(ship)
	assert_bool(ship.has_boost()).override_failure_message("not quite").is_false()
	for i in 10:
		_hold_boost(ship)
	assert_bool(gs.progress.holds(Progress.OWNED_GEAR, Gear.BOOST)).is_true()
	assert_bool(ship.drive.is_lit()).is_true()
	assert_bool(ship.drive.try_burn(1.0)).is_true()
	# The dev panel taking it back takes the Burn with it
	gs.progress.unmark(Progress.OWNED_GEAR, Gear.BOOST)
	_hold_boost(ship)
	assert_bool(ship.drive.is_lit()).is_false()
	ship.gs = null


## Boost held with the Log up is nothing to the regulator.
func test_the_pin_never_moves_with_a_menu_up() -> void:
	var gs := _gs(Progress.Stage.ORDINARY)
	var ship := _ship(gs)
	var log_ui := auto_free(load("res://ui/log/LogUI.tscn").instantiate()) as LogUI
	add_child(log_ui)
	log_ui.open_log()
	for held: bool in [true, false, true, false, true, false]:
		ship.want_boost = held
		for i in 6:
			ship.tick_drive(STEP)
	for i in int(Regulator.HOLD_TIME / STEP) + 30:
		_hold_boost(ship)
	assert_bool(ship.has_boost()).is_false()
	assert_bool(ship.regulator.is_straining()).is_false()
	ship.gs = null


func test_the_boost_comes_with_an_old_save_and_with_no_game() -> void:
	var gs := _gs(Progress.Stage.ORDINARY)
	var ship := _ship(gs)
	var store := Progress.MemoryStore.new()
	store.write(Progress.STAGE, PackedStringArray(["DAY_3"]))
	gs.progress = Progress.new(store).resumed()
	assert_bool(ship.has_boost()).override_failure_message("an old save past day 2 keeps its Burn").is_true()
	gs.progress = Progress.new()  # bare: POST_STORM
	assert_bool(ship.has_boost()).is_true()
	ship.gs = null
	assert_bool(ship.has_boost()).override_failure_message("a ship with no game about (tests, labs)").is_true()


func test_a_loaded_ledger_is_read_live() -> void:
	var gs := _gs(Progress.Stage.ORDINARY)
	var ship := _ship(gs)
	assert_bool(ship.has_boost()).is_false()
	var bought := Progress.new()
	bought.set_stage(Progress.Stage.ORDINARY)
	bought.mark(Progress.OWNED_GEAR, Gear.BOOST)
	gs.progress = bought  # a load swaps the ledger
	ship._physics_process(STEP)
	assert_bool(ship.drive.fitted).is_true()
	ship.gs = null


# --- The gauge ---------------------------------------------------------------------------

## A stock ship keeps the AUX stretch (the cell's thrust cap); the tank and the Burn's
## stretch come with the boost.
func test_the_boost_gauge_shows_only_aux_until_the_boost_is_open() -> void:
	var gs := _gs(Progress.Stage.DAY_1)
	var ship := _ship(gs)
	var gauge := auto_free(BoostGauge.new()) as BoostGauge
	add_child(gauge)
	gauge.ship = ship
	await get_tree().process_frame
	assert_bool(gauge.visible).is_true()
	assert_bool(gauge._rig).is_false()
	Gear.grant(gs.progress, Gear.BOOST)
	await get_tree().process_frame
	assert_bool(gauge._rig).is_true()
	ship.gs = null


# --- The buried artifact -----------------------------------------------------------------

func _rook() -> Planet:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.radius = 600.0
	planet.position = Vector2(6000, 0)
	add_child(planet)
	return planet


func _fleet(gs: GameState, planet: Planet) -> CrewFleet:
	var station := auto_free(Node2D.new()) as Node2D
	add_child(station)
	var fleet := auto_free(CrewFleet.new()) as CrewFleet
	fleet.station = station
	fleet.planet = planet
	fleet.pilot = station
	add_child(fleet)
	return fleet


func _artifact_gone() -> void:
	var piece := BuriedArtifact.find(get_tree())
	if piece:
		piece.free()


## No chapter wants it yet: not on any prologue day.
func test_the_artifact_is_never_wanted() -> void:
	for stage in [Progress.Stage.DAY_1, Progress.Stage.ORDINARY, Progress.Stage.HEADING, Progress.Stage.OPEN]:
		var p := Progress.new()
		p.set_stage(stage)
		assert_bool(BuriedArtifact.wanted(p)).is_false()


## Kept for a later chapter: buried by hand, it lies on Rook's far side from SRV-7 and
## answers the pilot's own Sweep from far past a tap's reach; asked again, it is still one.
func test_an_artifact_buried_by_hand_lies_on_the_far_side() -> void:
	var planet := _rook()
	var station := auto_free(Node2D.new()) as Node2D
	add_child(station)
	var piece := BuriedArtifact.ensure(get_tree(), self, planet, station.global_position)
	assert_object(piece).is_not_null()
	assert_bool(piece.is_buried()).is_true()
	assert_float(piece.pull_threshold).is_equal(BuriedArtifact.THRESHOLD)
	assert_float(piece.global_position.distance_to(station.global_position)) \
		.is_greater(planet.global_position.distance_to(station.global_position))
	assert_float(piece.answer_range).is_equal(BuriedArtifact.ANSWER_RANGE)
	assert_float(piece.answer_clarity(BuriedArtifact.ANSWER_RANGE * 0.9, SonarPulse.END_RADIUS)).is_greater(0.0)
	assert_object(BuriedArtifact.ensure(get_tree(), self, planet, station.global_position)).is_same(piece)
	_artifact_gone()


func test_the_aux_alone_never_pulls_it_and_the_burn_does() -> void:
	var piece := ScrapBlock.make_artifact()
	piece.buried = true
	piece.pull_threshold = BuriedArtifact.THRESHOLD
	add_child(piece)
	auto_free(piece)
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	var out := Vector2.UP
	# Full thrust straight away from the ground: the most the Aux ever pulls
	var aux := FlyingState.pull_force(out, 1.0, out)
	assert_float(aux).is_less(BuriedArtifact.THRESHOLD)
	assert_bool(piece.pull(aux, 60.0)).override_failure_message("a minute on the Aux").is_false()
	var burn := FlyingState.pull_force(out, 1.0, out, ship.boost_power_multiplier)
	assert_float(burn).is_greater_equal(BuriedArtifact.THRESHOLD)
	assert_bool(piece.pull(burn, BuriedArtifact.PULL_TIME + 0.1)).is_true()
