extends GdUnitTestSuite

## The broken Veld Gate (#370): four chunks (GateChunks) out of its ring, each a ScrapBlock
## in the world and a hole in the ring (GateHole). Only a chunk's own hole takes it, let go
## of near it; the bay never does. Each fit goes in the ledger (Progress.FITTED_STONES), and
## the fourth powers the Gate for nothing, with Dalla's lines, once.

const SAVE_FILE := "user://gate_hole_test_save.cfg"

var _world: Node2D
var _gs: GameState
var _was_active: bool
var _was_file: String
var _was_crew_off: bool


func before_test() -> void:
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_was_active = Playtest.active
	_was_file = Playtest._save_file
	Playtest.active = true
	Playtest._save_file = SAVE_FILE
	_was_crew_off = RobotRadio.crew_off
	RobotRadio.crew_off = false
	RobotRadio.silence()


func after_test() -> void:
	Freight.clear_all(get_tree())
	NavSystem.track_home()
	RobotRadio.silence()
	RobotRadio.crew_off = _was_crew_off
	Playtest.active = _was_active
	Playtest._save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


func _planet(planet_name := "Veld") -> Planet:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.name = planet_name
	planet.radius = 400.0
	planet.enable_orbiting = false
	_world.add_child(planet)
	for grown in planet.get_ore_deposits():
		grown.free()
	return planet


func _gate(is_broken := true, planet_name := "Veld") -> Gate:
	var gate := load("res://entities/structures/Gate.tscn").instantiate() as Gate
	gate.broken = is_broken
	gate.enable_orbiting = false
	_planet(planet_name).add_child(gate)
	return gate


## Chunk `id` loose in the world, its centre `off` px from its seated spot in `gate`.
func _chunk_near(gate: Gate, id: int, off := Vector2.ZERO) -> ScrapBlock:
	var block := ScrapBlock.make_chunk(id)
	_world.add_child(block)
	var pose := gate.chunk_pose(id)
	block.global_position = pose.origin + off
	block.global_rotation = pose.get_rotation() + 0.7
	return block


## Let go of as CarryingState does once the hold is done, then let the Gate draw it home.
func _fit(gate: Gate, id: int) -> void:
	var block := _chunk_near(gate, id, Vector2(20, -10))
	var home := CarryingState.home_for(get_tree(), block)
	assert_object(home).is_same(gate.hole_for(id))
	home.call("seat", block)
	await await_millis(int(GateHole.SEAT_TIME * 1000.0) + 250)


func _crew_lines() -> Array:
	var out := []
	if RobotRadio.crew_channel.is_active():
		var l := RobotRadio.crew_channel.current_line()
		out.append([l.callsign, l.text])
	for p in RobotRadio.crew_channel.pending():
		out.append([(p["line"] as RadioLine).callsign, (p["line"] as RadioLine).text])
	return out


# --- The chunks ---------------------------------------------------------------

func test_a_chunk_row_comes_back_as_the_same_chunk() -> void:
	for id in GateChunks.COUNT:
		var block := ScrapBlock.make_chunk(id)
		_world.add_child(block)
		block.global_position = Vector2(300, 40)
		var row := block.to_row()
		assert_int(int(row["scrap_chunk"])).is_equal(id)
		var back := Freight.from_row(_world, row) as ScrapBlock
		assert_object(back).is_not_null()
		assert_int(back.chunk).is_equal(id)
		assert_bool(back.is_chunk()).is_true()
		assert_bool(back.artifact).is_true()
		assert_bool(back.stacks()).is_false()
		assert_int(back.value).is_equal(0)
		assert_str(back.label).is_equal(ScrapBlock.CHUNK_LABEL)
		assert_int(back.outline.size()).is_equal(GateChunks.POLYGONS[id].size())
	# Any other block reads back as no chunk
	var plain := ScrapBlock.make(20, false)
	_world.add_child(plain)
	assert_int(int(plain.to_row()["scrap_chunk"])).is_equal(-1)
	assert_bool((Freight.from_row(_world, plain.to_row()) as ScrapBlock).is_chunk()).is_false()


