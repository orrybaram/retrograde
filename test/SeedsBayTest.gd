extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## The CALLOW's seed drawer on the way home and in SRV-7's bay: a hard knock on the nose rattles
## it and is counted once, whatever it hits; the count is the drawer's own until the bay takes
## it, then the ledger's (Progress.seed_bumps). The bay puts it by unpaid, for good, and Bex
## has one line on it.

const SAVE_FILE := "user://seeds_bay_test_save.cfg"
## What CrewChatter asks of Main.
const MAIN_SOURCE := """extends Node
enum MainGameState { MENU, PLAYING, GAME_OVER }
var current_game_state := MainGameState.PLAYING
var force_crew_chatter := true
func is_playing() -> bool:
	return current_game_state == MainGameState.PLAYING
"""

var _world: Node2D
var _gs: GameState
var _station: SpaceStation
var _intake: ScrapIntake
var _ship: Ship
var _was_active: bool
var _was_file: String
## Anything that counts or pays a delivery, as it fired.
var _heard: Array[String] = []
var _stored := 0


func before_test() -> void:
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_gs = auto_free(GameState.new()) as GameState
	_gs.progress = Progress.new(Progress.FileStore.new(SAVE_FILE))
	_gs.mark_station_whole()
	_gs.progress.flag(Progress.CORE_STARTED)
	add_child(_gs)
	_gs.set_process(false)
	_station = load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	_world.add_child(_station)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	_world.add_child(_ship)
	_ship.get_node("HarvestCone").free()
	_was_active = Playtest.active
	_was_file = Pilots.save_file
	Playtest.active = true
	Pilots.save_file = SAVE_FILE
	_heard.clear()
	_stored = 0
	EventBus.scrap_delivered.connect(_on_delivered)
	EventBus.credits_gained.connect(_on_credits)
	EventBus.artifact_stored.connect(_on_artifact)
	EventBus.seeds_stored.connect(_on_seeds)
	RobotRadio.reset()
	await get_tree().process_frame
	_intake = ScrapIntake.find(get_tree())


func after_test() -> void:
	EventBus.scrap_delivered.disconnect(_on_delivered)
	EventBus.credits_gained.disconnect(_on_credits)
	EventBus.artifact_stored.disconnect(_on_artifact)
	EventBus.seeds_stored.disconnect(_on_seeds)
	DerelictShip.clear_all(get_tree())
	Freight.clear_all(get_tree())
	NavSystem.track_home()
	RobotRadio.reset()
	Playtest.active = _was_active
	Pilots.save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))
	_ship.free()
	_station.free()


func _on_delivered(_value: int) -> void:
	_heard.append("scrap_delivered")


func _on_credits(_amount: int, _at: Vector2) -> void:
	_heard.append("credits_gained")


func _on_artifact(_tallow := false) -> void:
	_heard.append("artifact_stored")


func _on_seeds() -> void:
	_stored += 1


## The drawer on the nose, `bumps` knocks on it, its middle at `intake`'s catch point.
func _carry_drawer(bumps := 0, intake: ScrapIntake = null) -> ScrapBlock:
	var drawer := ScrapBlock.make_seeds()
	drawer.bumps = bumps
	_world.add_child(drawer)
	assert_bool(_ship.carry(drawer, true)).is_true()
	_ship.global_position += (intake if intake else _intake).catch_point() - drawer.global_position
	return drawer


## Let go as CarryingState does once the hold is done.
func _release() -> void:
	var home := CarryingState.home_for_load(_ship)
	assert_object(home).override_failure_message("the bay takes it").is_not_null()
	(home as ScrapIntake).seat_all(_ship.let_go_all())


func _beam_done() -> void:
	await await_millis(int(ScrapIntake.INTAKE_TIME * 1000.0) + 250)


func _drawers() -> Array[ScrapBlock]:
	var out: Array[ScrapBlock] = []
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.seeds and not block.is_queued_for_deletion():
			out.append(block)
	return out


func _pod() -> CallowPod:
	var pod := auto_free(CallowPod.new()) as CallowPod
	_world.add_child(pod)
	pod.global_position = Vector2(-9000, 9000)
	return pod


func _saved() -> ConfigFile:
	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_FILE)).is_equal(OK)
	return cfg


