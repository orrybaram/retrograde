extends GdUnitTestSuite

## Stone 2 (#391): the Veld Gate's chunk GateChunks.STONE_2, buried in a boulder (GateRock)
## out past the ring, from the first day in every save until it is fitted. It answers a
## Sweep from ANSWER_RANGE, the Aux never tears it out and the Burn does, and a load puts it
## back where it was, once.

var _world: Node2D
var _gs: GameState
var _was_crew_off: bool


func before_test() -> void:
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_was_crew_off = RobotRadio.crew_off
	RobotRadio.crew_off = false
	RobotRadio.silence()


func after_test() -> void:
	Freight.clear_all(get_tree())
	NavSystem.track_home()
	RobotRadio.silence()
	RobotRadio.crew_off = _was_crew_off


## A broken (Veld) or whole Gate on a small planet, moved clear of the planet as one in
## orbit is (the test parks it at the planet's centre).
func _gate(is_broken := true) -> Gate:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.name = "Veld" if is_broken else "Crom"
	planet.radius = 400.0
	planet.enable_orbiting = false
	_world.add_child(planet)
	for grown in planet.get_ore_deposits():
		grown.free()
	var gate := load("res://entities/structures/Gate.tscn").instantiate() as Gate
	gate.broken = is_broken
	gate.enable_orbiting = false
	planet.add_child(gate)
	_move(gate, Vector2(6000, 0))
	return gate


func _move(gate: Gate, to: Vector2) -> void:
	var t := Transform2D(gate.global_rotation, to)
	PhysicsServer2D.body_set_state(gate.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, t)
	gate.global_transform = t


func _stone_2() -> Array[ScrapBlock]:
	var out: Array[ScrapBlock] = []
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.chunk == GateChunks.STONE_2 and not block.is_queued_for_deletion():
			out.append(block)
	return out


func test_a_fresh_veld_gate_has_stone_2_buried_in_its_rock() -> void:
	var gate := _gate()
	EventBus.planets_restored.emit()
	assert_object(gate.rock).is_not_null()
	assert_float(gate.rock.global_position.distance_to(gate.global_position)).is_equal_approx(GateRock.DISTANCE, 1.0)
	var found := _stone_2()
	assert_int(found.size()).is_equal(1)
	var stone := found[0]
	assert_bool(stone.is_buried()).is_true()
	assert_object(stone.lodged_in).is_same(gate.rock)
	assert_float(stone.pull_threshold).is_equal(GateRock.THRESHOLD)
	assert_float(stone.answer_range).is_equal(GateRock.ANSWER_RANGE)
	# Its Lug out of the rock, the rest sunk in it
	var lug_out := stone.lug_global().distance_to(gate.rock.global_position)
	assert_float(lug_out).is_greater(GateRock.RADIUS)
	assert_float(lug_out).is_less(GateRock.RADIUS + GateRock.EXPOSED + 4.0)
	assert_float(stone.global_position.distance_to(gate.rock.global_position)).is_less(GateRock.RADIUS)
	# Facing back toward the Gate, so the pilot comes on it from there
	var out := (stone.lug_global() - gate.rock.global_position).normalized()
	assert_float(out.dot((gate.global_position - gate.rock.global_position).normalized())).is_greater(0.8)
	# Its ground is the rock's
	assert_float(stone.ground_point().distance_to(gate.rock.global_position)).is_equal_approx(GateRock.RADIUS, 1.0)
	# Asked again: still one
	EventBus.planets_restored.emit()
	assert_int(_stone_2().size()).is_equal(1)


func test_a_whole_gate_has_no_rock_and_no_stone_2() -> void:
	var gate := _gate(false)
	gate.ensure_stone_2()
	assert_object(gate.rock).is_null()
	assert_int(_stone_2().size()).is_equal(0)


func test_it_answers_a_sweep_from_the_rocks_range_and_no_further() -> void:
	_gate().ensure_stone_2()
	var stone := _stone_2()[0]
	assert_float(stone.answer_clarity(650.0, SonarPulse.END_RADIUS)).is_greater(0.0)
	assert_float(stone.answer_clarity(1000.0, SonarPulse.END_RADIUS)).is_equal(0.0)