func test_a_chunk_is_towed_by_its_outer_face() -> void:
	for id in GateChunks.COUNT:
		var block := ScrapBlock.make_chunk(id)
		_world.add_child(block)
		var pose := GateChunks.seated(id)
		# Seated, its Lug (-x) is on the outside of the ring and its leading face (+x) inside
		var lug := pose * block.lug_position
		var lead := pose * Vector2(Freight.bounds(block.outline).end.x, 0.0)
		assert_float(lug.length()).is_greater(Gate.RADIUS + Gate.RING_WIDTH / 2.0 - 6.0)
		assert_float(lead.length()).is_less(Gate.RADIUS - Gate.RING_WIDTH / 2.0 + 6.0)


func test_the_chunks_clear_the_keystone_the_mouth_and_each_other() -> void:
	var span := TAU - Gate.MOUTH_ANGLE
	var unit := span / (float(Gate.SEGMENTS - 1) + Gate.KEYSTONE_WIDE)
	var key_from := PI / 2.0 + Gate.MOUTH_ANGLE / 2.0 + unit * Gate.KEYSTONE
	var key_to := key_from + unit * Gate.KEYSTONE_WIDE - Gate.BLOCK_GAP / Gate.RADIUS
	for id in GateChunks.COUNT:
		for p in GateChunks.gate_polygon(id):
			var a := fposmod(p.angle(), TAU)
			assert_bool(a > key_from and a < key_to).override_failure_message("chunk %d on the keystone" % id).is_false()
			var off_mouth := absf(wrapf(a - PI / 2.0, -PI, PI))
			assert_float(off_mouth).is_greater(Gate.MOUTH_ANGLE / 2.0)
		for other in range(id + 1, GateChunks.COUNT):
			var overlap := Geometry2D.intersect_polygons(GateChunks.gate_polygon(id), GateChunks.gate_polygon(other))
			assert_int(overlap.size()).override_failure_message("chunks %d and %d overlap" % [id, other]).is_equal(0)


# --- Holes -------------------------------------------------------------------

func test_only_a_broken_gate_has_holes() -> void:
	var whole := _gate(false, "Crom")
	assert_int(whole.get_children().filter(func(n: Node) -> bool: return n is GateHole).size()).is_equal(0)
	assert_array(whole.unfitted_chunks()).is_empty()
	var veld := _gate()
	for id in GateChunks.COUNT:
		assert_object(veld.hole_for(id)).is_not_null()
	assert_array(veld.unfitted_chunks()).is_equal([0, 1, 2, 3])


func test_a_hole_takes_only_its_own_chunk_and_only_near() -> void:
	var gate := _gate()
	var own := _chunk_near(gate, GateChunks.STONE_1, Vector2(GateHole.FIT_RANGE - 10.0, 0))
	assert_object(GateHole.accepting(get_tree(), own)).is_same(gate.hole_for(GateChunks.STONE_1))
	assert_object(CarryingState.home_for(get_tree(), own)).is_same(gate.hole_for(GateChunks.STONE_1))
	assert_str(CarryingState.action_label(0.0, true)).is_equal("RELEASE")
	# Too far off
	own.global_position = gate.chunk_pose(GateChunks.STONE_1).origin + Vector2(GateHole.FIT_RANGE + 10.0, 0)
	assert_object(CarryingState.home_for(get_tree(), own)).is_null()
	# Another chunk at this hole: no home, so no RELEASE
	var other := _chunk_near(gate, GateChunks.FLOATER)
	other.global_position = gate.chunk_pose(GateChunks.STONE_1).origin
	assert_object(CarryingState.home_for(get_tree(), other)).is_null()
	# Plain scrap is no chunk
	var plain := ScrapBlock.make(10, false)
	_world.add_child(plain)
	plain.global_position = gate.chunk_pose(GateChunks.STONE_1).origin
	assert_object(GateHole.accepting(get_tree(), plain)).is_null()


