extends GdUnitTestSuite


const SAVE_FILE := "user://gate_test_save.cfg"
const RADIO_SCRIPT := preload("res://scripts/RobotRadio.gd")
const MSG_IDENTIFIED := "res://entities/Robot/radio/messages/gate_identified.tres"

var _gs: GameState


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


func after_test() -> void:
	RobotRadio.silence()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


func _planet(planet_name := "Veld") -> Planet:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.name = planet_name
	planet.radius = 400.0
	planet.enable_orbiting = false
	add_child(planet)
	for grown in planet.get_ore_deposits():
		grown.free()
	return planet


func _gate(planet: Planet, cost := 600) -> Gate:
	var gate := auto_free(load("res://entities/structures/Gate.tscn").instantiate()) as Gate
	gate.power_cost = cost
	gate.enable_orbiting = false
	planet.add_child(gate)
	return gate


func _moon(planet: Planet, distance := 20000.0, period := 4) -> Planet:
	var moon := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	moon.name = "Rook"
	moon.radius = 200.0
	moon.orbital_distance = distance
	moon.period_days = period
	moon.initial_angle = PI
	moon.eccentricity = 0.04
	planet.add_child(moon)
	for grown in moon.get_ore_deposits():
		grown.free()
	return moon


func _orbiting_gate(planet: Planet, follows := NodePath(), distance := 10800.0) -> Gate:
	var gate := auto_free(load("res://entities/structures/Gate.tscn").instantiate()) as Gate
	gate.orbital_distance = distance
	gate.period_days = 9
	gate.initial_angle_degrees = 40.0
	gate.geosync_with = follows
	planet.add_child(gate)
	return gate


func _place_on(day: int, moon: Planet, gate: Gate) -> void:
	moon._orbital_motion.place_for_day(day)
	gate._orbital_motion.place_for_day(day)


func _bearing_from(planet: Planet, body: Node2D) -> Vector2:
	return (body.global_position - planet.global_position).normalized()


func _radio() -> Node:
	var radio: Node = auto_free(RADIO_SCRIPT.new())
	radio.guide_awake = true
	return radio


func _ship() -> Ship:
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(ship)
	return ship


func _dock_at(ship: Ship, dockable: Node2D) -> void:
	ship.global_position = dockable.get_dock_position()
	assert_bool(ship.dock_at(dockable)).is_true()


func test_a_gate_starts_dormant_and_knows_its_planet() -> void:
	var gate := _gate(_planet("Crom"))
	assert_str(gate.save_key()).is_equal("Crom")
	assert_bool(gate.is_powered()).is_false()
	assert_int(_gs.titan_influence()).is_equal(0)


func test_powering_a_gate_spends_the_stores_and_brings_its_module_online() -> void:
	var gate := _gate(_planet("Veld"), 600)
	_gs.stores = 1000
	assert_bool(gate.power(_gs)).is_true()
	assert_int(_gs.stores).is_equal(400)
	assert_bool(gate.is_powered()).is_true()
	assert_int(_gs.titan_influence()).is_equal(1)


func test_a_gate_the_player_cannot_pay_for_stays_dormant() -> void:
	var gate := _gate(_planet("Sonder"), 2000)
	_gs.stores = 1999
	assert_bool(gate.can_afford(_gs)).is_false()
	assert_bool(gate.power(_gs)).is_false()
	assert_int(_gs.stores).is_equal(1999)
	assert_bool(gate.is_powered()).is_false()


func test_a_powered_gate_refuses_a_second_payment() -> void:
	var gate := _gate(_planet("Roke"), 600)
	_gs.stores = 2000
	assert_bool(gate.power(_gs)).is_true()
	assert_bool(gate.power(_gs)).is_false()
	assert_int(_gs.stores).is_equal(1400)
	assert_int(_gs.titan_influence()).is_equal(1)


func test_each_planets_module_counts_once_toward_titan_influence() -> void:
	_gs.stores = 10000
	_gate(_planet("Veld"), 600).power(_gs)
	_gate(_planet("Crom"), 1200).power(_gs)
	assert_int(_gs.titan_influence()).is_equal(2)
	assert_int(_gs.stores).is_equal(8200)


func test_the_minimap_echo_says_nothing_about_power() -> void:
	var gate := _gate(_planet("Veld"), 600)
	var marker := GateMinimapTarget.new(gate)
	var before := marker.echo_world_radius()
	_gs.stores = 600
	gate.power(_gs)
	assert_float(marker.echo_world_radius()).is_equal(before)
	assert_bool(marker.is_ping()).is_false()


