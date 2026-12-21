extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")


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
	assert_float(stone.answer_range).is_equal(0.0)
	var lug_out := stone.lug_global().distance_to(gate.rock.global_position)
	assert_float(lug_out).is_greater(gate.rock.ground_radius())
	assert_float(lug_out).is_less(gate.rock.ground_radius() + GateRock.EXPOSED + 4.0)
	assert_float(stone.global_position.distance_to(gate.rock.global_position)).is_less(gate.rock.ground_radius())
	var out := (stone.lug_global() - gate.rock.global_position).normalized()
	assert_float(out.dot((gate.global_position - gate.rock.global_position).normalized())).is_greater(0.8)
	assert_float(stone.ground_point().distance_to(gate.rock.global_position)).is_equal_approx(gate.rock.ground_radius(), 1.0)
	EventBus.planets_restored.emit()
	assert_int(_stone_2().size()).is_equal(1)


func test_a_whole_gate_has_no_rock_and_no_stone_2() -> void:
	var gate := _gate(false)
	gate.ensure_stone_2()
	assert_object(gate.rock).is_null()
	assert_int(_stone_2().size()).is_equal(0)


func test_pinged_it_tears_like_the_tallows_and_sends_nothing_back() -> void:
	_gate().ensure_stone_2()
	var stone := _stone_2()[0]
	assert_float(stone.answer_clarity(SonarPulse.END_RADIUS, SonarPulse.END_RADIUS)).is_equal(1.0)
	assert_float(stone.answer_clarity(SonarPulse.END_RADIUS + 1.0, SonarPulse.END_RADIUS)).is_equal(0.0)
	assert_bool(stone.tear().is_tearing()).is_false()
	stone.on_sonar_touched(4.0, 1.0)
	assert_bool(stone.tear().is_tearing()).is_true()
	assert_array(stone.find_children("*", "SonarEcho", true, false)).is_empty()


func test_every_stone_tears_and_plain_scrap_does_not() -> void:
	var stones: Array[ScrapBlock] = [ScrapBlock.make_artifact(), ScrapBlock.make_tallow_stone()]
	for id in GateChunks.COUNT:
		stones.append(ScrapBlock.make_chunk(id))
	for stone in stones:
		_world.add_child(stone)
		stone.on_sonar_touched(2.0, 1.0)
		assert_bool(stone.tear().is_tearing()).override_failure_message(stone.label).is_true()
		assert_array(stone.find_children("*", "SonarEcho", true, false)).is_empty()
	var plain := ScrapBlock.make(20, false)
	_world.add_child(plain)
	plain.on_sonar_touched(1.0, 1.0)
	assert_object(plain.tear()).is_null()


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
	assert_float(found[0].answer_range).is_equal(0.0)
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
	var body: Transform2D = PhysicsServer2D.body_get_state(gate.rock.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM)
	assert_vector(body.origin).is_equal_approx(gate.rock.global_position, Vector2(1.0, 1.0))
	assert_float(stone.global_position.distance_to(stone.lodged_spot())).is_less(2.0)


func test_the_rock_turns_very_slowly_and_carries_the_stone() -> void:
	var gate := _gate()
	gate.ensure_stone_2()
	var stone := _stone_2()[0]
	var rock := gate.rock
	assert_float(TAU / GateRock.SPIN).override_failure_message("seconds a turn").is_greater(600.0)
	var from := rock.rotation
	var seat := rock.to_local(stone.lug_global())
	var facing := stone.global_rotation - rock.global_rotation
	for i in 60:
		await get_tree().physics_frame
	assert_float(angle_difference(from, rock.rotation)).is_equal_approx(GateRock.SPIN, GateRock.SPIN * 0.1)
	# A knock out of line, far more than a minute's turn: it has to come back.
	rock.rotation += 1.0
	for i in 5:
		await get_tree().physics_frame
	assert_vector(rock.to_local(stone.lug_global())).is_equal_approx(seat, Vector2(0.5, 0.5))
	assert_float(angle_difference(facing, stone.global_rotation - rock.global_rotation)).is_equal_approx(0.0, 0.005)
	var body: Transform2D = PhysicsServer2D.body_get_state(rock.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM)
	assert_float(angle_difference(body.get_rotation(), rock.global_rotation)).is_equal_approx(0.0, 0.005)


func _trail(gate: Gate) -> StoneTrail:
	return gate.get_node_or_null("StoneTrail") as StoneTrail