func test_a_clamped_chunk_points_the_tracker_at_its_hole() -> void:
	var gate := _gate()
	var block := _chunk_near(gate, 2, Vector2(600, 0))
	var target := block.destination() as NodeTrackingTarget
	assert_object(target).is_same(gate.hole_for(2).tracking_target())


func test_fitting_a_chunk_marks_it_and_frees_the_block() -> void:
	var gate := _gate()
	var block := _chunk_near(gate, 0, Vector2(10, 10))
	var hole := gate.hole_for(0)
	hole.seat(block)
	# In the ledger at once, and no longer loose freight to save
	assert_bool(_gs.progress.holds(Progress.FITTED_STONES, "0")).is_true()
	assert_bool(block.is_in_group("freight")).is_false()
	assert_array(gate.unfitted_chunks()).is_equal([1, 2, 3])
	await await_millis(int(GateHole.SEAT_TIME * 1000.0) + 250)
	assert_bool(is_instance_valid(block)).is_false()
	# Nothing lights for one fit, and a filled hole takes nothing more
	assert_bool(gate.is_powered()).is_false()
	var again := _chunk_near(gate, 0)
	assert_object(GateHole.accepting(get_tree(), again)).is_null()
	assert_int(gate.fitted_count()).is_equal(1)


func test_the_fourth_fit_powers_the_gate_and_dalla_speaks_once() -> void:
	var gate := _gate()
	for id in [3, 0, 1]:
		await _fit(gate, id)
	assert_bool(gate.is_powered()).is_false()
	assert_array(_crew_lines()).is_empty()
	await _fit(gate, 2)
	assert_bool(gate.is_powered()).is_true()
	assert_bool(_gs.progress.holds(Progress.POWERED_GATES, "Veld")).is_true()
	assert_array(_crew_lines()).is_equal(CrewLines.GATE_POWERED)
	# It cost nothing
	assert_int(_gs.stores).is_equal(0)
	# Checked again (a reload restores the planets): nothing replays
	RobotRadio.silence()
	EventBus.planets_restored.emit()
	gate.chunk_home(2)
	assert_array(_crew_lines()).is_empty()


func test_a_broken_gate_takes_no_stores_but_a_whole_one_still_does() -> void:
	_gs.stores = 5000
	var veld := _gate()
	assert_bool(veld.power(_gs)).is_false()
	assert_bool(veld.is_powered()).is_false()
	var crom := _gate(false, "Crom")
	crom.power_cost = 1200
	assert_bool(crom.power(_gs)).is_true()
	assert_int(_gs.stores).is_equal(3800)


func test_an_old_save_has_no_stones_fitted() -> void:
	var store := Progress.MemoryStore.new()
	store.write(Progress.POWERED_GATES, PackedStringArray(["Crom"]))
	var progress := Progress.new(store).resumed()
	assert_int(progress.count(Progress.FITTED_STONES)).is_equal(0)


func test_fitted_stones_survive_a_reload() -> void:
	var store := Progress.MemoryStore.new()
	var progress := Progress.new(store).fresh()
	progress.mark(Progress.FITTED_STONES, "0")
	progress.mark(Progress.FITTED_STONES, "3")
	var back := Progress.new(store).resumed()
	assert_bool(back.holds(Progress.FITTED_STONES, "0")).is_true()
	assert_bool(back.holds(Progress.FITTED_STONES, "3")).is_true()
	assert_bool(back.holds(Progress.FITTED_STONES, "1")).is_false()


# --- The crew on stone 1 (#387) ---------------------------------------------

const MAIN_SOURCE := """extends Node
enum MainGameState { MENU, PLAYING, GAME_OVER }
var current_game_state := MainGameState.PLAYING
var force_crew_chatter := true
"""


