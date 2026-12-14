extends GdUnitTestSuite

## The star chart: which regions it is allowed to draw at all, and the geometry helpers
## behind the drawing — what of a line or a ring actually crosses the view, so nothing
## is generated for the rest of it.

const CHART := Rect2(0, 0, 100, 100)

var _gs: GameState


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


func _planet(planet_name: String, parent: Node = null) -> Planet:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.name = planet_name
	planet.radius = 400.0
	planet.enable_orbiting = false
	if parent:
		parent.add_child(planet)
	else:
		planet.planet_type = Planet.PlanetType.SUN
		add_child(planet)
	for grown in planet.get_ore_deposits():
		grown.free()
	return planet

func test_segment_wholly_inside_is_untouched() -> void:
	var clipped := SystemMap._clip_segment(Vector2(10, 10), Vector2(90, 90), CHART)
	assert_int(clipped.size()).is_equal(2)
	assert_vector(clipped[0]).is_equal(Vector2(10, 10))
	assert_vector(clipped[1]).is_equal(Vector2(90, 90))

## The nav leg to a target off the chart still has to be drawn, cut at the edge.
func test_segment_running_off_the_chart_is_cut_at_the_edge() -> void:
	var clipped := SystemMap._clip_segment(Vector2(50, 50), Vector2(50, 9000), CHART)
	assert_int(clipped.size()).is_equal(2)
	assert_vector(clipped[0]).is_equal(Vector2(50, 50))
	assert_vector(clipped[1]).is_equal(Vector2(50, 100))

## Zoomed right in, both the ship and its target can be off chart with the leg
## crossing it: the visible stretch is what gets dashed.
func test_segment_crossing_with_both_ends_outside() -> void:
	var clipped := SystemMap._clip_segment(Vector2(-500, 50), Vector2(500, 50), CHART)
	assert_int(clipped.size()).is_equal(2)
	assert_vector(clipped[0]).is_equal(Vector2(0, 50))
	assert_vector(clipped[1]).is_equal(Vector2(100, 50))

func test_segment_missing_the_chart_is_dropped() -> void:
	assert_int(SystemMap._clip_segment(Vector2(-50, -50), Vector2(-10, 200), CHART).size()).is_equal(0)
	assert_int(SystemMap._clip_segment(Vector2(200, 10), Vector2(200, 90), CHART).size()).is_equal(0)

func test_zero_length_segment_inside_and_outside() -> void:
	assert_int(SystemMap._clip_segment(Vector2(50, 50), Vector2(50, 50), CHART).size()).is_equal(2)
	assert_int(SystemMap._clip_segment(Vector2(-5, 50), Vector2(-5, 50), CHART).size()).is_equal(0)

func test_arrival_radius_clears_a_planet_bulk() -> void:
	var planet: Planet = auto_free(Planet.new())
	planet.radius = 600.0
	assert_float(SystemMap._arrival_radius(planet)).is_equal(900.0)
	# Small bodies and stations keep the same short hop home base uses.
	planet.radius = 20.0
	assert_float(SystemMap._arrival_radius(planet)).is_equal(200.0)
	assert_float(SystemMap._arrival_radius(auto_free(Node2D.new()))).is_equal(200.0)


# --- Charted regions ---------------------------------------------------------

## The chart opens black: home included, nothing is on it until it has been seen.
func test_a_new_chart_holds_nothing() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var rook := _planet("Rook", veld)
	var home := _planet("TERRA-0", sun)

	assert_bool(SystemMap.is_charted(home, _gs)).is_false()
	assert_bool(SystemMap.is_charted(rook, _gs)).is_false()
	assert_bool(SystemMap.is_charted(veld, _gs)).is_false()
	assert_bool(SystemMap.is_charted(sun, _gs)).is_false()


## Seeing a body puts it on the chart, and only it: a sighted moon brings neither its
## planet nor the rest of the region.
func test_a_sighted_body_is_charted_alone() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var rook := _planet("Rook", veld)

	_gs.progress.mark(Progress.SIGHTED_BODIES, rook.save_key())
	assert_bool(SystemMap.is_charted(rook, _gs)).is_true()
	assert_bool(SystemMap.is_charted(veld, _gs)).is_false()
	# Later, Veld comes into view too
	_gs.progress.mark(Progress.SIGHTED_BODIES, veld.save_key())
	assert_bool(SystemMap.is_charted(veld, _gs)).is_true()


## A body is on the chart if it has been sighted or its region's Gate is powered: either
## is enough, and the Gate still brings bodies never seen.
func test_charted_is_sighted_or_gate_powered() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var rook := _planet("Rook", veld)
	var crom := _planet("Crom", sun)

	_gs.progress.mark(Progress.SIGHTED_BODIES, crom.save_key())
	_gs.progress.mark(Progress.POWERED_GATES, veld.save_key())
	assert_bool(SystemMap.is_charted(crom, _gs)).is_true()
	assert_bool(_gs.progress.holds(Progress.SIGHTED_BODIES, rook.save_key())).is_false()
	assert_bool(SystemMap.is_charted(rook, _gs)).is_true()
	assert_bool(SystemMap.is_charted(veld, _gs)).is_true()
	assert_bool(SystemMap.is_charted(sun, _gs)).is_false()


