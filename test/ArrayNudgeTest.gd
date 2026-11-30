extends GdUnitTestSuite

## SR-7's right solar wing: left hanging on its hinge, pushed home by
## the ship's hull - never clamped - and locked with a clunk once it is nearly true.

const SAVE_FILE := "user://array_nudge_test_save.cfg"

var _world: Node2D
var _station: SpaceStation
var _wing: ArrayNudge

func before_test() -> void:
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_station = load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	_world.add_child(_station)
	_wing = _station.get_node("ArrayNudge") as ArrayNudge
	await get_tree().process_frame

func after_test() -> void:
	Freight.clear_all(get_tree())

func test_a_new_game_leaves_it_hanging_off_true() -> void:
	assert_bool(_wing.seated).is_false()
	assert_float(_wing.off_true()).is_equal_approx(ArrayNudge.HANG_ANGLE, 0.001)

func test_it_hangs_off_the_keel_beside_the_missing_wing() -> void:
	var gap := _station.get_node("SolarArrayMount") as Mount
	assert_float(_wing.position.y).is_equal_approx(gap.position.y, 0.5)
	assert_float(_wing.position.x).is_greater(0.0)
	assert_float(gap.position.x).is_less(0.0)

func test_pushing_the_tip_back_turns_it_toward_true() -> void:
	# Hanging clockwise, tip down: pushing up under the tip turns it back
	var off := ArrayNudge.HANG_ANGLE
	var tip := Vector2(140, 0).rotated(off)
	var after := ArrayNudge.push_step(off, Vector2.ZERO, tip, Vector2(0, -80), 0.1)
	assert_float(after).is_less(off)
	assert_float(after).is_greater(0.0)

func test_pushing_it_the_wrong_way_does_nothing() -> void:
	var off := ArrayNudge.HANG_ANGLE
	var tip := Vector2(140, 0).rotated(off)
	assert_float(ArrayNudge.push_step(off, Vector2.ZERO, tip, Vector2(0, 80), 0.1)).is_equal(off)

func test_it_never_turns_past_true_or_faster_than_its_cap() -> void:
	var tip := Vector2(140, 0)
	var fast := ArrayNudge.push_step(0.1, Vector2.ZERO, tip, Vector2(0, -5000), 0.05)
	assert_float(fast).is_equal_approx(0.1 - ArrayNudge.MAX_TURN_SPEED * 0.05, 0.0001)
	assert_float(ArrayNudge.push_step(0.01, Vector2.ZERO, tip, Vector2(0, -5000), 1.0)).is_equal(0.0)

func test_a_push_at_the_hinge_turns_nothing() -> void:
	assert_float(ArrayNudge.push_step(0.3, Vector2.ZERO, Vector2(0.2, 0.2), Vector2(0, -100), 0.1)).is_equal(0.3)

func test_the_ship_presses_on_it_only_up_close() -> void:
	var tip := _wing.to_global(Vector2(140, 0))
	assert_bool(_wing.is_pressing(tip + _wing.global_transform.basis_xform(Vector2(0, 30)))).is_true()
	assert_bool(_wing.is_pressing(tip + _wing.global_transform.basis_xform(Vector2(0, 80)))).is_false()

func test_thrusting_into_it_counts_as_a_push() -> void:
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	ship.global_rotation = -PI / 2.0  # nose up
	ship.want_thrust = true
	var push := ArrayNudge.ship_push(ship, Vector2.ZERO)
	assert_vector(push).is_equal_approx(Vector2(0, -ArrayNudge.THRUST_PUSH), Vector2(0.01, 0.01))
	ship.want_thrust = false
	ship.want_reverse_thrust = true
	assert_float(ArrayNudge.ship_push(ship, Vector2.ZERO).y).is_greater(0.0)

func test_locking_swings_it_true_and_it_stays_seated() -> void:
	var gs := auto_free(GameState.new()) as GameState
	gs.add_to_group("game_state")
	add_child(gs)
	_wing.lock()
	assert_bool(_wing.seated).is_true()
	assert_bool(gs.progress.holds(Progress.SEATED_SECTIONS, Sections.SOLAR_ARRAY_2)).is_true()
	await await_millis(int(ArrayNudge.LOCK_TIME * 1000.0) + 150)
	assert_float(absf(_wing.off_true())).is_less(0.001)
	# Seated walls it off from further pushes
	_wing._physics_process(0.1)
	assert_float(absf(_wing.off_true())).is_less(0.001)