func test_the_aux_never_tears_it_out_and_the_burn_does() -> void:
	_gate().ensure_stone_2()
	var stone := _stone_2()[0]
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	var out := Vector2.UP
	var aux := FlyingState.pull_force(out, 1.0, out)
	assert_bool(stone.pull(aux, 60.0)).override_failure_message("a minute on the Aux").is_false()
	assert_float(stone.pull_progress).is_equal(0.0)
	var burn := FlyingState.pull_force(out, 1.0, out, ship.boost_power_multiplier)
	assert_bool(stone.pull(burn, GateRock.PULL_TIME + 0.1)).is_true()


func test_torn_out_it_is_not_put_back() -> void:
	var gate := _gate()
	gate.ensure_stone_2()
	var stone := _stone_2()[0]
	stone.break_free(null)
	stone.lodged = false
	stone.lodged_in = null
	var far := gate.global_position + Vector2(-2000, 500)
	stone.global_position = far
	EventBus.planets_restored.emit()
	var found := _stone_2()
	assert_int(found.size()).is_equal(1)
	assert_object(found[0]).is_same(stone)
	assert_bool(stone.is_buried()).is_false()
	assert_vector(stone.global_position).is_equal_approx(far, Vector2(0.5, 0.5))


func test_buried_it_survives_a_save_and_load_once_in_the_same_spot() -> void:
	var gate := _gate()
	gate.ensure_stone_2()
	var stone := _stone_2()[0]
	# Partly pulled: the rise it won is kept
	stone.pull(5.0, GateRock.PULL_TIME * 0.5)
	var before := stone.lodged_spot()
	var rows := Freight.snapshot_all(get_tree())
	Freight.clear_all(get_tree())
	Freight.restore_all(_world, rows, _gs.progress)
	EventBus.planets_restored.emit()
	var found := _stone_2()
	assert_int(found.size()).is_equal(1)
	assert_bool(found[0].is_buried()).is_true()
	assert_object(found[0].lodged_in).is_same(gate.rock)
	assert_float(found[0].pull_threshold).is_equal(GateRock.THRESHOLD)
	assert_float(found[0].answer_range).is_equal(GateRock.ANSWER_RANGE)
	assert_vector(found[0].global_position).is_equal_approx(before, Vector2(0.5, 0.5))


func test_on_tow_it_survives_a_save_and_load_once_where_it_was() -> void:
	var gate := _gate()
	gate.ensure_stone_2()
	var stone := _stone_2()[0]
	stone.break_free(null)
	stone.magnet_step(Transform2D(0.0, stone.global_position + Vector2(200, 0)), Vector2.ZERO)
	var at := gate.global_position + Vector2(-900, 0)
	stone.global_position = at
	var rows := Freight.snapshot_all(get_tree())
	Freight.clear_all(get_tree())
	Freight.restore_all(_world, rows, _gs.progress)
	EventBus.planets_restored.emit()
	var found := _stone_2()
	assert_int(found.size()).is_equal(1)
	assert_bool(found[0].is_buried()).is_false()
	assert_bool(found[0].lodged).is_false()
	assert_vector(found[0].global_position).is_equal_approx(at, Vector2(0.5, 0.5))


func test_once_fitted_it_is_gone_and_not_put_back() -> void:
	var gate := _gate()
	gate.ensure_stone_2()
	_gs.progress.mark(Progress.FITTED_STONES, str(GateChunks.STONE_2))
	EventBus.planets_restored.emit()
	assert_int(_stone_2().size()).is_equal(0)


func test_the_rock_and_stone_keep_pace_with_the_gate() -> void:
	var gate := _gate()
	gate.ensure_stone_2()
	var stone := _stone_2()[0]
	var offset := gate.rock.global_position - gate.global_position
	_move(gate, gate.global_position + Vector2(800, -300))
	stone._on_day_started(0)
	assert_vector(gate.rock.global_position - gate.global_position).is_equal_approx(offset, Vector2(0.5, 0.5))
	await get_tree().physics_frame
	await get_tree().physics_frame
	# The rock's body went with it, not just its node
	var body: Transform2D = PhysicsServer2D.body_get_state(gate.rock.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM)
	assert_vector(body.origin).is_equal_approx(gate.rock.global_position, Vector2(1.0, 1.0))
	assert_float(stone.global_position.distance_to(stone.lodged_spot())).is_less(2.0)