## Powering one planet's Gate charts the whole region: the planet and its moons.
func test_powering_a_gate_charts_the_planet_and_its_moons() -> void:
	var sun := _planet("Sun")
	var crom := _planet("Crom", sun)
	var dross := _planet("Dross", crom)
	var veld := _planet("Veld", sun)

	_gs.progress.mark(Progress.POWERED_GATES, crom.save_key())

	assert_bool(SystemMap.is_charted(crom, _gs)).is_true()
	assert_bool(SystemMap.is_charted(dross, _gs)).is_true()
	# A neighbour with a dormant Gate stays off the chart.
	assert_bool(SystemMap.is_charted(veld, _gs)).is_false()


## A moon is charted by its planet's Gate, never by one of its own.
func test_a_moon_belongs_to_its_planets_region() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var rook := _planet("Rook", veld)

	assert_object(rook.chart_region()).is_same(veld)
	assert_object(veld.chart_region()).is_same(veld)
	assert_object(sun.chart_region()).is_same(sun)


## The sun holds the Core, whose Gate is the last thing to take power, so the middle of
## the chart stays empty however many Modules are online.
func test_the_sun_waits_for_its_own_gate() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	_gs.progress.mark(Progress.POWERED_GATES, veld.save_key())

	assert_bool(SystemMap.is_charted(veld, _gs)).is_true()
	assert_bool(SystemMap.is_charted(sun, _gs)).is_false()
	_gs.progress.mark(Progress.POWERED_GATES, sun.save_key())
	assert_bool(SystemMap.is_charted(sun, _gs)).is_true()


# --- Reveal ------------------------------------------------------------------

## A charted region draws itself in a piece at a time rather than switching on.
func test_a_region_arrives_piece_by_piece() -> void:
	assert_float(SystemMap._reveal_stage(0.0, SystemMap.Reveal.PLANET)).is_equal(0.0)
	# The planet is already on its way in before the Gate glyph has started.
	assert_bool(SystemMap._reveal_stage(SystemMap.REVEAL_STAGGER, SystemMap.Reveal.PLANET) > 0.0).is_true()
	assert_float(SystemMap._reveal_stage(SystemMap.REVEAL_STAGGER, SystemMap.Reveal.GATE)).is_equal(0.0)
	# By the end of the span every piece is fully drawn.
	assert_float(SystemMap._reveal_stage(SystemMap.REVEAL_SPAN, SystemMap.Reveal.GATE)).is_equal(1.0)
	assert_float(SystemMap._reveal_stage(SystemMap.REVEAL_SPAN, SystemMap.Reveal.PLANET)).is_equal(1.0)


## A body sighted since the chart was last open draws itself in on the next opening; one
## already sighted when the world loaded is simply there.
func test_a_newly_sighted_body_is_revealed() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var crom := _planet("Crom", sun)
	var map := auto_free(SystemMap.new()) as SystemMap
	add_child(map)
	_gs.progress.mark(Progress.SIGHTED_BODIES, veld.save_key())
	map._prime_charted()

	_gs.progress.mark(Progress.SIGHTED_BODIES, crom.save_key())
	map._refresh_charted()
	assert_bool(map._reveals.has(SystemMap._body_key(crom))).is_true()
	assert_bool(map._reveals.has(SystemMap._body_key(veld))).is_false()


## A moon already on the chart stays put when its planet is sighted: only the planet
## draws itself in.
func test_sighting_a_planet_does_not_replay_its_charted_moon() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var rook := _planet("Rook", veld)
	var map := auto_free(SystemMap.new()) as SystemMap
	add_child(map)
	_gs.progress.mark(Progress.SIGHTED_BODIES, rook.save_key())
	map._prime_charted()

	_gs.progress.mark(Progress.SIGHTED_BODIES, veld.save_key())
	map._refresh_charted()
	assert_float(map._body_reveal(rook, SystemMap.Reveal.MOON)).is_equal(1.0)
	assert_float(map._body_reveal(veld, SystemMap.Reveal.PLANET)).is_less(1.0)


## A moon's orbit waits for its planet: a sighted moon round a planet nobody has seen
## would draw the planet's position in on the chart before the ship found it.
func test_a_moons_orbit_waits_for_its_planet() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var rook := _planet("Rook", veld)
	_gs.progress.mark(Progress.SIGHTED_BODIES, rook.save_key())
	assert_bool(SystemMap.is_charted(rook, _gs)).is_true()
	assert_bool(SystemMap.is_orbit_charted(rook, sun, _gs)).is_false()

	_gs.progress.mark(Progress.SIGHTED_BODIES, veld.save_key())
	assert_bool(SystemMap.is_orbit_charted(rook, sun, _gs)).is_true()


