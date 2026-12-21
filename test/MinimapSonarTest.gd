extends GdUnitTestSuite


func test_the_beam_goes_round_once_a_period() -> void:
	assert_float(Minimap.beam_angle(0.0)).is_equal_approx(0.0, 0.0001)
	assert_float(Minimap.beam_angle(Minimap.SWEEP_PERIOD * 0.25)).is_equal_approx(PI / 2.0, 0.0001)
	assert_float(Minimap.beam_angle(Minimap.SWEEP_PERIOD)).is_equal_approx(0.0, 0.0001)


func test_a_bearing_is_crossed_only_by_the_frame_that_sweeps_it() -> void:
	assert_bool(Minimap.beam_crossed(0.10, 0.20, 0.15)).is_true()
	assert_bool(Minimap.beam_crossed(0.10, 0.20, 0.25)).is_false()
	assert_bool(Minimap.beam_crossed(0.10, 0.20, 0.05)).is_false()
	assert_bool(Minimap.beam_crossed(TAU - 0.05, 0.05, 0.0)).is_true()


func test_an_echo_fades_to_the_floor_and_stays_there() -> void:
	assert_float(Minimap.glow(0.0)).is_equal_approx(1.0, 0.0001)
	assert_float(Minimap.glow(Minimap.AFTERGLOW * 0.5)).is_between(Minimap.AFTERGLOW_FLOOR, 1.0)
	assert_float(Minimap.glow(Minimap.AFTERGLOW)).is_equal_approx(Minimap.AFTERGLOW_FLOOR, 0.0001)
	assert_float(Minimap.glow(Minimap.AFTERGLOW * 3.0)).is_equal_approx(Minimap.AFTERGLOW_FLOOR, 0.0001)


class Sized extends MinimapTarget:
	var r := 0.0
	var body := false
	func _init(radius: float, is_a_body := false) -> void:
		r = radius
		body = is_a_body
	func echo_world_radius() -> float:
		return r
	func is_body() -> bool:
		return body


func test_echoes_are_to_scale_down_to_the_minimum() -> void:
	var map: Minimap = auto_free(Minimap.new())
	map.world_range = 10000.0
	assert_float(map.echo_radius(Sized.new(25.0))).is_equal(Minimap.ECHO_MIN_PX)
	assert_float(map.echo_radius(Sized.new(90.0))).is_equal(Minimap.ECHO_MIN_PX)
	var station := map.echo_radius(Sized.new(450.0))
	assert_float(station).is_greater(Minimap.ECHO_MIN_PX)
	var planet := map.echo_radius(Sized.new(1600.0, true))
	assert_float(planet).override_failure_message("planets are the biggest thing on the scope").is_greater(station * 3.0)


class Hidden extends MinimapTarget:
	var shown := false
	func is_minimap_visible() -> bool:
		return shown


class Layered extends MinimapTarget:
	var far := true
	func is_minimap_visible() -> bool:
		return not far
	func hidden_by_layer() -> bool:
		return far


func test_something_there_from_the_start_is_not_a_discovery() -> void:
	var map: Minimap = auto_free(Minimap.new())
	var planet := Sized.new(1600.0, true)
	map.register_target(planet)
	map.note_discoveries()
	assert_bool(map.is_undiscovered(planet)).is_false()


func test_something_that_turns_up_later_is_a_discovery() -> void:
	var map: Minimap = auto_free(Minimap.new())
	var scrap := Hidden.new()
	map.register_target(scrap)
	map.note_discoveries()
	assert_bool(map.is_undiscovered(scrap)).override_failure_message("hidden: nothing to discover yet").is_false()
	scrap.shown = true
	map.note_discoveries()
	assert_bool(map.is_undiscovered(scrap)).override_failure_message("revealed: its first echo will ping").is_true()


func test_scrap_that_comes_into_reach_on_sinking_into_orbit_is_not_a_discovery() -> void:
	var map: Minimap = auto_free(Minimap.new())
	var scrap := Layered.new()
	map.register_target(scrap)
	map.note_discoveries()
	scrap.far = false
	map.note_discoveries()
	assert_bool(map.is_undiscovered(scrap)).override_failure_message("in orbit: a plain echo, no rings").is_false()


func test_home_is_the_one_diamond() -> void:
	assert_bool(MinimapTarget.new().echo_is_diamond()).is_false()
	var station: SpaceStation = auto_free(load("res://entities/structures/SpaceStation.tscn").instantiate())
	assert_bool(SpaceStationMinimapTarget.new(station).echo_is_diamond()).is_true()