func _trail(gate: Gate) -> StoneTrail:
	return gate.get_node_or_null("StoneTrail") as StoneTrail


func test_grit_runs_from_stone_2s_hole_to_the_rock() -> void:
	var gate := _gate()
	var trail := _trail(gate)
	assert_object(trail).is_not_null()
	assert_int(trail.grains.size()).is_greater(250)
	var line := GateRock.home().normalized()
	var thirds := [0, 0, 0]
	var third := (GateRock.DISTANCE - GateRock.RADIUS - StoneTrail.FROM) / 3.0
	for grain in trail.grains:
		var at := gate.to_local(trail.to_global(grain))
		var out := at.dot(line)
		assert_float(out).is_between(StoneTrail.FROM - 1.0, GateRock.DISTANCE - GateRock.RADIUS + 1.0)
		assert_float(absf(at.cross(line))).is_less(StoneTrail.SPREAD * 3.0 + 1.0)
		thirds[clampi(int((out - StoneTrail.FROM) / third), 0, 2)] += 1
	assert_int(thirds[0]).override_failure_message("thickest by the ring: %s" % [thirds]).is_greater(thirds[2])
	assert_int(thirds[2]).override_failure_message("and it gets there: %s" % [thirds]).is_greater(40)


func test_the_grit_is_only_for_show_and_stays_once_stone_2_is_home() -> void:
	_gs.progress.mark(Progress.FITTED_STONES, str(GateChunks.STONE_2))
	var gate := _gate()
	var trail := _trail(gate)
	assert_object(trail).is_not_null()
	assert_array(trail.get_groups()).is_empty()
	assert_int(trail.get_child_count()).override_failure_message("nothing to hit").is_equal(0)


func test_the_grit_is_the_same_every_time_off_its_own_dice() -> void:
	RNG.rng.seed = 5
	var before := RNG.rng.state
	var a := auto_free(StoneTrail.new()) as StoneTrail
	var b := auto_free(StoneTrail.new()) as StoneTrail
	a.lay_toward(GateRock.home(), GateRock.RADIUS)
	b.lay_toward(GateRock.home(), GateRock.RADIUS)
	assert_bool(a.grains == b.grains).is_true()
	assert_int(RNG.rng.state).is_equal(before)


func test_a_whole_gate_has_no_grit() -> void:
	assert_object(_trail(_gate(false))).is_null()


func test_the_rocks_shape_never_rolls_the_games_dice() -> void:
	var before := RNG.rng.state
	var rock := auto_free(GateRock.new()) as GateRock
	assert_int(RNG.rng.state).is_equal(before)
	assert_int(rock.outline.size()).is_equal(GateRock.SIDES)
	# Two rocks are the same rock
	var again := auto_free(GateRock.new()) as GateRock
	assert_vector(again.outline[3]).is_equal(rock.outline[3])


# --- The plating halo (#392) ----------------------------------------------------

func _plating() -> Array[ScrapBlock]:
	var out: Array[ScrapBlock] = []
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.plating and not block.is_queued_for_deletion():
			out.append(block)
	return out


func test_junk_plating_drifts_in_a_halo_round_the_rock_once_a_save() -> void:
	var gate := _gate()
	var before := RNG.rng.state
	EventBus.planets_restored.emit()
	assert_int(RNG.rng.state).is_equal(before)  # a fixed halo, never the game's dice
	var plating := _plating()
	assert_int(plating.size()).is_equal(GateRock.PLATING)
	for block in plating:
		assert_bool(block.junk).is_true()
		assert_bool(block.stacks()).override_failure_message("the stack takes it").is_true()
		assert_int(block.value).is_greater(0)
		assert_bool(block.lodged).is_true()
		assert_object(block.lodged_in).is_same(gate.rock)
		var d := block.global_position.distance_to(gate.rock.global_position)
		assert_float(d).is_between(GateRock.PLATING_FROM - 1.0, GateRock.PLATING_TO + 1.0)
	assert_bool(_gs.progress.flagged(Progress.ROCK_PLATING)).is_true()
	EventBus.planets_restored.emit()
	assert_int(_plating().size()).is_equal(GateRock.PLATING)


