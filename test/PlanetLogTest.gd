extends GdUnitTestSuite

## Visited: a Body whose inner orbit the ship has entered earns its Record in the Log.
## Covers the marking reach, the moon and sun keys, and the save round trip.

const SAVE_FILE := "user://visit_test_save.cfg"

var _gs: GameState


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


func after_test() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


func _planet(pos: Vector2, radius := 100.0, type := Planet.PlanetType.ROCKY, body_name := "") -> Planet:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.radius = radius
	planet.planet_type = type
	if body_name != "":
		planet.name = body_name
		planet.planet_name = body_name
	add_child(planet)
	planet.global_position = pos
	return planet


## A moon is a Planet parented to a Planet, which is what makes its key "Parent/Name".
func _moon(parent: Planet, offset: Vector2, radius := 50.0, body_name := "") -> Planet:
	var moon := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	moon.radius = radius
	moon.planet_type = Planet.PlanetType.BARREN
	moon.enable_orbiting = false
	if body_name != "":
		moon.name = body_name
		moon.planet_name = body_name
	parent.add_child(moon)
	moon.global_position = parent.global_position + offset
	return moon


func _planet_log() -> PlanetLog:
	var planet_log := auto_free(PlanetLog.new()) as PlanetLog
	add_child(planet_log)
	return planet_log


# --- Marking -----------------------------------------------------------------

## Inner orbit is the whole of the reach: the same distance the scanner needs.
func test_a_body_is_visited_at_inner_orbit_and_no_further_out() -> void:
	var planet := _planet(Vector2.ZERO, 100.0, Planet.PlanetType.ROCKY, "Crom")
	var planet_log := _planet_log()
	var inner := planet.scan_radius()
	assert_object(planet_log.mark_at(Vector2(inner + 1.0, 0))).is_null()
	assert_object(planet_log.mark_at(Vector2(planet.field_radius() - 1.0, 0))).is_null()
	assert_bool(_gs.progress.holds(Progress.VISITED_BODIES, "Crom")).is_false()
	assert_object(planet_log.mark_at(Vector2(inner - 1.0, 0))).is_same(planet)
	assert_bool(_gs.progress.holds(Progress.VISITED_BODIES, "Crom")).is_true()
	assert_bool(planet.is_visited()).is_true()


## The Record is earned once; flying back through does not earn it again.
func test_a_record_is_earned_once() -> void:
	var planet := _planet(Vector2.ZERO, 100.0, Planet.PlanetType.ROCKY, "Crom")
	var planet_log := _planet_log()
	var inside := Vector2(planet.scan_radius() - 1.0, 0)
	assert_object(planet_log.mark_at(inside)).is_same(planet)
	assert_object(planet_log.mark_at(inside)).is_null()
	assert_int(_gs.progress.count(Progress.VISITED_BODIES)).is_equal(1)


## Visiting works from the first minute and surveys nothing.
func test_visiting_does_not_survey() -> void:
	var planet := _planet(Vector2.ZERO, 100.0, Planet.PlanetType.ROCKY, "Crom")
	var planet_log := _planet_log()
	assert_object(planet_log.mark_at(Vector2(planet.scan_radius() - 1.0, 0))).is_same(planet)
	assert_bool(_gs.progress.holds(Progress.VISITED_BODIES, "Crom")).is_true()
	assert_bool(_gs.is_planet_scanned("Crom")).is_false()


## The sun and a moon are Bodies like any planet, and a moon's key is "Parent/Name".
func test_the_sun_and_a_moon_earn_records_by_the_same_rule() -> void:
	var sun := _planet(Vector2.ZERO, 5000.0, Planet.PlanetType.SUN, "Sun")
	var veld := _planet(Vector2(100000, 0), 400.0, Planet.PlanetType.ROCKY, "Veld")
	var rook := _moon(veld, Vector2(2000, 0), 50.0, "Rook")
	var planet_log := _planet_log()
	assert_object(planet_log.mark_at(Vector2(sun.scan_radius() - 1.0, 0))).is_same(sun)
	assert_object(planet_log.mark_at(rook.global_position)).is_same(rook)
	assert_bool(_gs.progress.holds(Progress.VISITED_BODIES, "Sun")).is_true()
	assert_bool(_gs.progress.holds(Progress.VISITED_BODIES, "Veld/Rook")).is_true()
	assert_str(rook.save_key()).is_equal("Veld/Rook")
	assert_bool(_gs.progress.holds(Progress.VISITED_BODIES, "Veld")).is_false()


## A moon wins inside its parent's field: the deepest Body takes the Record.
func test_the_deepest_body_earns_the_record() -> void:
	var veld := _planet(Vector2.ZERO, 400.0, Planet.PlanetType.ROCKY, "Veld")
	var rook := _moon(veld, Vector2(300, 0), 50.0, "Rook")
	var planet_log := _planet_log()
	assert_object(planet_log.mark_at(rook.global_position)).is_same(rook)


# --- Save --------------------------------------------------------------------

## A continue brings every Visited Body back, in visit order.
func test_visited_bodies_come_back_on_a_continue_in_visit_order() -> void:
	var sun := _planet(Vector2.ZERO, 5000.0, Planet.PlanetType.SUN, "Sun")
	var crom := _planet(Vector2(100000, 0), 100.0, Planet.PlanetType.ROCKY, "Crom")
	var planet_log := _planet_log()
	planet_log.mark_at(crom.global_position)
	planet_log.mark_at(Vector2(sun.scan_radius() - 1.0, 0))
	_gs.progress = _gs.progress.resumed()
	assert_array(Array(_gs.progress.list(Progress.VISITED_BODIES))).is_equal(["Crom", "Sun"])


## Reaching a Body in open flight writes it into the save straight away, where saves
## before the ledger kept it - there is no dock to hang a full save off.
func test_a_visit_is_written_into_the_save_file_on_the_spot() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 12)
	cfg.set_value("visited", "planets", PackedStringArray(["Veld/Rook"]))
	cfg.save(SAVE_FILE)
	_gs.progress = Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	var planet := _planet(Vector2.ZERO, 100.0, Planet.PlanetType.ROCKY, "Crom")
	_planet_log().mark_at(Vector2(planet.scan_radius() - 1.0, 0))
	cfg.load(SAVE_FILE)
	assert_array(Array(cfg.get_value("visited", "planets"))).is_equal(["Veld/Rook", "Crom"])
	assert_int(cfg.get_value("stats", "stores")).is_equal(12)


func test_a_new_game_forgets_every_visit() -> void:
	_gs.progress.mark(Progress.VISITED_BODIES, "Veld/Rook")
	_gs.reset_all_state()
	assert_bool(_gs.progress.holds(Progress.VISITED_BODIES, "Veld/Rook")).is_false()
