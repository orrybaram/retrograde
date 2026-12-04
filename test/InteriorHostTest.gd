extends GdUnitTestSuite

## Boarding a big derelict (InteriorHost): the boarding is marked, the world freezes and
## hides, the inside loads, and the ship itself flies in (BoardedState), its body meeting the
## interior's walls and its rings ringing there. Coming out thaws the world as it was and
## hands the ship back to flight outside the breach. A save made inside records the ship
## outside, and says it was aboard.

const SAVE_PATH := "user://interior_host_test_save.cfg"

var _gs: GameState
var _world: Node2D
var _veld: Planet
var _derelict: BigDerelict
var _ship: Ship
var _host: InteriorHost

func before_test() -> void:
	_gs = auto_free(GameState.new())
	add_child(_gs)
	_world = auto_free(Node2D.new())
	add_child(_world)
	_veld = load("res://entities/Planet/Planet.tscn").instantiate() as Planet
	_veld.name = "Veld"
	_veld.radius = 2400.0
	_veld.enable_orbiting = false
	_world.add_child(_veld)
	_derelict = load("res://entities/structures/BigDerelict.tscn").instantiate() as BigDerelict
	_veld.add_child(_derelict)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	_ship.name = "Ship"
	_world.add_child(_ship)
	_host = InteriorHost.new()
	_host.name = "InteriorHost"
	_world.add_child(_host)
	await await_idle_frame()

func after_test() -> void:
	DirAccess.remove_absolute(SAVE_PATH)


func test_boarding_flies_the_ship_in_and_freezes_the_world() -> void:
	assert_bool(_host.board(_derelict)).is_true()
	assert_bool(_host.is_inside()).is_true()
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("BoardedState")
	assert_bool(_derelict.is_boarded()).is_true()
	# The ship is inside, at the start, flying and meeting the walls
	var inside := _host.interior
	assert_bool(_ship.visible).is_true()
	assert_bool(_ship.can_process()).is_true()
	assert_vector(inside.ship_position()).is_equal_approx(inside.spawn_position(), Vector2.ONE * 0.01)
	assert_int(_ship.collision_mask & FlyingState.INTERIOR_LAYER).is_not_equal(0)
	assert_object(_ship.sonar.realm()).is_same(inside)
	assert_bool(_ship.camera.is_current()).is_true()
	assert_object(_host.find_child("Drone", true, false)).is_null()
	# The world: stopped, out of sight; the host itself is not
	assert_bool(_veld.can_process()).is_false()
	assert_bool(_veld.is_visible_in_tree()).is_false()
	assert_bool(_host.can_process()).is_true()


func test_boarding_twice_does_nothing() -> void:
	_host.board(_derelict)
	assert_bool(_host.board(_derelict)).is_false()


func test_coming_out_puts_the_world_back_and_the_ship_outside() -> void:
	_veld.process_mode = Node.PROCESS_MODE_PAUSABLE
	_host.board(_derelict)
	_host.leave()
	assert_bool(_host.is_inside()).is_false()
	assert_int(_veld.process_mode).is_equal(Node.PROCESS_MODE_PAUSABLE)
	assert_bool(_veld.is_visible_in_tree()).is_true()
	assert_bool(_ship.can_process()).is_true()
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("FlyingState")
	assert_bool(_ship.visible).is_true()
	assert_int(_ship.collision_mask & FlyingState.INTERIOR_LAYER).is_equal(0)
	assert_object(_ship.sonar.realm()).is_null()
	var park := _derelict.breach_park()
	assert_vector(_ship.global_position).is_equal_approx(park.origin, Vector2.ONE * 0.01)
	# In at rest, out drifting gently away from the breach
	assert_vector(_ship.linear_velocity).is_equal_approx(_derelict.breach_outward() * InteriorHost.LEAVE_DRIFT, Vector2.ONE * 0.01)
	assert_bool(_ship.camera.is_current()).is_true()
	# Still boarded, for good
	assert_bool(_derelict.is_boarded()).is_true()


func test_a_ping_held_on_the_way_out_is_not_charged_outside() -> void:
	_host.board(_derelict)
	Input.action_press("action")
	_host.leave()
	_ship._drive_sonar()
	assert_bool(_ship.sonar.charging).is_false()
	Input.action_release("action")
	_ship._drive_sonar()
	assert_bool(_ship._sonar_blocked).is_false()