func test_the_minimap_hides_a_gate_until_its_planet_is_scanned() -> void:
	var planet := _planet("Veld")
	var gate := _gate(planet)
	var marker := GateMinimapTarget.new(gate)
	assert_bool(marker.is_minimap_visible()).is_false()
	_gs.mark_planet_scanned(planet.save_key())
	assert_bool(marker.is_minimap_visible()).is_true()


func test_the_minimap_shows_a_gate_once_it_is_named() -> void:
	var gate := _gate(_planet("Crom"))
	var marker := GateMinimapTarget.new(gate)
	_gs.progress.mark(Progress.IDENTIFIED_GATES, gate.save_key())
	assert_bool(marker.is_minimap_visible()).is_true()


func test_new_game_powers_every_module_back_down() -> void:
	var gate := _gate(_planet("Veld"), 600)
	_gs.stores = 600
	gate.power(_gs)
	_gs.reset_all_state()
	assert_array(Array(_gs.progress.list(Progress.POWERED_GATES))).is_empty()
	assert_int(_gs.titan_influence()).is_equal(0)
	assert_bool(gate.is_powered()).is_false()


func test_a_new_game_puts_out_a_gate_that_was_lit() -> void:
	var gate := _gate(_planet("Veld"), 600)
	_gs.stores = 600
	gate.power(_gs)
	gate._process(Gate.POWER_UP_TIME)
	assert_float(gate._glow).is_equal(1.0)
	_gs.reset_all_state()
	gate._process(0.016)
	assert_float(gate._glow).is_equal(0.0)


func test_a_gate_reads_as_unidentified_until_it_is_reached() -> void:
	var gate := _gate(_planet("Crom"))
	assert_bool(gate.is_identified()).is_false()


func test_flying_close_enough_gets_the_gate_named() -> void:
	var gate := _gate(_planet("Veld"))
	var at := gate.global_position
	assert_bool(gate.identify_if_near(at + Vector2(Identifiable.RANGE + 1.0, 0.0))).is_false()
	assert_bool(gate.is_identified()).is_false()
	assert_bool(gate.identify_if_near(at + Vector2(Identifiable.RANGE - 1.0, 0.0))).is_true()
	assert_bool(gate.is_identified()).is_true()


func test_reaching_a_gate_asks_the_guide_to_name_it_once() -> void:
	var gate := _gate(_planet("Veld"))
	var requested: Array[RadioConversation] = []
	var heard := func(conv: RadioConversation) -> void: requested.append(conv)
	EventBus.radio_message_requested.connect(heard)
	gate.identify_if_near(gate.global_position + Vector2(Identifiable.RANGE + 50.0, 0.0))
	assert_array(requested).is_empty()
	gate.identify_if_near(gate.global_position)
	gate.identify_if_near(gate.global_position)
	EventBus.radio_message_requested.disconnect(heard)
	assert_int(requested.size()).is_equal(1)
	assert_str(str(requested[0].id)).is_equal("gate_identified")


func test_only_the_first_gate_named_gets_the_guides_line() -> void:
	var conv := load(MSG_IDENTIFIED) as RadioConversation
	assert_bool(conv.once).is_true()
	assert_bool(conv.pause_game).is_false()
	var radio := _radio()
	assert_int(radio.request(conv)).is_equal(RadioQueue.Result.STARTED)
	assert_int(radio.request(conv)).is_equal(RadioQueue.Result.REJECTED)


func test_naming_a_gate_leaves_its_module_offline() -> void:
	var gate := _gate(_planet("Sonder"))
	assert_bool(gate.identify()).is_true()
	assert_bool(gate.is_powered()).is_false()
	assert_int(_gs.titan_influence()).is_equal(0)


func test_a_gate_rebuilt_after_a_respawn_is_still_named() -> void:
	var planet := _planet("Roke")
	_gate(planet).identify()
	assert_bool(_gate(planet).is_identified()).is_true()


func test_new_game_makes_every_gate_unknown_again() -> void:
	var gate := _gate(_planet("Veld"))
	gate.identify()
	_gs.reset_all_state()
	assert_array(Array(_gs.progress.list(Progress.IDENTIFIED_GATES))).is_empty()
	assert_bool(gate.is_identified()).is_false()