func test_a_seated_save_puts_it_back_true() -> void:
	var gs := auto_free(GameState.new()) as GameState
	gs.add_to_group("game_state")
	add_child(gs)
	gs.progress.mark(Progress.SEATED_SECTIONS, Sections.SOLAR_ARRAY_2)
	_wing.refresh()
	assert_bool(_wing.seated).is_true()
	assert_float(absf(_wing.off_true())).is_less(0.001)
	gs.progress = gs.progress.fresh()  # a new game: nothing seated
	_wing.refresh()
	assert_float(_wing.off_true()).is_equal_approx(ArrayNudge.HANG_ANGLE, 0.001)

func test_it_is_not_freight() -> void:
	assert_bool(_wing.is_in_group("freight")).is_false()
	assert_bool(Sections.exists(Sections.SOLAR_ARRAY_2)).is_false()

## Where it seats (#228): a ring reaching the wing while it hangs shows its seated pose the
## way an empty Mount shows its gap - the found trace round the outline, then a faint fill;
## seated, nothing shows.
func test_it_listens_for_rings_at_the_middle_of_the_wing() -> void:
	assert_bool(_wing.is_in_group("sonar_listeners")).is_true()
	var mid := _wing.to_global(Vector2(75, 0))
	assert_vector(_wing.sonar_point()).is_equal_approx(mid, Vector2(0.5, 0.5))

func test_a_ring_shows_where_it_seats_and_the_ghost_fades() -> void:
	assert_bool(_wing.is_ghost_showing()).is_false()
	_wing.on_sonar_touched(1.0)
	assert_bool(_wing.is_ghost_showing()).is_true()
	var ghost := _wing.ghost
	assert_object(ghost).is_not_null()
	# Drawn at the wing's seated pose, not where it hangs
	assert_float(ghost.rotation).is_equal_approx(_wing.home_transform().get_rotation(), 0.0001)
	assert_vector(ghost.position).is_equal_approx(_wing.home_transform().origin, Vector2(0.01, 0.01))
	assert_int(ghost.sample_count()).is_greater(4)
	assert_int(_wing.ghost_glow.fill_polygons.size()).is_equal(1)
	await await_millis(int((SonarGlow.FOUND_DELAY + SonarGlow.FOUND_LIFE) * 1000.0) + 200)
	assert_bool(_wing.is_ghost_showing()).is_false()

## The same look as an empty Mount: a reactive SonarSurface with a SonarGlow, not a line of its own.
func test_the_ghost_is_lit_like_a_mount() -> void:
	assert_object(_wing.ghost).is_instanceof(SonarSurface)
	assert_bool(_wing.ghost.get_sonar_material().reactive).is_true()
	assert_bool(_wing.ghost.blocks()).is_false()

func test_seated_a_ring_shows_no_ghost() -> void:
	var gs := auto_free(GameState.new()) as GameState
	gs.add_to_group("game_state")
	add_child(gs)
	gs.progress.mark(Progress.SEATED_SECTIONS, Sections.SOLAR_ARRAY_2)
	_wing.refresh()
	_wing.on_sonar_touched(1.0)
	assert_bool(_wing.is_ghost_showing()).is_false()
	assert_bool(_wing.ghost.visible).is_false()

func test_locking_drops_the_ghost_at_once() -> void:
	var gs := auto_free(GameState.new()) as GameState
	gs.add_to_group("game_state")
	add_child(gs)
	_wing.on_sonar_touched(1.0)
	assert_bool(_wing.is_ghost_showing()).is_true()
	_wing.lock()
	assert_bool(_wing.is_ghost_showing()).is_false()

## The real path (#228): a ring sent beside the hanging wing reaches it through
## SonarPulse/SonarRing - not shadowed by the station's own hull, not dropped by realm.
func test_a_real_ring_beside_the_hanging_wing_shows_the_ghost() -> void:
	var pulse: SonarPulse = auto_free(SonarPulse.new())
	_world.add_child(pulse)
	var mid := _wing.sonar_point()
	var out := (mid - _station.global_position).normalized()
	pulse.global_position = mid + out * 40.0
	pulse.send(1.0)
	await await_millis(int(SonarPulse.time_to_reach(40.0) * 1000.0) + 150)
	assert_bool(_wing.is_ghost_showing()).is_true()

## The dish's own ping, from its hinge, reaches the hanging wing too.
func test_the_dish_s_ping_shows_the_ghost() -> void:
	var dish := _station.get_node("Visuals/KeelLower/CommDish") as CommDish
	var pulse: SonarPulse = auto_free(SonarPulse.new())
	pulse.sweep = false
	_world.add_child(pulse)
	pulse.global_position = dish.global_position
	pulse.send(CommDish.PING_STRENGTH)
	var d := dish.global_position.distance_to(_wing.sonar_point())
	await await_millis(int(SonarPulse.time_to_reach(d, CommDish.PING_STRENGTH) * 1000.0) + 150)
	assert_bool(_wing.is_ghost_showing()).is_true()