func test_planets_stations_and_gates_are_charted_not_swept() -> void:
	assert_bool(MinimapTarget.new().is_charted()).is_false()
	assert_bool(PlanetMinimapTarget.new(null).is_charted()).is_true()
	assert_bool(SpaceStationMinimapTarget.new(null).is_charted()).is_true()
	assert_bool(GateMinimapTarget.new(null).is_charted()).is_true()
	assert_bool(ResourceMinimapTarget.new(null).is_charted()).is_false()
	assert_bool(DebrisMinimapTarget.new(null).is_charted()).is_false()


func test_a_planet_returns_from_the_face_toward_the_ship() -> void:
	var map: Minimap = auto_free(Minimap.new())
	map.ship = auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	map.ship.position = Vector2.ZERO
	var center := Vector2(80, 80)
	var world := Vector2(40.0 / map.display_radius * map.world_range, 0.0)
	var at: Vector2 = map._body_return_point(center, world, 10.0, 0.0)
	assert_vector(at).is_equal_approx(center + Vector2(30, 0), Vector2(0.01, 0.01))
	assert_object(map._body_return_point(center, world * 10.0, 10.0, 0.0)).is_null()


func test_a_station_charts_as_a_merged_outline() -> void:
	var station: SpaceStation = auto_free(load("res://entities/structures/SpaceStation.tscn").instantiate())
	add_child(station)
	var outline := SpaceStationMinimapTarget.new(station).chart_outline()
	assert_int(outline.size()).is_equal(1)
	for contour in outline:
		assert_int(contour.size()).is_greater_equal(3)
	var to_station := station.global_transform.affine_inverse()
	var bounds := Rect2(to_station * outline[0][0], Vector2.ZERO)
	for p in outline[0]:
		bounds = bounds.expand(to_station * p)
	assert_float(bounds.position.y).is_equal_approx(-290.0, 0.5)
	assert_float(bounds.position.x).is_equal_approx(-953.0, 0.5)
	assert_float(bounds.end.x).is_equal_approx(805.0, 0.5)
	Freight.clear_all(get_tree())


func test_a_station_charts_the_same_whether_its_wing_hangs_or_not() -> void:
	var station: SpaceStation = auto_free(load("res://entities/structures/SpaceStation.tscn").instantiate())
	add_child(station)
	var nudge := station.get_node("ArrayNudge") as ArrayNudge
	nudge._show_seated(false)
	var hanging := SpaceStationMinimapTarget.new(station).chart_outline()
	nudge._show_seated(true)
	var seated := SpaceStationMinimapTarget.new(station).chart_outline()
	assert_float(absf(nudge.off_true())).is_less(0.001)
	assert_int(hanging.size()).is_equal(seated.size())
	for i in seated.size():
		assert_array(hanging[i]).is_equal(seated[i])
	Freight.clear_all(get_tree())


func test_an_echo_out_of_range_is_not_on_the_scope() -> void:
	var map: Minimap = auto_free(Minimap.new())
	map.ship = auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	map.ship.position = Vector2.ZERO
	var center := Vector2(80, 80)
	var inside := Vector2(map.world_range * 0.5, 0.0)
	var outside := Vector2(map.world_range * 3.0, 0.0)
	assert_object(map._to_minimap(center, inside, 0.0, false)).is_not_null()
	assert_object(map._to_minimap(center, outside, 0.0, false)) \
		.override_failure_message("out of range is off the scope, not on the rim").is_null()
	assert_bool(MinimapTarget.new().has_method("pins_to_edge")).is_false()


func test_a_dead_sweep_adds_nothing_until_the_power_is_back() -> void:
	var map: Minimap = auto_free(Minimap.new())
	map.size = Vector2(160, 160)
	add_child(map)
	map.set_process(false)
	map.ship = auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	var target := Blip.new()
	map.register_target(target)
	map.set_sweeping(false)
	map._last_beam = fposmod(Minimap.beam_angle(Minimap.now()) - PI * 0.9, TAU)
	target.at = Vector2.from_angle(map._last_beam + PI * 0.45) * map.world_range * 0.5
	map._sweep()
	assert_array(map.echoes()).is_empty()
	map.set_sweeping(true)
	map._last_beam = fposmod(Minimap.beam_angle(Minimap.now()) - PI * 0.9, TAU)
	map._sweep()
	assert_int(map.echoes().size()).is_equal(1)


class Blip extends MinimapTarget:
	var at := Vector2.ZERO

	func get_minimap_position() -> Vector2:
		return at

	func is_minimap_visible() -> bool:
		return true
