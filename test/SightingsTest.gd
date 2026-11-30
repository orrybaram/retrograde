extends GdUnitTestSuite

## Sightings: the chart fills in by sight. A body goes on it the first frame any of its
## disc is in the game camera's view.

const VIEW := Rect2(0, 0, 1000, 600)

var _gs: GameState


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


func _planet(planet_name: String, at: Vector2, radius: float) -> Planet:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.name = planet_name
	planet.radius = radius
	planet.enable_orbiting = false
	add_child(planet)
	planet.global_position = at
	for grown in planet.get_ore_deposits():
		grown.free()
	return planet


# --- disc_in_rect ------------------------------------------------------------

func test_a_disc_inside_the_view_is_seen() -> void:
	assert_bool(Sightings.disc_in_rect(Vector2(500, 300), 10.0, VIEW)).is_true()


## Only an edge of it need show: a planet far bigger than the screen, centred off it, is seen.
func test_a_disc_reaching_into_the_view_is_seen() -> void:
	assert_bool(Sightings.disc_in_rect(Vector2(-50, 300), 60.0, VIEW)).is_true()
	assert_bool(Sightings.disc_in_rect(Vector2(500, -5000), 5100.0, VIEW)).is_true()


func test_a_disc_clear_of_the_view_is_not_seen() -> void:
	assert_bool(Sightings.disc_in_rect(Vector2(-50, 300), 40.0, VIEW)).is_false()
	assert_bool(Sightings.disc_in_rect(Vector2(2000, 300), 500.0, VIEW)).is_false()


## Off a corner, the corner is the nearest point: inside its bounding box is not enough.
func test_a_disc_near_a_corner_has_to_reach_the_corner() -> void:
	assert_bool(Sightings.disc_in_rect(Vector2(-30, -30), 40.0, VIEW)).is_false()
	assert_bool(Sightings.disc_in_rect(Vector2(-30, -30), 45.0, VIEW)).is_true()


func test_a_disc_around_the_whole_view_is_seen() -> void:
	assert_bool(Sightings.disc_in_rect(Vector2(500, 300), 100000.0, VIEW)).is_true()


# --- Watching ----------------------------------------------------------------

## What is on screen is sighted, for good; what is off it stays black.
func test_a_frame_sights_what_the_camera_shows() -> void:
	var sightings := auto_free(Sightings.new()) as Sightings
	add_child(sightings)
	sightings.set_process(false)
	var view := sightings.visible_world_rect()
	var near := _planet("Near", view.get_center(), 50.0)
	var far := _planet("Far", view.get_center() + Vector2(1_000_000, 0), 50.0)

	sightings._process(0.0)
	assert_bool(_gs.progress.holds(Progress.SIGHTED_BODIES, near.save_key())).is_true()
	assert_bool(_gs.progress.holds(Progress.SIGHTED_BODIES, far.save_key())).is_false()
	assert_bool(SystemMap.is_charted(near, _gs)).is_true()
	# Inside the system, the Void stays off the chart
	assert_bool(_gs.progress.flagged(Progress.VOID_CHARTED)).is_false()


class _Main extends Node:
	var playing := false
	func is_playing() -> bool:
		return playing

## While a launch brings the clone up, the camera still sits where the scene left it (on the
## Sun): nothing is sighted until Main is PLAYING.
func test_nothing_is_sighted_until_the_clone_is_live() -> void:
	var main := auto_free(_Main.new()) as _Main
	main.add_to_group("main")
	add_child(main)
	var sightings := auto_free(Sightings.new()) as Sightings
	add_child(sightings)
	sightings.set_process(false)
	var near := _planet("Near", sightings.visible_world_rect().get_center(), 50.0)

	sightings._process(0.0)
	assert_bool(_gs.progress.holds(Progress.SIGHTED_BODIES, near.save_key())).override_failure_message("not live yet").is_false()
	main.playing = true
	sightings._process(0.0)
	assert_bool(_gs.progress.holds(Progress.SIGHTED_BODIES, near.save_key())).is_true()


class _Host extends Node:
	var inside := false
	func is_inside() -> bool:
		return inside

## Aboard a derelict the camera rides the drone through an interior laid over the world's
## origin, where the Sun is: nothing out there is sighted until the drone is back out.
func test_nothing_is_sighted_while_aboard_a_derelict() -> void:
	var host := auto_free(_Host.new()) as _Host
	host.inside = true
	host.add_to_group(&"interior_host")
	add_child(host)
	var sightings := auto_free(Sightings.new()) as Sightings
	add_child(sightings)
	sightings.set_process(false)
	var near := _planet("Near", sightings.visible_world_rect().get_center(), 50.0)

	sightings._process(0.0)
	assert_bool(_gs.progress.holds(Progress.SIGHTED_BODIES, near.save_key())).override_failure_message("seen from aboard").is_false()
	host.inside = false
	sightings._process(0.0)
	assert_bool(_gs.progress.holds(Progress.SIGHTED_BODIES, near.save_key())).is_true()