func test_a_gate_docks_into_its_own_state_and_a_port_does_not() -> void:
	var gate := _gate(_planet("Veld"))
	assert_str(Dockable.docked_state_for(gate)).is_equal("GateDockedState")
	var port := auto_free(load("res://entities/structures/SpacePort.tscn").instantiate()) as SpacePort
	add_child(port)
	assert_str(Dockable.docked_state_for(port)).is_equal("LandedState")


func test_docking_at_a_gate_clamps_the_ship_to_it() -> void:
	var gate := _gate(_planet("Veld"))
	var ship := _ship()
	_dock_at(ship, gate)
	assert_str(ship.state_machine.get_current_state_name()).is_equal("GateDockedState")
	var state := ship.state_machine.current_state as GateDockedState
	assert_object(state.locked_dockable).is_same(gate)


func test_the_dock_point_is_the_berth_not_the_ring_centre() -> void:
	var gate := _gate(_planet("Veld"))
	gate.global_position = Vector2(500, -200)
	assert_vector(gate.get_dock_position()).is_equal_approx(
		Vector2(500, -200 + Gate.RADIUS), Vector2.ONE * 0.01)
	assert_float(gate.get_dock_distance()).is_equal(60.0)


func test_the_berth_collision_sits_across_the_mouth() -> void:
	var gate := _gate(_planet("Veld"))
	var berth := gate.get_node("Berth") as CollisionShape2D
	assert_vector(berth.position).is_equal_approx(Vector2(0, Gate.RADIUS), Vector2.ONE * 0.01)


func test_the_keystone_sits_at_the_top() -> void:
	var gate := _gate(_planet("Veld"))
	var mid: float = gate._bounds[Gate.KEYSTONE]["mid"]
	var gap := Gate.BLOCK_GAP / Gate.RADIUS
	assert_float(fposmod(mid + gap / 2.0, TAU)).is_equal_approx(3.0 * PI / 2.0, 0.001)
	assert_int(gate._bounds.size()).is_equal(Gate.SEGMENTS)


func test_drifting_out_of_the_berth_releases_the_ship() -> void:
	var gate := _gate(_planet("Veld"))
	var ship := _ship()
	_dock_at(ship, gate)
	var state := ship.state_machine.current_state as GateDockedState
	ship.global_position = gate.get_dock_position() + Vector2(gate.get_dock_distance() + 10.0, 0)
	state.physics_process(0.016)
	assert_str(ship.state_machine.get_current_state_name()).is_equal("FlyingState")


func test_a_gate_that_goes_away_releases_the_ship() -> void:
	var gate := _gate(_planet("Veld"))
	var ship := _ship()
	_dock_at(ship, gate)
	var state := ship.state_machine.current_state as GateDockedState
	gate.get_parent().remove_child(gate)
	gate.free()
	state.physics_process(0.016)
	assert_str(ship.state_machine.get_current_state_name()).is_equal("FlyingState")


func test_docking_without_a_gate_falls_straight_back_to_flying() -> void:
	var ship := _ship()
	ship.state_machine.change_state("GateDockedState")
	assert_str(ship.state_machine.get_current_state_name()).is_equal("FlyingState")


func test_docking_at_a_gate_names_it_first() -> void:
	var gate := _gate(_planet("Veld"))
	assert_bool(gate.is_identified()).is_false()
	_dock_at(_ship(), gate)
	assert_bool(gate.is_identified()).is_true()


func test_a_ship_docked_at_a_gate_is_saved_against_that_gate() -> void:
	var planet := _planet("Veld")
	var gate := _gate(planet)
	var ship := _ship()
	_dock_at(ship, gate)
	assert_str(Save._get_dockable_key_from_ship(ship)).is_equal("Veld/Gate")


func test_powering_a_gate_marks_it_once_in_the_ledger() -> void:
	var gate := _gate(_planet("Veld"), 600)
	_gs.stores = 1200
	assert_bool(gate.power(_gs)).is_true()
	assert_bool(gate.power(_gs)).is_false()
	assert_array(Array(_gs.progress.list(Progress.POWERED_GATES))).contains_exactly([gate.save_key()])
	assert_int(_gs.stores).is_equal(600)


