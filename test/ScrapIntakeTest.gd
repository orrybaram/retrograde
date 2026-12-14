extends GdUnitTestSuite

## SRV-7's scrap intake (#256): a ScrapBlock let go of within ScrapIntake.INTAKE_RANGE of the
## cargo bay's catch point, or pushed in loose, once the station runs, goes in. Its value is added to the Stores (and the
## save) at once, the block is drawn in and freed, and EventBus.scrap_delivered fires. Out
## of range, at a dead station, or anything that is not a block, and nothing goes in.

const SAVE_FILE := "user://scrap_intake_test_save.cfg"

var _world: Node2D
var _gs: GameState
var _station: SpaceStation
var _intake: ScrapIntake
var _ship: Ship
var _delivered: Array[int] = []
var _shown: Array[int] = []
var _was_active: bool
var _was_file: String


func before_test() -> void:
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_gs = auto_free(GameState.new()) as GameState
	_gs.mark_station_whole()
	_gs.progress.flag(Progress.CORE_STARTED)
	add_child(_gs)
	_station = load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	_world.add_child(_station)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	_world.add_child(_ship)
	_ship.get_node("HarvestCone").free()
	# Point Save at a scratch file rather than the player's own save.
	_was_active = Playtest.active
	_was_file = Pilots.save_file
	Playtest.active = true
	Pilots.save_file = SAVE_FILE
	_delivered.clear()
	_shown.clear()
	EventBus.scrap_delivered.connect(_on_delivered)
	EventBus.credits_gained.connect(_on_credits)
	await get_tree().process_frame
	_intake = ScrapIntake.find(get_tree())


func after_test() -> void:
	EventBus.scrap_delivered.disconnect(_on_delivered)
	EventBus.credits_gained.disconnect(_on_credits)
	Freight.clear_all(get_tree())
	NavSystem.track_home()
	Playtest.active = _was_active
	Pilots.save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))
	_ship.free()
	_station.free()


func _on_delivered(value: int) -> void:
	_delivered.append(value)


func _on_credits(amount: int, _at: Vector2) -> void:
	_shown.append(amount)


## The ship carrying a block worth `value`, placed so the block's centre is `off` px from
## the bay's catch point (world frame).
func _carry_block_at(value: int, off: Vector2, big := false) -> ScrapBlock:
	var block := ScrapBlock.make_artifact() if big else ScrapBlock.make(value, false)
	block.value = value
	_world.add_child(block)
	assert_bool(_ship.carry(block, true)).is_true()
	var target := _intake.intake_point(block) + off
	_ship.global_position += target - block.global_position
	return block


## Let go as CarryingState does once the hold is done.
func _release() -> Freight:
	var home := CarryingState.home_for(get_tree(), _ship.freight)
	var f := _ship.let_go()
	if home:
		home.call("seat", f)
	return f


func test_sr7s_main_intake_is_at_its_cargo_bay() -> void:
	assert_object(_intake).is_not_null()
	assert_bool(_intake.underside).is_false()
	assert_object(_intake.get_parent()).is_same(_station)
	# On the bay's hatch, between the claw's turntable and the right mast, caught above it
	var claw := _station.get_node("DorsalClaw")
	var hatch := _station.to_local(_intake.hatch_point())
	assert_float(hatch.x).is_between(claw.bay_left, claw.bay_right)
	assert_float(hatch.y).is_equal_approx(claw.deck_y, 1.0)
	assert_float(_station.to_local(_intake.intake_point()).y).is_less(claw.deck_y)
	# Nowhere near the berth
	var port := _station.get_node("PilotPad/SpacePort") as SpacePort
	assert_float(_intake.intake_point().distance_to(port.get_dock_position())).is_greater(300.0)


