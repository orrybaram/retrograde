extends GdUnitTestSuite

## A moon's orbit line in the world waits for its planet to be on the chart (sighted, or
## its Gate powered), so the line can't give away a planet the ship hasn't found.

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


func test_a_moons_orbit_is_hidden_until_its_planet_is_sighted() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var rook := _planet("Rook", veld)
	assert_bool(rook.orbit_visual.show_orbit).is_false()

	# Sighting the moon alone is not enough
	_gs.progress.mark(Progress.SIGHTED_BODIES, rook.save_key())
	assert_bool(rook.orbit_visual.show_orbit).is_false()

	# The sighting landing shows it at once
	_gs.progress.mark(Progress.SIGHTED_BODIES, veld.save_key())
	assert_bool(rook.orbit_visual.show_orbit).is_true()


func test_a_powered_gate_shows_its_moons_orbits() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var rook := _planet("Rook", veld)
	_gs.progress.mark(Progress.POWERED_GATES, veld.save_key())
	assert_bool(rook.orbit_visual.show_orbit).is_true()


## A planet round the Sun keeps its orbit line as before.
func test_a_planets_orbit_is_not_gated() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	assert_bool(veld.orbit_visual.show_orbit).is_true()


## A save loaded (or a ledger cleared by the dev panel) is read again on refresh.
func test_a_restored_world_rereads_the_ledger() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var rook := _planet("Rook", veld)
	_gs.progress.mark(Progress.SIGHTED_BODIES, veld.save_key())
	assert_bool(rook.orbit_visual.show_orbit).is_true()

	_gs.progress.clear(Progress.SIGHTED_BODIES)
	EventBus.planets_restored.emit()
	assert_bool(rook.orbit_visual.show_orbit).is_false()


## The scene's own switch still wins: an orbit turned off stays off.
func test_show_orbit_path_off_stays_off() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var rook := _planet("Rook", veld)
	rook.show_orbit_path = false
	_gs.progress.mark(Progress.SIGHTED_BODIES, veld.save_key())
	assert_bool(rook.orbit_visual.show_orbit).is_false()
