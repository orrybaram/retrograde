extends GdUnitTestSuite

## The boost rig (#325): a stock ship has no Burn and no tank on the gauge until Gear.BOOST is owned,
## and day 2's buried artifact is the pilot's to find alone: it goes into Rook's far side once
## the first good scrap is in (no lesson puts it there), answers a Sweep from far off, holds
## against the Aux, and only the Burn tears it free. Ollo's one hint plays once, and only to a
## ship without the rig. A bare ledger is POST_STORM and owns everything, so every stock-ship
## case here sets a prologue stage first.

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

func test_a_drive_without_the_rig_never_lights_spends_or_coughs() -> void:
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


func test_buying_the_rig_lights_the_burn_at_once() -> void:
	var gs := _gs(Progress.Stage.DAY_2)
	var ship := _ship(gs)
	_hold_boost(ship)
	assert_bool(ship.drive.is_lit()).is_false()
	gs.stores = 2000
	assert_str(DockStore.buy(gs, Gear.BOOST)).is_empty()
	_hold_boost(ship)
	assert_bool(ship.drive.is_lit()).is_true()
	assert_bool(ship.drive.try_burn(1.0)).is_true()
	# The dev panel taking it back takes the Burn with it
	gs.progress.unmark(Progress.OWNED_GEAR, Gear.BOOST)
	_hold_boost(ship)
	assert_bool(ship.drive.is_lit()).is_false()
	ship.gs = null


func test_the_rig_comes_with_the_story_past_day_2_and_with_no_game() -> void:
	var gs := _gs(Progress.Stage.DAY_3)
	var ship := _ship(gs)
	assert_bool(ship.has_boost()).override_failure_message("an old save past day 2 keeps its Burn").is_true()
	gs.progress = Progress.new()  # bare: POST_STORM
	assert_bool(ship.has_boost()).is_true()
	ship.gs = null
	assert_bool(ship.has_boost()).override_failure_message("a ship with no game about (tests, labs)").is_true()


func test_a_loaded_ledger_is_read_live() -> void:
	var gs := _gs(Progress.Stage.DAY_2)
	var ship := _ship(gs)
	assert_bool(ship.has_boost()).is_false()
	var bought := Progress.new()
	bought.set_stage(Progress.Stage.DAY_2)
	bought.mark(Progress.OWNED_GEAR, Gear.BOOST)
	gs.progress = bought  # a load swaps the ledger
	ship._physics_process(STEP)
	assert_bool(ship.drive.fitted).is_true()
	ship.gs = null


# --- The gauge ---------------------------------------------------------------------------

## A stock ship keeps the AUX stretch (the cell's thrust cap); the tank and the Burn's
## stretch come with the rig.
func test_the_boost_gauge_shows_only_aux_until_the_rig_is_fitted() -> void:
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


func test_the_artifact_is_wanted_from_day_2s_first_good_scrap_until_it_is_in() -> void:
	var p := Progress.new()
	p.set_stage(Progress.Stage.DAY_2)
	assert_bool(BuriedArtifact.wanted(p)).is_false()
	p.record_block(true)
	assert_bool(BuriedArtifact.wanted(p)).is_true()
	p.record_block(false, true)
	assert_bool(BuriedArtifact.wanted(p)).is_false()
	var day1 := Progress.new()
	day1.set_stage(Progress.Stage.DAY_1)
	assert_bool(BuriedArtifact.wanted(day1)).is_false()


func test_the_first_good_scrap_buries_the_artifact_with_no_lesson() -> void:
	RobotRadio.reset()
	var gs := _gs(Progress.Stage.DAY_2)
	var planet := _rook()
	var fleet := _fleet(gs, planet)
	fleet.sync()
	assert_object(BuriedArtifact.find(get_tree())).override_failure_message("not before the good scrap").is_null()
	gs.progress.record_block(true)  # EventBus.progress_marked
	await get_tree().process_frame
	var piece := BuriedArtifact.find(get_tree())
	assert_object(piece).is_not_null()
	assert_bool(piece.is_buried()).is_true()
	assert_float(piece.pull_threshold).is_equal(BuriedArtifact.THRESHOLD)
	# On Rook's far side from SRV-7
	var station := fleet.station
	assert_float(piece.global_position.distance_to(station.global_position)) \
		.is_greater(planet.global_position.distance_to(station.global_position))
	# Found by the pilot's own Sweep: it answers from far past a tap's reach
	assert_float(piece.answer_range).is_equal(BuriedArtifact.ANSWER_RANGE)
	assert_float(piece.answer_clarity(BuriedArtifact.ANSWER_RANGE * 0.9, SonarPulse.END_RADIUS)).is_greater(0.0)
	# Nobody leads them to it
	for s in fleet.ships():
		assert_bool(s.escorting).is_false()
	fleet.sync()  # a respawn, a new day: still just the one
	await get_tree().process_frame
	var count := 0
	for n in get_tree().get_nodes_in_group(&"freight"):
		if n is ScrapBlock and n.artifact and not n.is_queued_for_deletion():
			count += 1
	assert_int(count).is_equal(1)
	_artifact_gone()
	RobotRadio.reset()


func test_day_2s_dalla_teaches_only_the_good_scrap() -> void:
	for r in CrewDays.routes(Progress.Stage.DAY_2):
		assert_object(r.next).override_failure_message("no second lesson after the scrap").is_null()
		if r.callsign == "DALLA":
			assert_str(String(r.lesson)).is_equal(String(CrewLesson.SCRAP))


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


# --- The one hint ------------------------------------------------------------------------

func test_ollo_hints_once_on_day_2_after_the_scrap_and_only_without_the_rig() -> void:
	RobotRadio.reset()
	var gs := _gs(Progress.Stage.DAY_2)
	var chatter := auto_free(CrewChatter.new()) as CrewChatter
	chatter.set_process(false)
	add_child(chatter)
	assert_bool(chatter.power_hint_due()).override_failure_message("not before the good scrap").is_false()
	gs.progress.record_block(true)
	assert_bool(chatter.power_hint_due()).is_true()
	Gear.grant(gs.progress, Gear.BOOST)
	assert_bool(chatter.power_hint_due()).override_failure_message("the rig is on: nothing to hint").is_false()
	gs.progress.unmark(Progress.OWNED_GEAR, Gear.BOOST)
	chatter.play_idle()
	assert_bool(RobotRadio.has_seen(CrewChatter.POWER_HINT_KEY)).is_true()
	assert_bool(chatter.power_hint_due()).override_failure_message("said once").is_false()
	var said: String = CrewLines.POWER_HINT[0][1]
	for word in ["store", "rig", "boost", "artifact", "buy"]:
		assert_bool(said.to_lower().contains(word)).override_failure_message("subtle: never '%s'" % word).is_false()
	RobotRadio.reset()