func test_plating_survives_a_load_lodged_where_it_was() -> void:
	var gate := _gate()
	gate.ensure_stone_2()
	var spots := _plating().map(func(b: ScrapBlock) -> Vector2: return b.lodged_spot())
	var rows := Freight.snapshot_all(get_tree())
	Freight.clear_all(get_tree())
	Freight.restore_all(_world, rows, _gs.progress)
	EventBus.planets_restored.emit()
	var back := _plating()
	assert_int(back.size()).is_equal(GateRock.PLATING)
	for block in back:
		assert_object(block.lodged_in).is_same(gate.rock)
		assert_float(block.lodged_spin).is_equal(GateRock.plating_spin(block.lodged_offset))
		var near := INF
		for spot: Vector2 in spots:
			near = minf(near, spot.distance_to(block.global_position))
		assert_float(near).is_less(0.5)


func test_plating_taken_away_is_not_put_back() -> void:
	var gate := _gate()
	gate.ensure_stone_2()
	var block := _plating()[0]
	block.magnet_step(Transform2D(0.0, block.global_position + Vector2(200, 0)), Vector2.ZERO)
	assert_bool(block.lodged).is_false()
	block.queue_free()  # delivered, say
	await get_tree().process_frame
	EventBus.planets_restored.emit()
	assert_int(_plating().size()).is_equal(GateRock.PLATING - 1)


func test_plating_is_put_out_even_once_stone_2_is_fitted() -> void:
	var gate := _gate()
	_gs.progress.mark(Progress.FITTED_STONES, str(GateChunks.STONE_2))
	gate.ensure_stone_2()
	assert_int(_plating().size()).is_equal(GateRock.PLATING)
	assert_int(_stone_2().size()).is_equal(0)


# --- Bex on stone 2 (#393) --------------------------------------------------------

const MAIN_SOURCE := """extends Node
enum MainGameState { MENU, PLAYING, GAME_OVER }
var current_game_state := MainGameState.PLAYING
var force_crew_chatter := true
"""


## The crew listening, as in a real game, on prologue day 4.
func _crew_listening() -> void:
	var script := GDScript.new()
	script.source_code = MAIN_SOURCE
	script.reload()
	var main := auto_free(Node.new()) as Node
	main.set_script(script)
	main.add_to_group("main")
	add_child(main)
	var chatter := auto_free(CrewChatter.new()) as CrewChatter
	add_child(chatter)
	chatter.set_process(false)
	_gs.progress.set_stage(Progress.Stage.DAY_4)


## Chunk `id` let go of beside its own hole, and drawn home.
func _fit_chunk(gate: Gate, id: int) -> void:
	var block := ScrapBlock.make_chunk(id)
	_world.add_child(block)
	var pose := gate.chunk_pose(id)
	block.global_position = pose.origin + Vector2(20, -10)
	block.global_rotation = pose.get_rotation() + 0.7
	gate.hole_for(id).call("seat", block)
	await await_millis(int(GateHole.SEAT_TIME * 1000.0) + 250)


func _said() -> Array:
	var out := []
	if RobotRadio.crew_channel.is_active():
		var l := RobotRadio.crew_channel.current_line()
		out.append([l.callsign, l.text])
	for p in RobotRadio.crew_channel.pending():
		out.append([(p["line"] as RadioLine).callsign, (p["line"] as RadioLine).text])
	return out


func test_fitting_stone_2_has_bex_speak_once() -> void:
	_crew_listening()
	var gate := _gate()
	await _fit_chunk(gate, GateChunks.STONE_2)
	assert_bool(_gs.progress.holds(Progress.FITTED_STONES, str(GateChunks.STONE_2))).is_true()
	assert_bool(gate.is_powered()).is_false()
	assert_array(_said()).is_equal(CrewLines.STONE_2_FITTED)
	RobotRadio.silence()
	await _fit_chunk(gate, GateChunks.FLOATER)
	assert_array(_said()).is_empty()


func test_stone_2_as_the_fourth_fit_plays_only_the_gate_powering_up() -> void:
	_crew_listening()
	var gate := _gate()
	for id in [GateChunks.FLOATER, GateChunks.STONE_1, GateChunks.STONE_3]:
		await _fit_chunk(gate, id)
	RobotRadio.silence()
	await _fit_chunk(gate, GateChunks.STONE_2)
	assert_bool(gate.is_powered()).is_true()
	assert_array(_said()).is_equal(CrewLines.GATE_POWERED)