func test_the_void_holds_while_boarded() -> void:
	_host.board(_derelict)
	VoidZone._ship = _ship
	VoidZone._inside = true
	VoidZone.depth = 0.4
	VoidZone.shroud = 0.4
	var exits := [0]
	var count := func() -> void: exits[0] += 1
	VoidZone.exited.connect(count)
	VoidZone._process(0.1)
	assert_bool(VoidZone.is_inside()).is_true()
	assert_float(VoidZone.shroud).is_equal(0.4)
	assert_int(exits[0]).is_equal(0)
	VoidZone.exited.disconnect(count)
	VoidZone._inside = false
	VoidZone.reset()


func test_anything_that_brings_a_clone_up_leaves_first() -> void:
	_host.board(_derelict)
	get_tree().call_group(InteriorHost.GROUP, "leave")
	assert_bool(_host.is_inside()).is_false()
	assert_bool(_veld.can_process()).is_true()


func test_a_save_made_inside_puts_the_ship_outside_the_breach() -> void:
	_host.board(_derelict)
	Save.save(_gs, _ship, SAVE_PATH)
	assert_str(Save.load_aboard(SAVE_PATH)).is_equal(BigDerelict.FIRST)
	var park := _derelict.breach_park()
	assert_vector(Save.load_spawn_position(SAVE_PATH)).is_equal_approx(park.origin, Vector2.ONE * 0.01)
	assert_float(Save.load_spawn_rotation(SAVE_PATH)).is_equal_approx(park.get_rotation(), 0.0001)
	assert_vector(Save.load_spawn_velocity(SAVE_PATH)).is_equal(Vector2.ZERO)


func test_a_save_made_outside_is_not_aboard() -> void:
	Save.save(_gs, _ship, SAVE_PATH)
	assert_str(Save.load_aboard(SAVE_PATH)).is_equal("")
	_host.board(_derelict)
	_host.leave()
	Save.save(_gs, _ship, SAVE_PATH)
	assert_str(Save.load_aboard(SAVE_PATH)).is_equal("")


func test_the_breach_opens_with_the_core() -> void:
	assert_bool(_derelict.is_breach_armed()).is_false()
	_gs.progress.flag(Progress.CORE_STARTED)
	await await_idle_frame()
	assert_bool(_derelict.is_breach_armed()).is_true()


func test_the_breach_closes_on_a_new_game() -> void:
	_derelict.arm_breach()
	await await_idle_frame()
	EventBus.planets_restored.emit()
	await await_idle_frame()
	assert_bool(_derelict.is_breach_armed()).is_false()


func test_the_cell_holds_and_no_tow_comes_while_aboard() -> void:
	_host.board(_derelict)
	assert_bool(_ship.is_aboard()).is_true()
	assert_bool(_ship._drains_cell()).is_false()
	assert_bool(_ship.can_be_towed()).is_false()
	_host.leave()
	assert_bool(_ship.is_aboard()).is_false()


func test_flying_only_boards_from_free_flight() -> void:
	_host.board(_derelict)
	_host.leave()
	_ship.state_machine.change_state("BoardedState")
	assert_bool(_host.board(_derelict)).override_failure_message("already aboard").is_false()


## Fly the boarded ship from `cell` straight up (-Y) at `speed` into the hold's ceiling.
func _ram_ceiling(cell: Vector2i, speed: float) -> void:
	var inside := _host.interior
	BoardedState.place_ship(_ship, inside.global_transform * Transform2D(-PI / 2.0, inside.cell_center(cell)), Vector2(0, -speed))
	for i in 40:
		await get_tree().physics_frame


func test_a_hard_wall_hit_costs_the_cell_and_a_scrape_does_not() -> void:
	_host.board(_derelict)
	_ship.gs = _gs
	var full := _gs.cell.left
	# Hold 1's column 2 is clear floor up to the ceiling (row 0, solid wall)
	await _ram_ceiling(Vector2i(2, 2), 30.0)
	assert_float(_gs.cell.left).override_failure_message("a scrape is free").is_equal(full)
	await _ram_ceiling(Vector2i(2, 2), 160.0)
	assert_float(_gs.cell.left).override_failure_message("a hard hit costs the cell").is_less(full)
	assert_bool(_ship.is_destroyed()).is_false()



# --- The way through (#243) ---------------------------------------------------------------