func test_grit_runs_from_stone_2s_hole_to_the_rock() -> void:
	var gate := _gate()
	var trail := _trail(gate)
	assert_object(trail).is_not_null()
	assert_int(trail.grains.size()).is_between(60, 130)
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
	assert_int(thirds[2]).override_failure_message("and it gets there: %s" % [thirds]).is_greater(10)


func test_the_grit_is_only_for_show_and_stays_once_stone_2_is_home() -> void:
	_gs.progress.mark(Progress.FITTED_STONES, str(GateChunks.STONE_2))
	var gate := _gate()
	var trail := _trail(gate)
	assert_object(trail).is_not_null()
	assert_int(trail.get_child_count()).override_failure_message("nothing to hit").is_equal(0)


func test_a_ping_runs_a_light_along_the_grit_and_it_goes_out() -> void:
	var trail := _trail(_gate())
	trail.set_process(false)
	assert_bool(trail.is_in_group(&"deep_space")).override_failure_message("heard from outside Veld's orbit").is_true()
	var lit := func() -> int:
		return range(trail.grains.size()).filter(func(i: int) -> bool: return trail.glow_at(i) > 0.0).size()
	assert_int(lit.call()).is_equal(0)
	trail.on_sonar_touched()
	trail._process(0.3)
	assert_int(lit.call()).override_failure_message("only near the touch at first").is_between(1, trail.grains.size() / 2)
	for i in 23:
		trail._process(0.1)
	assert_int(lit.call()).override_failure_message("the whole way").is_equal(trail.grains.size())
	for i in 80:
		trail._process(0.1)
	assert_int(lit.call()).is_equal(0)
	assert_bool(trail.is_lit()).is_false()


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


func test_a_stone_saved_in_the_old_round_rock_moves_to_this_ones_edge() -> void:
	var gate := _gate()
	gate.ensure_stone_2()
	var stone := _stone_2()[0]
	var seat := stone.lodged_offset
	stone.lodged_offset = seat.normalized() * (seat.length() - 23.0)
	gate.rock.bury(stone)
	assert_vector(stone.lodged_offset).is_equal_approx(seat, Vector2(0.1, 0.1))


func test_the_rocks_outline_is_one_shape_and_holds_the_seat() -> void:
	var rock := auto_free(GateRock.new()) as GateRock
	rock.position = GateRock.home()
	assert_array(Geometry2D.decompose_polygon_in_convex(rock.outline)).is_not_empty()
	var seat := rock.sunk_direction() * rock.ground_radius()
	assert_bool(Geometry2D.is_point_in_polygon(seat * 0.97, rock.outline)).is_true()
	assert_bool(Geometry2D.is_point_in_polygon(seat * 1.03, rock.outline)).is_false()


func test_a_pinged_stone_lights_the_rock_until_it_fades() -> void:
	var gate := _gate()
	gate.ensure_stone_2()
	var stone := _stone_2()[0]
	assert_object(gate.rock._glow()).is_equal(Vector4.ZERO)
	stone.on_sonar_touched(1.0, 1.0)
	assert_float(gate.rock._glow().w).is_greater(0.3)
	stone.tear()._process(ArtifactTear.TEAR + 0.1)
	assert_object(gate.rock._glow()).is_equal(Vector4.ZERO)


func test_the_rocks_shape_never_rolls_the_games_dice() -> void:
	var before := RNG.rng.state
	var rock := auto_free(GateRock.new()) as GateRock
	assert_int(RNG.rng.state).is_equal(before)
	var again := auto_free(GateRock.new()) as GateRock
	assert_vector(again.outline[3]).is_equal(rock.outline[3])


func _at_the_rock(gate: Gate) -> Array:
	return get_tree().get_nodes_in_group("freight").filter(func(n: Node2D) -> bool:
		return not n.is_queued_for_deletion() and n.global_position.distance_to(gate.rock.global_position) < 900.0)


func test_only_the_stone_is_out_at_the_rock() -> void:
	var gate := _gate()
	EventBus.planets_restored.emit()
	assert_int(_at_the_rock(gate).size()).is_equal(1)
	assert_object(_at_the_rock(gate)[0]).is_same(_stone_2()[0])


