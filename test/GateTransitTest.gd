extends GdUnitTestSuite


var _gs: GameState


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


func _gate(planet_name: String, orbit: float) -> Gate:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.name = planet_name
	planet.planet_name = planet_name
	planet.radius = 400.0
	planet.orbital_distance = orbit
	planet.enable_orbiting = false
	add_child(planet)
	for grown in planet.get_ore_deposits():
		grown.free()
	var gate := auto_free(load("res://entities/structures/Gate.tscn").instantiate()) as Gate
	gate.power_cost = 0
	gate.enable_orbiting = false
	planet.add_child(gate)
	return gate


func _power(gate: Gate) -> Gate:
	_gs.progress.mark(Progress.POWERED_GATES, gate.save_key())
	return gate


func _ship() -> Ship:
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(ship)
	return ship


func _dock_at(ship: Ship, gate: Gate) -> void:
	ship.global_position = gate.get_dock_position()
	ship.dock_at(gate)


func _labels(items: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for item in items:
		out.append(item["label"])
	return out


func test_the_linked_gates_are_the_other_powered_ones_sun_outwards() -> void:
	var here := _power(_gate("Veld", 253125.0))
	_power(_gate("Crom", 168750.0))
	_power(_gate("TERRA-0", 50000.0))
	var names: Array[String] = []
	for gate in GateTransit.destinations(here, get_tree()):
		names.append(GateTransit.label_for(gate))
	assert_array(names).contains_exactly(["TERRA-0", "CROM"])


func test_a_dormant_gate_is_not_a_destination() -> void:
	var here := _power(_gate("Veld", 253125.0))
	_gate("Crom", 168750.0)
	assert_array(GateTransit.destinations(here, get_tree())).is_empty()


func test_the_gate_the_ship_is_sitting_in_is_never_its_own_destination() -> void:
	var here := _power(_gate("Veld", 253125.0))
	assert_array(GateTransit.destinations(here, get_tree())).is_empty()
	assert_bool(GateTransit.can_transit(here, here)).is_false()


func test_transit_needs_both_ends_online() -> void:
	var here := _power(_gate("Veld", 253125.0))
	var dormant := _gate("Crom", 168750.0)
	assert_bool(GateTransit.can_transit(here, dormant)).is_false()
	assert_bool(GateTransit.can_transit(here, _power(dormant))).is_true()


func _terminal() -> GateTerminal:
	var terminal := auto_free(GateTerminal.new()) as GateTerminal
	add_child(terminal)
	return terminal


# The old rows are queued for freeing: without a frame they count as leaks.
func _open_transit(terminal: GateTerminal) -> void:
	terminal._open_transit()
	await get_tree().process_frame


func test_the_transit_list_holds_one_row_per_linked_gate() -> void:
	var here := _power(_gate("Veld", 253125.0))
	_power(_gate("Crom", 168750.0))
	_power(_gate("Roke", 75000.0))
	var terminal := _terminal()
	terminal.open(here)
	await _open_transit(terminal)
	assert_array(_labels(terminal._menu_items)).contains_exactly(["ROKE", "CROM"])


func test_one_powered_gate_on_its_own_has_nowhere_to_go() -> void:
	var here := _power(_gate("Veld", 253125.0))
	var terminal := _terminal()
	terminal.open(here)
	await _open_transit(terminal)
	assert_array(_labels(terminal._menu_items)).contains_exactly(["NO LINKED GATES"])
	assert_bool(terminal._menu_items[0]["enabled"]).is_false()


func test_a_dormant_gates_hub_offers_neither_transit_nor_fuel() -> void:
	var terminal := _terminal()
	terminal.open(_gate("Veld", 253125.0))
	assert_array(_labels(terminal._menu_items)).contains_exactly(["POWER GATE", "REST", "DEPART"])


func test_a_powered_gates_hub_offers_transit_but_no_fuel() -> void:
	var terminal := _terminal()
	terminal.open(_power(_gate("Veld", 253125.0)))
	assert_array(_labels(terminal._menu_items)).contains_exactly(["TRANSIT", "REST", "DEPART"])


func test_transit_lands_the_ship_docked_at_the_destination() -> void:
	var here := _power(_gate("Veld", 253125.0))
	var there := _power(_gate("Crom", 168750.0))
	there.global_position = Vector2(-40000, 12000)
	var ship := _ship()
	_dock_at(ship, here)

	GateTransit.arrive(ship, there)

	assert_str(ship.state_machine.get_current_state_name()).is_equal("GateDockedState")
	var state := ship.state_machine.current_state as GateDockedState
	assert_object(state.locked_dockable).is_same(there)
	assert_vector(ship.global_position).is_equal_approx(there.get_dock_position(), Vector2.ONE * 0.01)


func test_transit_costs_no_fuel_cell_or_stores() -> void:
	var here := _power(_gate("Veld", 253125.0))
	var there := _power(_gate("Crom", 168750.0))
	var ship := _ship()
	_dock_at(ship, here)
	ship.drive.fuel = 42.0
	_gs.cell.set_left(555.0)
	_gs.stores = 1234

	GateTransit.arrive(ship, there)

	assert_float(ship.drive.fuel).is_equal(42.0)
	assert_float(_gs.cell.left).is_equal(555.0)
	assert_int(_gs.stores).is_equal(1234)


func test_arriving_never_powers_anything_down_or_up() -> void:
	var here := _power(_gate("Veld", 253125.0))
	var there := _power(_gate("Crom", 168750.0))
	var ship := _ship()
	_dock_at(ship, here)
	GateTransit.arrive(ship, there)
	assert_int(_gs.titan_influence()).is_equal(2)
	assert_bool(here.is_powered()).is_true()
	assert_bool(there.is_powered()).is_true()