func test_powered_gates_round_trip_through_the_save_file() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 42)
	cfg.set_value("gates", "powered", PackedStringArray(["Sun/Veld"]))
	cfg.save(SAVE_FILE)
	var ledger := Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	assert_int(ledger.count(Progress.POWERED_GATES)).is_equal(1)
	ledger.mark(Progress.POWERED_GATES, "Sun/Crom")
	cfg.load(SAVE_FILE)
	assert_int(cfg.get_value("stats", "stores")).is_equal(42)
	assert_array(Array(cfg.get_value("gates", "powered"))).contains_exactly(["Sun/Veld", "Sun/Crom"])


func test_a_save_from_before_gates_reads_as_nothing_powered() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 7)
	cfg.save(SAVE_FILE)
	var ledger := Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	assert_int(ledger.count(Progress.POWERED_GATES)).is_equal(0)


func test_naming_a_gate_marks_it_once_in_the_ledger() -> void:
	var gate := _gate(_planet("Veld"))
	assert_bool(gate.identify()).is_true()
	assert_bool(gate.identify()).is_false()
	assert_array(Array(_gs.progress.list(Progress.IDENTIFIED_GATES))).contains_exactly([gate.save_key()])


func test_named_gates_come_back_on_a_continue() -> void:
	var planet := _planet("Crom")
	_gate(planet).identify()
	_gs.progress = _gs.progress.resumed()
	assert_bool(_gate(planet).is_identified()).is_true()


func test_named_gates_round_trip_through_the_save_file() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 42)
	cfg.set_value("gates", "identified", PackedStringArray(["Sun/Veld"]))
	cfg.save(SAVE_FILE)
	var ledger := Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	assert_bool(ledger.holds(Progress.IDENTIFIED_GATES, "Sun/Veld")).is_true()
	ledger.mark(Progress.IDENTIFIED_GATES, "Sun/Crom")
	cfg.load(SAVE_FILE)
	assert_int(cfg.get_value("stats", "stores")).is_equal(42)
	assert_array(Array(cfg.get_value("gates", "identified"))).contains_exactly(["Sun/Veld", "Sun/Crom"])
	assert_int(ledger.count(Progress.POWERED_GATES)).is_equal(0)
	assert_bool(cfg.has_section_key("gates", "powered")).is_false()


func test_naming_a_gate_needs_an_existing_save_file() -> void:
	var ledger := Progress.new(Progress.FileStore.new(SAVE_FILE))
	assert_bool(ledger.mark(Progress.IDENTIFIED_GATES, "Sun/Veld")).is_true()
	assert_bool(FileAccess.file_exists(SAVE_FILE)).is_false()


func test_a_save_from_before_gates_were_named_reads_as_nothing_named() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 7)
	cfg.save(SAVE_FILE)
	var ledger := Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	assert_array(Array(ledger.list(Progress.IDENTIFIED_GATES))).is_empty()


func test_a_geosync_gate_sits_on_the_line_between_the_planet_and_its_moon() -> void:
	var planet := _planet()
	var moon := _moon(planet)
	var gate := _orbiting_gate(planet, NodePath("../Rook"))
	await get_tree().process_frame

	for day in [1, 2, 3, 41]:
		_place_on(day, moon, gate)
		assert_float(_bearing_from(planet, gate).dot(_bearing_from(planet, moon))) \
			.is_equal_approx(1.0, 0.0001)
		assert_float(gate.global_position.distance_to(planet.global_position)) \
			.is_less(moon.global_position.distance_to(planet.global_position))


func test_a_geosync_gate_keeps_up_with_the_moon_it_follows() -> void:
	var planet := _planet()
	var moon := _moon(planet)
	var gate := _orbiting_gate(planet, NodePath("../Rook"))
	await get_tree().process_frame

	assert_int(gate._orbital_motion.effective_period()).is_equal(moon._orbital_motion.effective_period())
	for day in [0, 1, 3, 17]:
		assert_float(gate._orbital_motion.angle_on(day)) \
			.is_equal(moon._orbital_motion.angle_on(day))


func test_a_gate_with_nothing_to_follow_runs_on_its_own_orbit() -> void:
	var planet := _planet()
	var moon := _moon(planet)
	var gate := _orbiting_gate(planet)
	await get_tree().process_frame

	_place_on(3, moon, gate)
	assert_bool(gate._orbital_motion.is_phase_locked()).is_false()
	assert_float(_bearing_from(planet, gate).dot(_bearing_from(planet, moon))) \
		.is_less(0.999)