## The crew listening, as in a real game, on prologue day 3.
func _crew_on() -> void:
	var script := GDScript.new()
	script.source_code = MAIN_SOURCE
	script.reload()
	var main := auto_free(Node.new()) as Node
	main.set_script(script)
	main.add_to_group("main")
	add_child(main)
	var chatter := auto_free(CrewChatter.new()) as CrewChatter
	add_child(chatter)
	chatter.set_process(false)  # after: ready turns it back on
	_gs.progress.set_stage(Progress.Stage.DAY_3)


func test_fitting_stone_1_has_the_crew_react_once_and_ends_day_3() -> void:
	_crew_on()
	var gate := _gate()
	await _fit(gate, GateChunks.STONE_1)
	assert_bool(_gs.progress.flagged(Progress.DAY_3_DONE)).is_true()
	assert_bool(gate.is_powered()).is_false()
	assert_array(_crew_lines()).is_equal(CrewLines.STONE_1_FITTED)
	# Another chunk home says nothing
	RobotRadio.silence()
	await _fit(gate, GateChunks.FLOATER)
	assert_array(_crew_lines()).is_empty()


func test_stone_1_as_the_fourth_fit_plays_only_the_gate_powering_up() -> void:
	_crew_on()
	var gate := _gate()
	for id in [GateChunks.FLOATER, GateChunks.STONE_2, GateChunks.STONE_3]:
		await _fit(gate, id)
	assert_array(_crew_lines()).is_empty()
	await _fit(gate, GateChunks.STONE_1)
	assert_bool(gate.is_powered()).is_true()
	assert_array(_crew_lines()).is_equal(CrewLines.GATE_POWERED)


func test_no_fit_reaction_once_the_storm_has_hit() -> void:
	_crew_on()
	_gs.progress.flag(Progress.STORM_HIT)
	await _fit(_gate(), GateChunks.STONE_1)
	assert_array(_crew_lines()).is_empty()


# --- The bay -----------------------------------------------------------------

func test_the_bay_never_takes_a_chunk() -> void:
	var block := ScrapBlock.make_chunk(0)
	_world.add_child(block)
	assert_bool(ScrapIntake.takes(block)).is_false()
	# The TALLOW's gate stone is chunk STONE_1: the bay refuses it too
	var stone := ScrapBlock.make_tallow_stone()
	_world.add_child(stone)
	assert_bool(stone.is_chunk()).is_true()
	assert_bool(ScrapIntake.takes(stone)).is_false()
	assert_bool(ScrapIntake.takes(auto_free(ScrapBlock.make(20, false)))).is_true()


func test_the_bay_at_sr7_refuses_a_chunk_let_go_over_it() -> void:
	_gs.mark_station_whole()
	_gs.progress.flag(Progress.CORE_STARTED)
	var station := load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	_world.add_child(station)
	await get_tree().process_frame
	var intake := ScrapIntake.find(get_tree())
	var block := ScrapBlock.make_chunk(1)
	_world.add_child(block)
	block.global_position = intake.catch_point()
	assert_object(ScrapIntake.accepting(get_tree(), block)).is_null()
	assert_object(CarryingState.home_for(get_tree(), block)).is_null()
	# Loose in the bay, nothing draws it in either
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_bool(block.is_in_group("freight")).is_true()
	station.free()


# --- The terminal --------------------------------------------------------------

func _terminal(gate: Gate) -> GateTerminal:
	var terminal := auto_free(GateTerminal.new()) as GateTerminal
	add_child(terminal)
	terminal.gate = gate
	terminal.gs = _gs
	terminal._refresh_hub()
	return terminal


func test_the_broken_gates_terminal_counts_its_stones() -> void:
	var gate := _gate()
	_gs.stores = 5000
	_gs.progress.mark(Progress.FITTED_STONES, "1")
	var row: Dictionary = _terminal(gate)._menu_items[0]
	assert_str(row["label"]).is_equal("STONES")
	assert_str(row["right"]).is_equal("1/4")
	assert_bool(row["enabled"]).is_false()
	# Any other Gate still asks for Stores
	var crom_row: Dictionary = _terminal(_gate(false, "Crom"))._menu_items[0]
	assert_str(crom_row["label"]).is_equal("POWER GATE")
	assert_str(crom_row["right"]).is_equal("600 CR")
	await await_idle_frame()