func _crew_listening(stage := Progress.Stage.OPEN) -> void:
	var script := GDScript.new()
	script.source_code = MAIN_SOURCE
	script.reload()
	var main := auto_free(Node.new()) as Node
	main.set_script(script)
	main.add_to_group("main")
	add_child(main)
	_gs.progress.set_stage(stage)
	var chatter := auto_free(CrewChatter.new()) as CrewChatter
	add_child(chatter)
	chatter.set_process(false)


func _said() -> Array:
	var out := []
	if RobotRadio.crew_channel.is_active():
		var l := RobotRadio.crew_channel.current_line()
		out.append([l.callsign, l.display_text()])
	for p in RobotRadio.crew_channel.pending():
		out.append([(p["line"] as RadioLine).callsign, (p["line"] as RadioLine).display_text()])
	return out


# --- Knocked about -------------------------------------------------------------------------------

## The ship far from everything, flying at `speed` into a block of hull, the drawer out front.
func _fly_into_hull(speed: float) -> ScrapBlock:
	var drawer := _carry_drawer()
	_ship.global_position = Vector2(20000, 20000)
	_ship.global_rotation = 0.0
	var hull := auto_free(RigidBody2D.new()) as RigidBody2D
	hull.freeze = true
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = Vector2(80, 400)
	hull.add_child(shape)
	_world.add_child(hull)
	hull.global_position = _ship.global_position + Vector2(220, 0)
	await get_tree().physics_frame
	_ship.linear_velocity = Vector2(speed, 0)
	for i in 40:
		await get_tree().physics_frame
	await get_tree().process_frame
	return drawer


func test_a_hard_knock_on_the_nose_is_one_bump() -> void:
	var drawer := await _fly_into_hull(600.0)
	assert_int(drawer.bumps).is_equal(1)
	assert_object(_ship.freight).override_failure_message("never knocked off").is_same(drawer)


func test_a_soft_knock_is_none() -> void:
	var drawer := await _fly_into_hull(130.0)
	assert_int(drawer.bumps).is_equal(0)


func test_a_hit_at_a_laden_ships_cruise_counts() -> void:
	var drawer := await _fly_into_hull(290.0)
	assert_int(drawer.bumps).is_equal(1)


func test_it_counts_with_the_hull_past_hurting() -> void:
	_ship.dev_invulnerable = true
	var drawer := await _fly_into_hull(600.0)
	assert_int(drawer.bumps).is_equal(1)


## A derelict's hull has no body to meet: its collision area says what hit it (OrbitalNode).
func test_a_bodiless_derelict_bumps_it_by_the_same_measure() -> void:
	var drawer := _carry_drawer()
	var wreck := DerelictShip.spawn(_world, null, [] as Array[String], drawer.global_position + Vector2(200, 0), Vector2.ZERO, 0.0, 0.0, 5)
	var on_load := -1
	for i in 16:
		if _ship.is_freight_shape(i):
			on_load = i
			break
	assert_int(on_load).is_greater(-1)
	var toward := (wreck.global_position - _ship.freight_center()).normalized()
	_ship.linear_velocity = toward * (Ship.LOAD_KNOCK_SPEED - 20.0)
	wreck._on_collision_area_entered(RID(), _ship, on_load, 0)
	await get_tree().process_frame
	assert_int(drawer.bumps).is_equal(0)
	_ship.linear_velocity = toward * (Ship.LOAD_KNOCK_SPEED + 20.0)
	wreck._on_collision_area_entered(RID(), _ship, on_load, 0)
	await get_tree().process_frame
	assert_int(drawer.bumps).is_equal(1)


func test_a_long_scrape_is_one_bump_and_the_next_knock_another() -> void:
	var drawer := _carry_drawer()
	for i in 12:  # grinding on for longer than KNOCK_GAP, never that long between knocks
		_ship.knock_load(500.0)
		await await_millis(60)
	assert_int(drawer.bumps).is_equal(1)
	await await_millis(int(ScrapBlock.KNOCK_GAP * 1000.0) + 60)
	_ship.knock_load(500.0)
	await get_tree().process_frame
	assert_int(drawer.bumps).is_equal(2)


func test_the_specks_are_green_and_never_roll_the_games_dice() -> void:
	var drawer := _carry_drawer()
	var before := RNG.rng.state
	_ship.knock_load(500.0)
	await get_tree().process_frame
	assert_int(drawer.bumps).is_equal(1)
	var puffs := get_tree().get_nodes_in_group("seed_specks")
	assert_int(puffs.size()).is_equal(1)
	assert_int((puffs[0] as SeedSpecks)._specks.size()).is_equal(SeedSpecks.COUNT)
	assert_int(RNG.rng.state).is_equal(before)
	await await_millis(int(SeedSpecks.LIFETIME * 1000.0) + 200)
	assert_int(get_tree().get_nodes_in_group("seed_specks").size()).is_equal(0)


