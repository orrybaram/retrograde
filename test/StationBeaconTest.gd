extends GdUnitTestSuite

## SRV-7's running lights (StationLights) and the dock's lamps and glow (SpacePort): no light
## blinks in step with another, and the dock spills red and green only near and undocked.


func test_no_two_beacons_share_a_period_and_all_are_in_range() -> void:
	var count := StationLights.beacon_list().size()
	var seen := {}
	for i in count:
		var p := StationLights.beacon_period(i)
		assert_float(p).is_between(StationLights.BEACON_PERIODS.x, StationLights.BEACON_PERIODS.y)
		seen[snappedf(p, 0.001)] = true
	assert_int(seen.size()).is_equal(count)


func test_the_beacons_never_all_flash_at_once() -> void:
	var count := StationLights.beacon_list().size()
	for step in 1200:
		var on := 0
		for i in count:
			on += 1 if StationLights.beacon_flashing(i, step * 0.1) else 0
		assert_int(on).is_less(count * 2 / 3)


func test_the_docks_lamps_drift_apart() -> void:
	assert_float(SpacePort.lamp_level(0.0, 1.0)).is_equal_approx(1.0, 0.001)
	assert_float(SpacePort.lamp_level(0.5, 1.0)).is_equal_approx(SpacePort.BLINK_DIM, 0.001)
	assert_float(SpacePort.lamp_level(2.0, SpacePort.RIGHT_PERIOD)).is_less(0.95)


func test_the_glow_grows_as_the_ship_nears() -> void:
	assert_float(SpacePort.glow_at(SpacePort.GLOW_FAR + 1.0)).is_equal(0.0)
	assert_float(SpacePort.glow_at(SpacePort.GLOW_NEAR)).is_equal(1.0)
	assert_float(SpacePort.glow_at(350.0)).is_between(0.1, 0.9)


func test_the_glow_shows_undocked_with_the_lamps_lit_only() -> void:
	var port := auto_free(load("res://entities/structures/SpacePort.tscn").instantiate()) as SpacePort
	add_child(port)
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(ship)
	ship.global_position = port.get_dock_position() + Vector2(0, -100)
	assert_float(port.glow_target()).is_equal(1.0)
	port.set_lit(false)
	assert_float(port.glow_target()).is_equal(0.0)
	port.set_lit(true)
	ship.dock_at(port)
	assert_object(ship.docked_port()).is_same(port)
	assert_float(port.glow_target()).is_equal(0.0)
