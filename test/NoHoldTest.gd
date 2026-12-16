extends GdUnitTestSuite

## There is no hold (#256): a new game starts with a dry tank, and scrap, derelicts and
## containers offer a cut all the same, since the cut fells a block to tow home. A planet's
## seam is somewhere to set down, never something to mine.

var _gs: GameState


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	add_child(_gs)


func _ship() -> Ship:
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(ship)
	# These tests put the scrap in range by hand; the cone would disown it
	ship.get_node("HarvestCone").free()
	return ship


func test_a_new_ship_has_a_full_boost() -> void:
	var ship := _ship()
	ship.reset_to_initial_state()
	assert_float(ship.drive.fuel).is_equal(ship.drive.max_fuel)


## Puts `ship` in range of `node`, found by a Sweep unless `found` is false, and runs one
## in-range tick. Returns whether it offered to harvest.
func _offers_harvest(node: ScrapNode, ship: Ship, found := true) -> bool:
	node.amount = 1
	if found:
		node.reveal(false)
	node._ship_in_range = ship
	node._state_machine.change_state("ScrapInRangeState")
	var offered := [false]
	node.can_harvest_changed.connect(func(can: bool) -> void: offered[0] = can)
	node._state_machine.current_state.process(0.0)
	return offered[0]


func _scrap_node(scene: String) -> ScrapNode:
	var node := auto_free(load("res://entities/resources/%s.tscn" % scene).instantiate()) as ScrapNode
	add_child(node)
	await get_tree().process_frame
	return node


func test_scrap_offers_a_cut_with_nothing_fitted() -> void:
	var ship := _ship()
	var scrap := await _scrap_node("Scrap1")
	assert_bool(_offers_harvest(scrap, ship)).is_true()
	scrap._state_machine.change_state("ScrapIdleState")


func test_scrap_no_sweep_has_found_offers_a_cut_and_the_torch_lights_it_up() -> void:
	var ship := _ship()
	var scrap := await _scrap_node("Scrap1")
	assert_bool(scrap.revealed).is_false()
	assert_bool(_offers_harvest(scrap, ship, false)).is_true()
	assert_bool(scrap.revealed).override_failure_message("only in range: still dark").is_false()
	scrap._state_machine.change_state("ScrapHarvestingState")
	assert_bool(scrap.revealed).is_true()
	assert_that(scrap._shape_instance.modulate).is_equal(Color.WHITE)
	scrap._state_machine.change_state("ScrapIdleState")


func test_a_container_offers_a_cut_with_nothing_fitted() -> void:
	var ship := _ship()
	var box := await _scrap_node("Container")
	assert_bool(_offers_harvest(box, ship)).is_true()
	box._state_machine.change_state("ScrapIdleState")


func test_a_derelict_offers_a_cut_with_nothing_fitted() -> void:
	var ship := _ship()
	var wreck := DerelictShip.spawn(self, ship.ship_polygon, [] as Array[String], Vector2(200, 0),
		Vector2.ZERO, 0.0, 0.0, DerelictShip.HITS)
	auto_free(wreck)
	await get_tree().process_frame
	assert_bool(_offers_harvest(wreck, ship)).is_true()
	wreck._state_machine.change_state("ScrapIdleState")


func test_landing_on_a_seam_offers_no_mining() -> void:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.radius = 400.0
	planet.enable_orbiting = false
	add_child(planet)
	var ore: OreDeposit = planet.get_ore_deposits()[0]
	_gs.mark_planet_scanned(planet.save_key())
	ore.refresh()
	var ship := _ship()
	ship.global_position = ore.global_position + ore.normal() * 20.0
	ship.set_meta("pending_ore", ore)
	ship.state_machine.change_state("PlanetLandedState")
	assert_str(ship.state_machine.get_current_state_name()).is_equal("PlanetLandedState")
	# `action` held on the ground works nothing
	Input.action_press("action")
	for i in 5:
		ship.state_machine.current_state.physics_process(1.0 / 60.0)
	Input.action_release("action")
	assert_bool(ore.is_harvesting()).is_false()
	assert_object(ore.timing).is_null()