func test_any_other_block_neither_rattles_nor_puffs() -> void:
	var block := ScrapBlock.make(10, false)
	_world.add_child(block)
	_ship.carry(block, true)
	_ship.knock_load(900.0)
	await get_tree().process_frame
	assert_int(block.bumps).is_equal(0)
	assert_int(get_tree().get_nodes_in_group("seed_specks").size()).is_equal(0)


func test_the_rattle_is_short_and_dry() -> void:
	var entry: Dictionary = (load(Sfx.RECIPES_PATH) as JSON).data["seed_rattle"]
	var baked := Sfx.mix(entry)
	assert_float(float(baked.size()) / Sfx.MIX_RATE).is_between(0.2, 0.5)
	for layer in entry.layers:
		assert_str(layer.w).override_failure_message("grains, no note").is_equal("noise")


## The count is in the drawer's own row, so a save never holds one without the other.
func test_the_bumps_go_with_the_drawer_through_a_save() -> void:
	var drawer := _carry_drawer(3)
	var row := drawer.to_row()
	assert_int((Freight.from_row(_world, row) as ScrapBlock).bumps).is_equal(3)
	row.erase("scrap_bumps")
	assert_int((Freight.from_row(_world, row) as ScrapBlock).bumps).override_failure_message("a row from before").is_equal(0)
	var plain := auto_free(ScrapBlock.make(5, false)) as ScrapBlock
	assert_bool(plain.to_row().has("scrap_bumps")).is_false()


# --- Put by in the bay -----------------------------------------------------------------------------

func test_the_bay_takes_it_and_nothing_counts_it() -> void:
	_gs.progress.set_stage(Progress.Stage.ORDINARY)
	_gs.stores = 15
	Save.save(_gs, _ship)
	var drawer := _carry_drawer(2)
	assert_bool(_intake.wants_open()).is_true()
	_release()
	assert_bool(_gs.progress.flagged(Progress.SEEDS_HELD)).override_failure_message("held the moment it goes in").is_true()
	assert_int(_gs.progress.seed_bumps()).is_equal(2)
	assert_int(_drawers().size()).is_equal(0)
	assert_bool(_intake.is_taking()).is_true()
	assert_int(_stored).override_failure_message("still in the beam").is_equal(0)
	await _beam_done()
	assert_bool(is_instance_valid(drawer)).is_false()
	assert_int(_stored).is_equal(1)
	assert_array(_heard).is_empty()
	assert_int(_gs.stores).is_equal(15)
	assert_int(_gs.progress.blocks_banked()).is_equal(0)
	assert_int(_gs.progress.blocks_today()).is_equal(0)
	assert_bool(_gs.progress.flagged(Progress.SCRAP_DELIVERED)).is_false()
	assert_bool(_gs.progress.outcome_met()).override_failure_message("no day's job").is_false()
	assert_bool(_gs.progress.flagged(Progress.ARTIFACT_DELIVERED)).is_false()


func test_the_underside_bay_takes_it_too() -> void:
	var under: ScrapIntake = null
	for node in get_tree().get_nodes_in_group("scrap_intakes"):
		if (node as ScrapIntake).underside:
			under = node
	_carry_drawer(1, under)
	_release()
	assert_bool(under.is_taking()).is_true()
	assert_bool(_gs.progress.flagged(Progress.SEEDS_HELD)).is_true()