# --- The floater (#371) --------------------------------------------------------

## Every chunk-of-id `id` still in the freight group.
func _chunks(id: int) -> Array[ScrapBlock]:
	var out: Array[ScrapBlock] = []
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.chunk == id and not block.is_queued_for_deletion():
			out.append(block)
	return out


func test_a_fresh_broken_gate_has_its_floater_beside_its_hole() -> void:
	var gate := _gate()
	EventBus.planets_restored.emit()
	var found := _chunks(GateChunks.FLOATER)
	assert_int(found.size()).is_equal(1)
	var floater := found[0]
	assert_bool(floater.lodged).is_true()
	assert_object(floater.lodged_in).is_same(gate)
	var pose := gate.global_transform * gate.loose_pose(GateChunks.FLOATER)
	assert_vector(floater.global_position).is_equal_approx(pose.origin, Vector2(0.5, 0.5))
	# Just outside its hole, out of reach of a fit, and turned off its seated angle
	var hole := gate.hole_for(GateChunks.FLOATER)
	var d := floater.global_position.distance_to(hole.global_position)
	assert_float(d).is_greater(GateHole.FIT_RANGE)
	assert_float(d).is_less(140.0)
	assert_float(floater.global_position.distance_to(gate.global_position)).is_greater(Gate.RADIUS + Gate.RING_WIDTH / 2.0)
	assert_float(absf(wrapf(floater.global_rotation - hole.global_rotation, -PI, PI))).is_equal_approx(Gate.LOOSE_TURN, 0.01)
	# Again: no second one
	EventBus.planets_restored.emit()
	assert_int(_chunks(GateChunks.FLOATER).size()).is_equal(1)
	# None of the other chunks, and none at a whole Gate
	for id in [GateChunks.STONE_1, GateChunks.STONE_2, GateChunks.STONE_3]:
		assert_int(_chunks(id).size()).is_equal(0)


func test_the_floater_turns_slowly_where_it_hangs() -> void:
	var gate := _gate()
	# Clear of the planet (the test parks the Gate at its centre), as a Gate in orbit is
	var clear := Transform2D(0.0, Vector2(3000, 0))
	PhysicsServer2D.body_set_state(gate.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, clear)
	gate.global_transform = clear
	gate.ensure_floater()
	var floater := _chunks(GateChunks.FLOATER)[0]
	assert_float(floater.lodged_spin).is_equal(Gate.FLOATER_SPIN)
	var before := floater.global_rotation
	for i in 30:
		await get_tree().physics_frame
	var turned := wrapf(floater.global_rotation - before, -PI, PI)
	assert_float(turned).is_greater(0.0)
	assert_float(turned).is_less(0.1)
	var spot := gate.global_transform * gate.loose_pose(GateChunks.FLOATER)
	assert_float(floater.global_position.distance_to(spot.origin)).is_less(2.0)


func test_the_floater_sheds_dust_until_the_magnet_takes_it() -> void:
	var gate := _gate()
	var before := RNG.rng.state
	gate.ensure_floater()
	gate.ensure_floater()  # a second pass keeps the one
	var dust: Array = gate.get_children().filter(func(c): return c is ChunkDust)
	assert_int(dust.size()).is_equal(1)
	var shed := dust[0] as ChunkDust
	await await_millis(600)
	assert_int(shed.mote_count()).is_greater(0)
	assert_int(RNG.rng.state).is_equal(before)  # its own randomness, never the game's
	var floater := _chunks(GateChunks.FLOATER)[0]
	floater.magnet_step(Transform2D(0.0, floater.global_position + Vector2(200, 0)), Vector2.ZERO)
	assert_bool(shed.is_shedding()).is_false()