func test_momentum_carries_in_and_out_at_a_share_and_turned_with_the_breach() -> void:
	var into := -_derelict.breach_outward()
	# Straight in at 200: inside, straight along +X at CARRY of it
	var v := InteriorHost.carry_into(into * 200.0, _derelict)
	assert_vector(v).is_equal_approx(Vector2(200.0 * InteriorHost.CARRY, 0.0), Vector2.ONE * 0.01)
	# Fast is held to CARRY_MAX; nothing carries back out of the breach
	assert_float(InteriorHost.carry_into(into * 2000.0, _derelict).length()).is_equal_approx(InteriorHost.CARRY_MAX, 0.01)
	assert_float(InteriorHost.carry_into(-into * 100.0, _derelict).x).is_greater_equal(0.0)
	# Out along -X at 200: outside, straight out at CARRY of it
	var out := InteriorHost.carry_out(Vector2(-200.0, 0.0), _derelict)
	assert_vector(out).is_equal_approx(_derelict.breach_outward() * 200.0 * InteriorHost.CARRY, Vector2.ONE * 0.01)
	# Backing out slowly still drifts away at LEAVE_DRIFT
	assert_float(InteriorHost.carry_out(Vector2(10.0, 0.0), _derelict).dot(_derelict.breach_outward())).is_greater_equal(InteriorHost.LEAVE_DRIFT - 0.01)
	# Nose in through the breach faces +X inside; nose -X inside faces straight out
	assert_float(InteriorHost.turn_into(into.angle(), _derelict)).is_equal_approx(0.0, 0.0001)
	assert_float(Vector2.from_angle(InteriorHost.turn_out(PI, _derelict)).dot(_derelict.breach_outward())).is_greater(0.9999)


func test_momentum_turns_with_an_interior_entered_from_below() -> void:
	var into := -_derelict.breach_outward()
	var v := InteriorHost.carry_into(into * 200.0, _derelict, Vector2.UP)
	assert_vector(v).is_equal_approx(Vector2(0.0, -200.0 * InteriorHost.CARRY), Vector2.ONE * 0.01)
	var out := InteriorHost.carry_out(Vector2(0.0, 200.0), _derelict, Vector2.UP)
	assert_vector(out).is_equal_approx(-into * 200.0 * InteriorHost.CARRY, Vector2.ONE * 0.01)
	assert_float(InteriorHost.turn_into(into.angle(), _derelict, Vector2.UP)).is_equal_approx(-PI / 2.0, 0.0001)
	assert_float(Vector2.from_angle(InteriorHost.turn_out(PI / 2.0, _derelict, Vector2.UP)).dot(-into)).is_greater(0.9999)


func test_boarding_carries_the_ships_speed_in() -> void:
	var into := -_derelict.breach_outward()
	BoardedState.place_ship(_ship, Transform2D(into.angle(), _derelict.breach_position()), into * 150.0)
	_host.board(_derelict)
	# Up through the cargo doors in the hold's floor
	assert_vector(_host.interior.inward()).is_equal(Vector2.UP)
	assert_vector(_ship.linear_velocity).is_equal_approx(Vector2(0.0, -150.0 * InteriorHost.CARRY), Vector2.ONE * 0.01)
	assert_float(_ship.rotation).is_equal_approx(-PI / 2.0, 0.0001)


func test_flying_in_fades_out_boards_in_the_dark_and_fades_back() -> void:
	assert_bool(_host.fly_in(_derelict)).is_true()
	assert_bool(_host.is_transiting()).is_true()
	assert_bool(_host.fly_in(_derelict)).override_failure_message("one at a time").is_false()
	assert_bool(_host.is_inside()).override_failure_message("not until it is dark").is_false()
	await await_millis(int(InteriorHost.FADE_OUT * 1000.0) + 120)
	assert_bool(_host.is_inside()).is_true()
	await await_millis(int(InteriorHost.FADE_IN * 1000.0) + 150)
	assert_float(_host._fade.color.a).is_equal_approx(0.0, 0.01)
	assert_vector(_ship.camera.zoom).is_greater(Vector2.ZERO)


func test_flying_out_fades_and_leaves() -> void:
	_host.board(_derelict)
	assert_bool(_host.fly_out()).is_true()
	assert_int(_ship.collision_mask & FlyingState.INTERIOR_LAYER).override_failure_message("through the back wall while it fades").is_equal(0)
	await await_millis(int(InteriorHost.FADE_OUT * 1000.0) + 120)
	assert_bool(_host.is_inside()).is_false()
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("FlyingState")
	await await_millis(int(InteriorHost.FADE_IN * 1000.0) + 150)
	assert_float(_host._fade.color.a).is_equal_approx(0.0, 0.01)


func test_a_jump_during_the_fade_in_cancels_it() -> void:
	_host.fly_in(_derelict)
	_host.leave()  # Session.run, a dev warp
	assert_bool(_host.is_transiting()).is_false()
	assert_float(_host._fade.color.a).is_equal(0.0)
	await await_millis(int(InteriorHost.FADE_OUT * 1000.0) + 120)
	assert_bool(_host.is_inside()).override_failure_message("the cut never comes").is_false()
	assert_bool(_ship.get_collision_exceptions().has(_derelict)).override_failure_message("solid again").is_false()