func test_loose_and_pushed_in_it_is_held_as_well() -> void:
	var drawer := ScrapBlock.make_seeds()
	_world.add_child(drawer)
	drawer.global_position = _intake.catch_point() + Vector2(10, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_bool(_gs.progress.flagged(Progress.SEEDS_HELD)).is_true()


func test_a_dead_station_leaves_it_alone() -> void:
	_gs.progress.unmark(Progress.CORE_STARTED, Progress.CORE_STARTED)
	var drawer := _carry_drawer()
	assert_object(CarryingState.home_for_load(_ship)).is_null()
	_ship.let_go_all()
	await get_tree().physics_frame
	assert_bool(_gs.progress.flagged(Progress.SEEDS_HELD)).is_false()
	assert_array(_drawers()).contains_exactly([drawer])


## Quit with it half way down the beam: the save has it held, its count with it, and no row.
func test_quitting_mid_beam_keeps_it_held() -> void:
	var drawer := _carry_drawer(4)
	Save.save(_gs, _ship)
	assert_int((_saved().get_value("wreck", "freight") as Array).size()).is_equal(1)
	_release()
	var cfg := _saved()
	assert_array(cfg.get_value("wreck", "freight")).is_empty()
	var later := Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	assert_bool(later.flagged(Progress.SEEDS_HELD)).is_true()
	assert_int(later.seed_bumps()).is_equal(4)
	# And a load over the top of it: the beam is cut, nothing comes of it
	EventBus.planets_restored.emit()
	await _beam_done()
	assert_bool(is_instance_valid(drawer)).is_false()
	assert_int(_stored).is_equal(0)


func test_the_count_is_in_a_full_save_and_gone_in_a_new_game() -> void:
	Save.save(_gs, _ship)
	_gs.progress.hold_seeds(3)
	Save.save(_gs, _ship)
	assert_int(_gs.progress.resumed().seed_bumps()).is_equal(3)
	_gs.reset_all_state()
	assert_bool(_gs.progress.flagged(Progress.SEEDS_HELD)).is_false()
	assert_int(_gs.progress.seed_bumps()).is_equal(0)
	Save.save(_gs, _ship)
	assert_int(_gs.progress.resumed().seed_bumps()).is_equal(0)


## A derelict's row is only rewritten by a full save: the drawer taken off one and brought home
## is still in it after a quit.
func test_a_stray_copy_on_a_wreck_is_freed_on_load() -> void:
	var pod := _pod()
	_gs.progress.hold_seeds(1)
	var wreck := DerelictShip.spawn(_world, null, [] as Array[String], Vector2(-9000, 0), Vector2.ZERO, 0.0, 0.0, 5)
	var stray := ScrapBlock.make_seeds()
	_world.add_child(stray)
	wreck.hold_freight(stray, false)
	var loose := ScrapBlock.make_seeds()
	_world.add_child(loose)
	loose.global_position = Vector2(-9000, 3000)
	EventBus.planets_restored.emit()
	assert_int(_drawers().size()).is_equal(0)
	await get_tree().process_frame
	assert_bool(is_instance_valid(stray)).is_false()
	assert_bool(wreck.is_holding_freight()).is_false()
	assert_object(pod).is_not_null()


func test_the_pod_stays_empty_once_the_bay_has_it() -> void:
	_pod()
	EventBus.planets_restored.emit()
	assert_int(_drawers().size()).is_equal(1)
	_drawers()[0].free()
	_carry_drawer()
	_release()
	EventBus.day_started.emit(5)
	EventBus.planets_restored.emit()
	assert_int(_drawers().size()).is_equal(0)


func test_a_crew_lesson_never_takes_it_for_the_pilots_block() -> void:
	var drawer := _carry_drawer()
	assert_bool(CrewLesson._is_scrap(drawer)).is_false()
	assert_bool(CrewLesson._is_scrap(auto_free(ScrapBlock.make(5, false)))).is_true()
	assert_bool(CrewLesson._is_scrap(null)).is_false()


# --- Bex --------------------------------------------------------------------------------------------

func test_bex_has_her_one_line_once_it_is_in() -> void:
	_crew_listening()
	_carry_drawer()
	_release()
	assert_array(_said()).override_failure_message("not while it is in the beam").is_empty()
	await _beam_done()
	assert_array(_said()).is_equal(Said.t(CrewLines.SEEDS_STORED))
	assert_int(CrewLines.SEEDS_STORED.size()).is_equal(1)


func test_after_the_storm_nobody_says_a_word_and_it_is_still_held() -> void:
	_crew_listening(Progress.Stage.POST_STORM)
	_carry_drawer()
	_release()
	await _beam_done()
	assert_array(_said()).is_empty()
	assert_int(_stored).is_equal(1)
	assert_bool(_gs.progress.flagged(Progress.SEEDS_HELD)).is_true()


func test_her_line_points_at_nobody() -> void:
	for line in Said.t(CrewLines.SEEDS_STORED):
		var text := str(line[1]).to_lower()
		for hint in ["moss", "plant", "trade", "kettle", "garden", "green", "sell", "someone", "somebody"]:
			assert_str(text).not_contains(hint)