func _old_plating_row(gate: Gate, lodged: bool) -> Dictionary:
	var block := ScrapBlock.make(20, false)
	block.junk = true
	_world.add_child(block)
	block.global_position = gate.rock.global_position + Vector2(400, 0)
	if lodged:
		block.lodge_in(gate.rock, Vector2(400, 0))
	var row := block.to_row()
	assert_bool(row.has("scrap_plating")).override_failure_message("never saved again").is_false()
	row["scrap_plating"] = true
	Freight.clear_all(get_tree())
	return row


func test_an_old_saves_plating_goes_from_round_the_rock() -> void:
	var gate := _gate()
	Freight.restore_all(_world, [_old_plating_row(gate, true)], _gs.progress)
	assert_int(_at_the_rock(gate).size()).is_equal(1)
	EventBus.planets_restored.emit()
	assert_int(_at_the_rock(gate).size()).is_equal(1)
	assert_object(_at_the_rock(gate)[0]).is_same(_stone_2()[0])


func test_an_old_saves_plating_let_go_of_stays() -> void:
	var gate := _gate()
	Freight.restore_all(_world, [_old_plating_row(gate, false)], _gs.progress)
	EventBus.planets_restored.emit()
	assert_int(_at_the_rock(gate).size()).is_equal(2)


const MAIN_SOURCE := """extends Node
enum MainGameState { MENU, PLAYING, GAME_OVER }
var current_game_state := MainGameState.PLAYING
var force_crew_chatter := true
func is_playing() -> bool:
	return current_game_state == MainGameState.PLAYING
"""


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
	_gs.progress.set_stage(Progress.Stage.OPEN)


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
		out.append([l.callsign, l.display_text()])
	for p in RobotRadio.crew_channel.pending():
		out.append([(p["line"] as RadioLine).callsign, (p["line"] as RadioLine).display_text()])
	return out


func test_fitting_stone_2_has_kit_speak_once() -> void:
	_crew_listening()
	var gate := _gate()
	await _fit_chunk(gate, GateChunks.STONE_2)
	assert_bool(_gs.progress.holds(Progress.FITTED_STONES, str(GateChunks.STONE_2))).is_true()
	assert_bool(gate.is_powered()).is_false()
	assert_array(_said()).is_equal(Said.t(CrewLines.STONE_2_FITTED))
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
	assert_array(_said()).is_equal(Said.t(CrewLines.GATE_POWERED))


func _scope() -> Minimap:
	var minimap := auto_free(Minimap.new()) as Minimap
	add_child(minimap)
	minimap.set_process(false)
	return minimap


func test_the_rock_echoes_in_its_own_shape_before_it_is_ever_seen() -> void:
	var gate := _gate()
	var target := AsteroidMinimapTarget.new(gate.rock, gate.rock.chart_key)
	assert_bool(target.is_minimap_visible()).is_true()
	assert_float(target.echo_world_radius()).is_equal(GateRock.RADIUS)
	assert_int(target.echo_outline().size()).is_equal(gate.rock.outline.size())
	assert_vector(target.echo_outline()[0]).is_equal_approx(gate.rock.to_global(gate.rock.outline[0]), Vector2(0.1, 0.1))


func test_the_rock_goes_on_the_chart_once_it_is_on_screen() -> void:
	var minimap := _scope()
	var gate := _gate()
	await await_idle_frame()
	var at := gate.rock.global_position
	assert_array(minimap.located()).is_empty()
	assert_array(minimap.search_areas()).override_failure_message("no hint of it before").is_empty()
	minimap.pinpoint(Rect2(at + Vector2(400, 400), Vector2(800, 600)))
	assert_array(minimap.located()).is_empty()
	minimap.pinpoint(Rect2(at - Vector2(400, 300), Vector2(800, 600)))
	var marks := minimap.located()
	assert_int(marks.size()).is_equal(1)
	assert_str(marks[0]["label"]).is_equal("ASTEROID")
	assert_object(marks[0]["node"]).is_same(gate.rock)
	assert_array(marks[0]["outline"]).is_not_empty()
	assert_bool(_gs.progress.holds(Progress.PINPOINTED, gate.rock.chart_key)).is_true()


func test_a_freed_rock_leaves_the_scope() -> void:
	var minimap := _scope()
	var gate := _gate()
	await await_idle_frame()
	var rocks := func() -> int:
		return minimap.targets.filter(func(t: MinimapTarget) -> bool: return t is AsteroidMinimapTarget).size()
	assert_int(rocks.call()).is_equal(1)
	gate.rock.free()
	assert_int(rocks.call()).is_equal(0)