# --- The dev panel's DERELICT (RESET) (#244) ---------------------------------------------

func test_the_dev_reset_puts_the_derelict_back_and_parks_off_the_breach() -> void:
	_host.board(_derelict)
	_gs.progress.mark(Progress.OPENED_DOORS, "derelict_01/door_1")
	_gs.progress.mark(Progress.OPENED_DOORS, "derelict_01/door_2")
	_gs.progress.mark(Progress.OPENED_DOORS, "elsewhere/door_1")
	_gs.progress.mark(Progress.READ_COMPUTERS, BigDerelict.FIRST)
	Playtest.reset_derelict()
	await await_idle_frame()
	assert_bool(_host.is_inside()).override_failure_message("out of it first").is_false()
	assert_bool(_derelict.is_boarded()).is_false()
	assert_bool(_derelict.is_computer_read()).is_false()
	assert_bool(_gs.progress.holds(Progress.OPENED_DOORS, "derelict_01/door_1")).is_false()
	assert_bool(_gs.progress.holds(Progress.OPENED_DOORS, "derelict_01/door_2")).is_false()
	assert_bool(_gs.progress.holds(Progress.OPENED_DOORS, "elsewhere/door_1")).override_failure_message("only this derelict's doors").is_true()
	assert_bool(_derelict.is_breach_armed()).is_true()
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("FlyingState")
	var out := _derelict.breach_outward()
	assert_float((_ship.global_position - _derelict.breach_position()).normalized().dot(out)).is_greater(0.999)
	assert_float(_ship.global_transform.x.dot(-out)).override_failure_message("nose in").is_greater(0.999)
	assert_vector(_ship.linear_velocity).is_equal(Vector2.ZERO)
	# Boarded again, the doors are shut
	_host.board(_derelict)
	assert_bool(_host.interior.is_door_open(1)).is_false()
	assert_bool(_host.interior.is_door_open(2)).is_false()


func test_a_fade_in_still_running_is_cut_short_by_the_next_fade() -> void:
	_host.board(_derelict)
	_host._arrive()
	_host._fade.color.a = 1.0
	assert_bool(_host.fly_out()).is_true()
	assert_object(_host._fade_in).override_failure_message("one tween drives the black").is_null()


func test_a_boarding_refused_in_the_dark_puts_the_ship_back_outside() -> void:
	_host.fly_in(_derelict)
	_derelict.interior_scene = "res://scenes/interiors/Missing.tscn"  # it can't load
	await await_millis(int(InteriorHost.FADE_OUT * 1000.0) + 120)
	assert_bool(_host.is_inside()).is_false()
	assert_vector(_ship.global_position).is_equal_approx(_derelict.breach_park().origin, Vector2.ONE * 6.0)
	assert_float(_ship.linear_velocity.dot(_derelict.breach_outward())).is_greater_equal(InteriorHost.LEAVE_DRIFT - 0.01)



## Aboard, the minimap's beam finds the interior's walls as echoes, the way it finds debris,
## and they go the way any echo goes. Back outside, they are not drawn.
func test_the_minimap_sweeps_the_walls_aboard() -> void:
	_host.board(_derelict)
	var map: Minimap = auto_free(Minimap.new())
	add_child(map)
	map.ship = _ship
	var edges := _host.interior.sweep_edges()
	var wall: Vector2 = (edges[0] + edges[1]) * 0.5
	_ship.global_position = wall + Vector2(60, 0)
	# One frame's beam from just short of the wall's bearing to just past it (scope frame:
	# the wall lies at -x of the ship)
	map._last_beam = PI - 0.1
	map._sweep_interior(map.size / 2.0, PI + 0.1, Minimap.now(), 0.0)
	var walls := map.echoes().filter(func(e: Dictionary) -> bool: return e.get("interior", false))
	assert_int(walls.size()).is_greater(0)
	assert_bool(walls.any(func(e: Dictionary) -> bool: return e["world"] == wall and e["edge"][0] == edges[0])).is_true()
	# And the scope can draw them
	map.queue_redraw()
	await get_tree().process_frame
	_host.leave()
	map._last_beam = PI - 0.1
	var before := map.echoes().size()
	map._sweep_interior(map.size / 2.0, PI + 0.1, Minimap.now(), 0.0)
	assert_int(map.echoes().size()).override_failure_message("nothing swept once out").is_equal(before)