func test_a_loose_block_pushed_into_the_bay_goes_in() -> void:
	_gs.stores = 0
	var block := _carry_block_at(25, Vector2(ScrapIntake.INTAKE_RANGE + 40.0, 0))
	_release()
	assert_bool(block.is_in_group("freight")).override_failure_message("out of range: still loose").is_true()
	# Shoved (or drifting) into the bay, nobody holding it
	block.global_position = _intake.intake_point() + Vector2(20, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_int(_gs.stores).is_equal(25)
	assert_bool(block.is_in_group("freight")).is_false()


func test_in_range_the_prompt_reads_release_before_the_hold() -> void:
	var block := _carry_block_at(40, Vector2(ScrapIntake.INTAKE_RANGE - 10.0, 0))
	assert_object(CarryingState.home_for(get_tree(), block)).is_same(_intake)
	assert_str(CarryingState.action_label(0.0, true)).is_equal("RELEASE")


func test_a_block_let_go_at_the_port_pays_its_value_and_is_freed() -> void:
	_gs.stores = 15
	Save.save(_gs, _ship)
	var block := _carry_block_at(40, Vector2(0, 20))
	_release()
	assert_int(_gs.stores).override_failure_message("paid at once").is_equal(55)
	assert_bool(block.is_in_group("freight")).override_failure_message("no longer loose Freight").is_false()
	assert_bool(_ship.is_carrying()).is_false()
	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_FILE)).is_equal(OK)
	assert_int(cfg.get_value("stats", "stores")).override_failure_message("in the save at once").is_equal(55)
	assert_array(cfg.get_value("wreck", "freight")).override_failure_message("never back loose").is_empty()
	# Paid, but not shown until it is in: the HUD holds it back
	assert_array(_shown).override_failure_message("no credits shown on release").is_empty()
	assert_int(ScrapIntake.owed_in(get_tree())).is_equal(40)
	for i in 60:  # the arm swings it over and sets it down
		if not is_instance_valid(block):
			break
		await await_millis(100)
	assert_bool(is_instance_valid(block)).override_failure_message("taken in and freed").is_false()
	assert_array(_delivered).contains_exactly([40])
	assert_array(_shown).override_failure_message("shown once, as it went in").contains_exactly([40])
	assert_int(ScrapIntake.owed_in(get_tree())).is_equal(0)
	assert_int(_gs.stores).is_equal(55)


func test_a_block_let_go_out_of_range_stays_loose_and_pays_nothing() -> void:
	_gs.stores = 15
	var block := _carry_block_at(40, Vector2(ScrapIntake.INTAKE_RANGE + 30.0, 0))
	assert_object(CarryingState.home_for(get_tree(), block)).is_null()
	_release()
	await await_millis(int(ScrapIntake.INTAKE_TIME * 1000.0) + 150)
	assert_bool(is_instance_valid(block)).is_true()
	assert_bool(block.is_in_group("freight")).is_true()
	assert_int(_gs.stores).is_equal(15)
	assert_array(_delivered).is_empty()


func test_a_dead_station_takes_no_delivery() -> void:
	_gs.progress = _gs.progress.fresh()
	var block := _carry_block_at(40, Vector2.ZERO)
	assert_bool(_intake.fits(block)).is_false()
	assert_object(CarryingState.home_for(get_tree(), block)).is_null()


func test_only_scrap_blocks_go_in() -> void:
	var f := Freight.spawn(_world, _intake.intake_point())
	assert_bool(_intake.fits(f)).is_false()
	assert_object(ScrapIntake.accepting(get_tree(), f)).is_null()


func test_a_clamped_block_points_the_tracker_at_the_intake() -> void:
	var block := _carry_block_at(10, Vector2(800, 0))
	assert_object(block.destination()).is_same(_intake.tracking_target())
	assert_object(NavSystem.get_target()).is_same(_intake.tracking_target())


func test_an_old_saves_hold_is_paid_into_the_stores() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 5)
	cfg.set_value("cargo", "gem", 3)
	cfg.set_value("cargo", "scrap", 9)  # the retired tier system: worth nothing
	cfg.set_value("wreck", "gems", [["crystal", 0.0, 0.0]])
	cfg.save(SAVE_FILE)
	Save.load_into(_gs, _ship, Save.snapshot())
	var expected := 5 + 3 * GemData.value_of("gem") + GemData.value_of("crystal")
	assert_int(_gs.stores).is_equal(expected)

func test_a_delivery_after_an_old_save_drops_the_hold_so_it_pays_once() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 5)
	cfg.set_value("cargo", "gem", 3)
	cfg.set_value("wreck", "gems", [["crystal", 0.0, 0.0]])
	cfg.save(SAVE_FILE)
	Save.load_into(_gs, _ship, Save.snapshot())
	var paid := _gs.stores
	Save.save_delivery(paid + 7, get_tree(), SAVE_FILE)
	var after := ConfigFile.new()
	after.load(SAVE_FILE)
	assert_bool(after.has_section("cargo")).is_false()
	assert_bool(after.has_section_key("wreck", "gems")).is_false()
	Save.load_into(_gs, _ship, Save.snapshot())
	assert_int(_gs.stores).is_equal(paid + 7)


func test_a_crew_block_goes_down_the_beam_and_pays_nothing() -> void:
	_gs.stores = 15
	var block := ScrapBlock.make(30, false)
	_world.add_child(block)
	block.global_position = _intake.intake_point()
	# The pilot right by the bay: a crew ship's delivery is not felt
	_ship.global_position = _intake.hatch_point()
	_ship.damage_shake_time = 0.0
	_intake.take_crew(block)
	assert_bool(_intake.is_taking()).is_true()
	var shook := 0.0
	for i in 60:  # the arm swings it over and sets it down
		if not is_instance_valid(block):
			break
		await await_millis(100)
		shook = maxf(shook, _ship.damage_shake_time)
	assert_bool(is_instance_valid(block)).override_failure_message("taken in and freed").is_false()
	assert_int(_gs.stores).is_equal(15)
	assert_array(_delivered).override_failure_message("nobody hears of it").is_empty()
	assert_float(maxf(shook, _ship.damage_shake_time)).override_failure_message("no bump for a crew delivery").is_equal(0.0)


