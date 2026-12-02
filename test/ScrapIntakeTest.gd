extends GdUnitTestSuite

## SR-7's scrap intake (#256): a ScrapBlock let go of within ScrapIntake.INTAKE_RANGE of the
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
	_was_file = Playtest._save_file
	Playtest.active = true
	Playtest._save_file = SAVE_FILE
	_delivered.clear()
	EventBus.scrap_delivered.connect(_on_delivered)
	await get_tree().process_frame
	_intake = ScrapIntake.find(get_tree())


func after_test() -> void:
	EventBus.scrap_delivered.disconnect(_on_delivered)
	Freight.clear_all(get_tree())
	NavSystem.track_home()
	Playtest.active = _was_active
	Playtest._save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))
	_ship.free()
	_station.free()


func _on_delivered(value: int) -> void:
	_delivered.append(value)


## The ship carrying a block worth `value`, placed so the block's centre is `off` px from
## the bay's catch point (world frame).
func _carry_block_at(value: int, off: Vector2) -> ScrapBlock:
	var block := ScrapBlock.make(value, false)
	_world.add_child(block)
	assert_bool(_ship.carry(block, true)).is_true()
	var target := _intake.intake_point() + off
	_ship.global_position += target - block.global_position
	return block


## Let go as CarryingState does once the hold is done.
func _release() -> Freight:
	var home := CarryingState.home_for(get_tree(), _ship.freight)
	var f := _ship.let_go()
	if home:
		home.call("seat", f)
	return f


func test_sr7_has_one_intake_at_its_cargo_bay() -> void:
	assert_object(_intake).is_not_null()
	assert_int(get_tree().get_nodes_in_group("scrap_intakes").size()).is_equal(1)
	assert_object(_intake.get_parent()).is_same(_station)
	# On the bay's hatch, between the claw's turntable and the right mast, caught above it
	var claw := _station.get_node("DorsalClaw")
	var hatch := _station.to_local(_intake.hatch_point())
	assert_float(hatch.x).is_between(claw.bay_left, claw.bay_right)
	assert_float(hatch.y).is_equal_approx(claw.deck_y, 1.0)
	assert_float(_station.to_local(_intake.intake_point()).y).is_less(claw.deck_y)
	# Nowhere near the berth
	var port := _station.get_node("DockArm/Slide/SpacePort") as SpacePort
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
	await await_millis(int(ScrapIntake.INTAKE_TIME * 1000.0) + 150)
	assert_bool(is_instance_valid(block)).override_failure_message("drawn in and freed").is_false()
	assert_array(_delivered).contains_exactly([40])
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
	Save.load_into(_gs, _ship)
	var expected := 5 + 3 * GemData.value_of("gem") + GemData.value_of("crystal")
	assert_int(_gs.stores).is_equal(expected)

func test_a_delivery_after_an_old_save_drops_the_hold_so_it_pays_once() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 5)
	cfg.set_value("cargo", "gem", 3)
	cfg.set_value("wreck", "gems", [["crystal", 0.0, 0.0]])
	cfg.save(SAVE_FILE)
	Save.load_into(_gs, _ship)
	var paid := _gs.stores
	Save.save_delivery(paid + 7, get_tree(), SAVE_FILE)
	var after := ConfigFile.new()
	after.load(SAVE_FILE)
	assert_bool(after.has_section("cargo")).is_false()
	assert_bool(after.has_section_key("wreck", "gems")).is_false()
	Save.load_into(_gs, _ship)
	assert_int(_gs.stores).is_equal(paid + 7)


func test_a_crew_block_goes_down_the_beam_and_pays_nothing() -> void:
	_gs.stores = 15
	var block := ScrapBlock.make(30, false)
	_world.add_child(block)
	block.global_position = _intake.intake_point()
	_intake.take_crew(block)
	assert_bool(_intake.is_taking()).is_true()
	await await_millis(int(ScrapIntake.INTAKE_TIME * 1000.0) + 150)
	assert_bool(is_instance_valid(block)).override_failure_message("drawn in and freed").is_false()
	assert_int(_gs.stores).is_equal(15)
	assert_array(_delivered).override_failure_message("nobody hears of it").is_empty()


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


func test_a_towing_crew_ship_fells_its_piece_and_brings_the_block_to_the_bay() -> void:
	var station := _station
	var piece := load("res://entities/resources/Scrap1.tscn").instantiate() as ScrapNode
	_world.add_child(piece)
	piece.global_position = station.to_global(Vector2(1600, -300))
	await get_tree().process_frame
	var r := CrewRoute.make("DALLA", Vector2(300, 123), PI / 2.0, Vector2(1600, -300))
	r.via = PackedVector2Array()
	r.snap_radius = 400.0
	r.cut_time = 1.0
	r.dock_time = 3.0
	r.start_delay = 0.0
	r.runs = 1
	r.tows = true
	var crew := CrewShip.make(r, station.to_global(r.berth), station.global_rotation + r.berth_facing, station.global_transform)
	_world.add_child(crew)
	crew.set_process(false)
	var seen_tow := [false]
	var t := 0.0
	while t < 120.0 and crew.runs_done < 1:
		crew.advance(1.0 / 30.0)
		if crew.towed_block():
			seen_tow[0] = true
			# On the nose and out of the pilot's reach
			assert_bool(crew.towed_block().is_in_group("freight")).is_false()
		t += 1.0 / 30.0
		if crew.phase == CrewShip.Phase.INBOUND and seen_tow[0]:
			break
	assert_bool(seen_tow[0]).override_failure_message("felled into a block and towed").is_true()
	assert_bool(piece.harvest_spent()).override_failure_message("the piece is spent").is_true()
	assert_bool(_intake.is_taking()).override_failure_message("the beam has it").is_true()
	assert_int(_gs.stores).is_equal(0)
	crew.free()