## Powering a planet's Gate charts it, so its moons' orbits come with it.
func test_a_powered_gate_charts_its_moons_orbits() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var rook := _planet("Rook", veld)
	_gs.progress.mark(Progress.POWERED_GATES, veld.save_key())
	assert_bool(SystemMap.is_orbit_charted(rook, sun, _gs)).is_true()


## A planet's own orbit round the Sun still comes with the planet: the Sun is no secret.
func test_a_planets_orbit_comes_with_the_planet() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	assert_bool(SystemMap.is_orbit_charted(veld, sun, _gs)).is_false()
	_gs.progress.mark(Progress.SIGHTED_BODIES, veld.save_key())
	assert_bool(SystemMap.is_orbit_charted(veld, sun, _gs)).is_true()


## A moon sighted before its planet: when the planet is sighted, the moon's orbit draws
## itself in with the planet rather than popping on.
func test_a_moons_orbit_draws_in_with_its_planet() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var rook := _planet("Rook", veld)
	var map := auto_free(SystemMap.new()) as SystemMap
	add_child(map)
	_gs.progress.mark(Progress.SIGHTED_BODIES, rook.save_key())
	map._prime_charted()

	_gs.progress.mark(Progress.SIGHTED_BODIES, veld.save_key())
	map._refresh_charted()
	assert_float(map._moon_orbit_reveal(rook)).is_less(1.0)


## The first opening is fully zoomed in; after that the player's zoom is kept.
func test_the_first_opening_is_fully_zoomed_in() -> void:
	var map := auto_free(SystemMap.new()) as SystemMap
	add_child(map)
	map.open_map()
	assert_float(map.zoom_level).is_equal(map.max_zoom_level)

	map._zoom_to(4.0)
	map.close_map()
	map.open_map()
	assert_float(map.zoom_level).is_equal(4.0)


# --- The sun's grid ----------------------------------------------------------

## Two rings to the scale bar, at every zoom.
func test_two_rings_are_one_scale_bar() -> void:
	for px_per_unit: float in [0.0008, 0.003, 0.016, 0.08]:
		assert_float(SystemMap.ring_gap(px_per_unit) * 2.0).is_equal_approx(SystemMap.scale_step(px_per_unit) * px_per_unit, 0.001)


func test_the_grid_stops_at_the_void() -> void:
	var centre := Vector2(470, 290)
	var lines := SystemMap.sun_grid(centre, Rect2(0, 0, 940, 580), 50.0, 220.0)
	assert_array(lines).is_not_empty()
	for points in lines:
		for p in points:
			assert_float(centre.distance_to(p)).is_less_equal(220.1)


## Zoomed right in, the sun is far off the chart: what is left is a few dozen lines, all of them
## on it, and the spokes still point home.
func test_the_grid_far_from_the_sun_is_only_what_shows() -> void:
	var centre := Vector2(90_000, -40_000)
	var view := Rect2(0, 0, 940, 580)
	var lines := SystemMap.sun_grid(centre, view, 75.0, INF)
	assert_int(lines.size()).is_between(10, 80)
	for points in lines:
		if points.size() == 2:
			assert_float(absf((points[1] - points[0]).angle_to(points[0] - centre))).is_less(0.01)
		else:
			assert_bool(fposmod(points[0].distance_to(centre) + 1.0, 75.0) < 2.0).is_true()


func test_what_the_mark_is_on() -> void:
	var map := auto_free(SystemMap.new()) as SystemMap
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var rook := _planet("Rook", veld)
	map.sun = sun
	assert_str(map.mark_type({"body": sun})).is_equal("STAR")
	assert_str(map.mark_type({"body": veld})).is_equal("WORLD")
	assert_str(map.mark_type({"body": rook})).is_equal("MOON")
	assert_str(map.mark_type({"body": auto_free(SpaceStation.new())})).is_equal("STATION")
	assert_str(map.mark_type({"body": auto_free(Gate.new())})).override_failure_message("nobody knows what a Gate is").is_equal("UNKNOWN")
	assert_str(map.mark_type({"body": null})).is_equal("SIGNAL")


func test_a_name_stays_off_a_rim() -> void:
	var at := Vector2(100, 100)
	assert_bool(SystemMap.crosses_rim(Rect2(160, 90, 40, 20), at, 50.0)).is_false()
	assert_bool(SystemMap.crosses_rim(Rect2(130, 90, 40, 20), at, 50.0)).is_true()
	assert_bool(SystemMap.crosses_rim(Rect2(80, 90, 40, 20), at, 5.0)).is_true()
	assert_bool(SystemMap.crosses_rim(Rect2(80, 90, 40, 20), at, 500.0)).override_failure_message("inside is fine").is_false()