func test_the_clunk_bumps_a_ship_near_unless_unfelt() -> void:
	_ship.global_position = _intake.hatch_point()
	_ship.damage_shake_time = 0.0
	Mount.clunk(_intake, Vector2.ZERO, false)
	assert_float(_ship.damage_shake_time).is_equal(0.0)
	Mount.clunk(_intake)
	assert_float(_ship.damage_shake_time).is_greater(0.0)


func test_the_hatch_opens_only_with_a_block_near() -> void:
	assert_bool(_intake.wants_open()).is_false()
	var block := _carry_block_at(10, Vector2(0, -(ScrapIntake.OPEN_RANGE - 60.0)))
	assert_bool(_intake.wants_open()).is_true()
	block.global_position = _intake.intake_point() + Vector2(0, -(ScrapIntake.OPEN_RANGE + 400.0))
	assert_bool(_intake.wants_open()).is_false()
	# Shut while the station is dead, block or no block
	block.global_position = _intake.intake_point()
	_gs.progress = _gs.progress.fresh()
	assert_bool(_intake.wants_open()).is_false()


## SRV-7's second bay, on the strip's underside.
func _underside() -> ScrapIntake:
	for node in get_tree().get_nodes_in_group("scrap_intakes"):
		if (node as ScrapIntake).underside:
			return node
	return null


func test_sr7_has_a_second_bay_on_its_underside_opening_down() -> void:
	var under := _underside()
	assert_object(under).is_not_null()
	assert_object(under.get_parent()).is_same(_station)
	var top := _station.to_local(_intake.hatch_point())
	var bottom := _station.to_local(under.hatch_point())
	assert_float(bottom.x).is_equal_approx(top.x, 1.0)
	assert_float(bottom.y).is_greater(top.y)
	# Its beam catches below its hatch
	assert_float(_station.to_local(under.catch_point()).y).is_greater(bottom.y)


func test_only_the_bay_on_the_side_you_come_from_opens() -> void:
	var under := _underside()
	var block := _carry_block_at(10, Vector2(0, -(ScrapIntake.OPEN_RANGE - 60.0)))
	assert_bool(_intake.wants_open()).is_true()
	assert_bool(under.wants_open()).override_failure_message("came from above").is_false()
	assert_object(under.tracking_target(block)).is_same(_intake.tracking_target(block))
	assert_vector(_intake.tracking_target(block).node.global_position).is_equal_approx(_intake.intake_point(), Vector2.ONE)
	# Come round underneath: the same tracker now points at the underside bay
	block.global_position = under.catch_point() + Vector2(0, 150.0)
	assert_bool(under.wants_open()).is_true()
	assert_bool(_intake.wants_open()).override_failure_message("came from below").is_false()
	assert_vector(_intake.tracking_target(block).node.global_position).is_equal_approx(under.intake_point(), Vector2.ONE)


func test_a_block_let_go_under_the_station_goes_in_the_underside_bay() -> void:
	_gs.stores = 0
	var under := _underside()
	var block := _carry_block_at(30, Vector2.ZERO)
	_ship.global_position += under.catch_point() - block.global_position
	assert_object(ScrapIntake.accepting(get_tree(), block)).is_same(under)
	_release()
	assert_bool(under.is_taking()).is_true()
	assert_bool(_intake.is_taking()).is_false()
	assert_int(_gs.stores).is_equal(30)
	await await_millis(int(ScrapIntake.INTAKE_TIME * 1000.0) + 200)
	assert_bool(is_instance_valid(block)).is_false()
	assert_array(_delivered).contains_exactly([30])


func test_the_underside_bay_never_takes_the_artifact() -> void:
	var under := _underside()
	var block := _carry_block_at(0, Vector2.ZERO, true)
	_ship.global_position += under.catch_point() - block.global_position
	assert_bool(under.fits(block)).is_false()
	assert_object(ScrapIntake.nearest(get_tree(), block)).is_same(_intake)
	assert_bool(under.wants_open()).is_false()


func test_the_arm_leaves_a_small_block_to_the_beam() -> void:
	var claw := _station.get_node("DorsalClaw") as DorsalClaw
	var block := _carry_block_at(25, Vector2.ZERO)
	assert_vector(_intake.intake_point(block)).is_equal_approx(_intake.catch_point(), Vector2.ONE)
	assert_object(claw.reachable_load()).is_null()
	_release()
	assert_object(claw.piece).is_null()
	assert_bool(_intake.is_taking()).is_true()
	var small := ScrapBlock.make(5, true)
	assert_bool(small.is_big()).is_false()
	small.free()