func test_the_gate_and_its_chunks_go_unnamed() -> void:
	var gate := _gate()
	gate.ensure_floater()
	assert_str(_chunks(GateChunks.FLOATER)[0].label).is_equal("???")
	assert_str(GateHole.TRACK_LABEL).is_equal("???")
	# A save from before keeps its old label in the row: it loads unnamed anyway
	var rows := Freight.snapshot_all(get_tree())
	for row in rows:
		row["label"] = "GATE STONE"
	Freight.clear_all(get_tree())
	Freight.restore_all(_world, rows, _gs.progress)
	assert_str(_chunks(GateChunks.FLOATER)[0].label).is_equal("???")


func test_a_whole_gate_has_no_floater() -> void:
	var crom := _gate(false, "Crom")
	crom.ensure_floater()
	assert_int(_chunks(GateChunks.FLOATER).size()).is_equal(0)


func test_the_floater_survives_a_save_and_load_once() -> void:
	var gate := _gate()
	gate.ensure_floater()
	var before := _chunks(GateChunks.FLOATER)[0].global_position
	var rows := Freight.snapshot_all(get_tree())
	Freight.clear_all(get_tree())
	Freight.restore_all(_world, rows, _gs.progress)
	EventBus.planets_restored.emit()
	var found := _chunks(GateChunks.FLOATER)
	assert_int(found.size()).is_equal(1)
	assert_bool(found[0].lodged).is_true()
	assert_object(found[0].lodged_in).is_same(gate)
	assert_vector(found[0].global_position).is_equal_approx(before, Vector2(0.5, 0.5))


func test_the_floater_is_gone_once_fitted() -> void:
	var gate := _gate()
	gate.ensure_floater()
	assert_int(_chunks(GateChunks.FLOATER).size()).is_equal(1)
	_gs.progress.mark(Progress.FITTED_STONES, str(GateChunks.FLOATER))
	EventBus.planets_restored.emit()
	assert_int(_chunks(GateChunks.FLOATER).size()).is_equal(0)


func test_the_floater_keeps_pace_with_the_gate() -> void:
	var gate := _gate()
	gate.ensure_floater()
	var floater := _chunks(GateChunks.FLOATER)[0]
	var moved := Transform2D(0.0, gate.global_position + Vector2(800, -300))
	PhysicsServer2D.body_set_state(gate.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, moved)
	gate.global_transform = moved
	floater._on_day_started(0)  # a new day carries the Gate off: the floater goes with it
	var spot := gate.global_transform * gate.loose_pose(GateChunks.FLOATER)
	assert_vector(floater.global_position).is_equal_approx(spot.origin, Vector2(0.5, 0.5))
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_float(floater.global_position.distance_to(spot.origin)).is_less(2.0)


func test_the_magnet_frees_the_floater_and_it_is_not_put_back() -> void:
	var gate := _gate()
	gate.ensure_floater()
	var floater := _chunks(GateChunks.FLOATER)[0]
	floater.magnet_step(Transform2D(0.0, floater.global_position + Vector2(200, 0)), Vector2.ZERO)
	assert_bool(floater.lodged).is_false()
	assert_object(floater.lodged_in).is_null()
	# Let go of far off: a load finds it there and leaves it there, no second one
	var far := gate.global_position + Vector2(3000, 0)
	floater.global_position = far
	EventBus.planets_restored.emit()
	var found := _chunks(GateChunks.FLOATER)
	assert_int(found.size()).is_equal(1)
	assert_object(found[0]).is_same(floater)
	assert_bool(floater.lodged).is_false()
	assert_vector(floater.global_position).is_equal_approx(far, Vector2(0.5, 0.5))


# --- Stone 1, the TALLOW's (#372) ----------------------------------------------