func test_the_arm_puts_the_artifact_in_its_own_container_for_no_pay() -> void:
	var claw := _station.get_node("DorsalClaw") as DorsalClaw
	for t in ["reach_time", "swing_time", "set_time", "open_time", "stow_time", "sink_time", "reset_time"]:
		claw.set(t, 0.05)
	_gs.stores = 0
	var stored: Array[bool] = []
	var on_stored := func(_tallow: bool) -> void: stored.append(true)
	EventBus.artifact_stored.connect(on_stored)
	var block := _carry_block_at(0, Vector2.ZERO, true)
	_release()
	assert_float(claw._slot_pose().origin.x).is_equal_approx(claw.locker_x, 0.1)
	assert_float(claw.slot_wrist().distance_to(claw.shoulder)).is_less(claw.upper_length + claw.fore_length)
	assert_bool(_intake.wants_open()).override_failure_message("the scrap hatch stays shut").is_false()
	assert_object(claw.piece).override_failure_message("in the claw").is_same(block)
	assert_array(stored).override_failure_message("not in the container yet").is_empty()
	await await_millis(900)
	EventBus.artifact_stored.disconnect(on_stored)
	assert_bool(is_instance_valid(block)).is_false()
	assert_int(stored.size()).is_equal(1)
	assert_array(_delivered).is_empty()
	assert_int(_gs.stores).is_equal(0)
	assert_int(_gs.progress.blocks_banked()).is_equal(0)
	assert_bool(_gs.progress.flagged(Progress.ARTIFACT_DELIVERED)).is_true()


func test_with_no_arm_the_beam_takes_it_over_the_hatch() -> void:
	_gs.progress.unmark(Progress.SEATED_SECTIONS, Sections.DORSAL_ARM)
	Mount.for_section(get_tree(), Sections.DORSAL_ARM).refresh()
	assert_bool(_intake.has_arm()).is_false()
	assert_vector(_intake.intake_point()).is_equal_approx(_intake.catch_point(), Vector2.ONE)
	_gs.stores = 0
	_carry_block_at(25, Vector2.ZERO)
	_release()
	assert_int(_gs.stores).is_equal(25)


func test_a_load_while_the_arm_holds_a_block_leaves_nothing_stuck() -> void:
	_carry_block_at(25, Vector2.ZERO, true)
	_release()
	assert_bool(_intake.is_taking()).is_true()
	EventBus.planets_restored.emit()
	await get_tree().process_frame
	assert_bool(_intake.is_taking()).is_false()
	assert_bool(_intake.is_arm_busy()).is_false()
	assert_bool(_intake.wants_open()).is_false()


func test_the_artifact_goes_in_upright_and_fits_the_mouth() -> void:
	var claw := _intake.get("_claw") as DorsalClaw
	var artifact := ScrapBlock.make_artifact()
	_world.add_child(artifact)
	claw.piece = artifact
	claw._aim(artifact)
	var pose := claw._slot_pose()
	var corners := PackedVector2Array()
	for p in artifact.outline:
		corners.append(pose * p)
	var box := Freight.bounds(corners)
	assert_float(box.position.x).is_greater_equal(claw._left())
	assert_float(box.end.x).is_less_equal(claw._right())
	assert_float(box.end.y).override_failure_message("standing on the deck").is_equal_approx(claw.deck_y, 0.5)
	assert_float(claw.sink_depth).is_greater(box.size.y)
	assert_float(claw.slot_wrist().distance_to(claw.shoulder)).is_less(claw.upper_length + claw.fore_length)
	claw.piece = null


## The TALLOW's gate stone (#372) is chunk STONE_1 of the Veld Gate: the bay won't take it
## (no RELEASE, no hatch for it) and day 3 doesn't end here; it ends at the Gate (GateHole).
func test_the_tallow_stone_is_refused_and_day_3_goes_on() -> void:
	_gs.progress.set_stage(Progress.Stage.HEADING)
	var stone := ScrapBlock.make_tallow_stone()
	_world.add_child(stone)
	assert_bool(_ship.carry(stone, true)).is_true()
	_ship.global_position += _intake.intake_point(stone) - stone.global_position
	assert_bool(ScrapIntake.takes(stone)).is_false()
	assert_object(CarryingState.home_for(get_tree(), stone)).is_null()
	_intake.seat(stone)
	assert_bool(_intake.is_taking()).is_false()
	assert_bool(_gs.progress.flagged(Progress.TALLOW_DONE)).is_false()
	assert_bool(_gs.progress.flagged(Progress.ARTIFACT_DELIVERED)).is_false()