## Fitting the stone towed out of the TALLOW is day 3's job done (Progress.end_day_3). It is
## not stored at SRV-7, so the artifact locker's ARTIFACT_DELIVERED stays unmarked. Any other
## chunk's fit leaves day 3 running.
func test_fitting_stone_1_ends_day_3() -> void:
	_gs.progress.set_stage(Progress.Stage.DAY_3)
	var gate := _gate()
	var other := _chunk_near(gate, GateChunks.STONE_2, Vector2(5, 5))
	gate.hole_for(GateChunks.STONE_2).seat(other)
	assert_bool(_gs.progress.flagged(Progress.DAY_3_DONE)).is_false()
	var stone := ScrapBlock.make_tallow_stone(3)
	_world.add_child(stone)
	stone.global_position = gate.chunk_pose(GateChunks.STONE_1).origin + Vector2(15, -20)
	assert_bool(stone.is_in_group(ScrapBlock.TALLOW_GROUP)).is_true()
	assert_object(CarryingState.home_for(get_tree(), stone)).is_same(gate.hole_for(GateChunks.STONE_1))
	gate.hole_for(GateChunks.STONE_1).seat(stone)
	assert_bool(_gs.progress.flagged(Progress.DAY_3_DONE)).is_true()
	assert_bool(_gs.progress.holds(Progress.FITTED_STONES, str(GateChunks.STONE_1))).is_true()
	assert_bool(_gs.progress.flagged(Progress.ARTIFACT_DELIVERED)).is_false()
	assert_bool(stone.is_in_group(ScrapBlock.TALLOW_GROUP)).override_failure_message("home: out of Dalla's group").is_false()
	assert_bool(_gs.progress.advance_after_rest()).is_true()
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.DAY_4)


## The stone's row round-trips as itself; a save from before (a `scrap_tallow` row with no
## `scrap_chunk`: it was a can then) loads as the stone, so that save can still finish day 3.
func test_the_tallow_stone_row_and_an_old_cans_row_load_as_stone_1() -> void:
	var stone := ScrapBlock.make_tallow_stone(1)
	_world.add_child(stone)
	var row := stone.to_row()
	assert_bool(row["scrap_tallow"]).is_true()
	assert_int(int(row["scrap_chunk"])).is_equal(GateChunks.STONE_1)
	var old := row.duplicate()
	old.erase("scrap_chunk")
	for r: Dictionary in [row, old]:
		var back := Freight.from_row(_world, r) as ScrapBlock
		assert_bool(back.tallow).is_true()
		assert_bool(back.artifact).is_true()
		assert_int(back.chunk).is_equal(GateChunks.STONE_1)
		assert_bool(back.is_in_group(ScrapBlock.TALLOW_GROUP)).is_true()
		assert_vector(back.lug_facing).is_equal(ScrapBlock.LUG_SIDES[1])
		assert_float(back.mass).is_equal(ScrapBlock.TALLOW_MASS)
		assert_bool(ScrapIntake.takes(back)).is_false()


## A save from before the chunks with Veld already powered with Stores: the ring is whole, all
## four chunks in, silently, and no floater is left loose.
func test_an_old_save_with_veld_powered_loads_fully_fitted_and_quiet() -> void:
	_gs.progress.mark(Progress.POWERED_GATES, "Veld")
	var gate := _gate()
	EventBus.planets_restored.emit()
	assert_int(gate.fitted_count()).is_equal(GateChunks.COUNT)
	assert_array(gate.unfitted_chunks()).is_empty()
	assert_bool(gate.is_powered()).is_true()
	assert_array(_crew_lines()).is_empty()
	assert_int(_chunks(GateChunks.FLOATER).size()).is_equal(0)
	gate._process(0.0)
	assert_str(gate._holes_key).override_failure_message("no open holes").is_equal("")


## A save from before the chunks whose day 3 was done at the bay: the stone went into SRV-7's
## locker, so its hole counts as filled (the Gate can still be finished).
func test_an_old_save_past_day_3_has_stone_1_home() -> void:
	_gs.progress.set_stage(Progress.Stage.DAY_3)
	_gs.progress.end_day_3()
	var gate := _gate()
	EventBus.planets_restored.emit()
	assert_bool(gate.is_chunk_fitted(GateChunks.STONE_1)).is_true()
	assert_int(gate.fitted_count()).is_equal(1)
	assert_bool(gate.is_powered()).is_false()
	assert_array(_crew_lines()).is_empty()

