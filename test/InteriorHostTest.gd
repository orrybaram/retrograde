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
	assert_float(_ship.global_transform.x.dot(_derelict.breach_outward())).is_greater(0.999)
	assert_vector(_ship.linear_velocity).is_equal(Vector2.ZERO)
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


## Fly the boarded ship from `cell` straight up (-Y) at `speed` into the Spine's ceiling.
func _ram_ceiling(cell: Vector2i, speed: float) -> void:
	var inside := _host.interior
	BoardedState.place_ship(_ship, inside.global_transform * Transform2D(-PI / 2.0, inside.cell_center(cell)), Vector2(0, -speed))
	for i in 40:
		await get_tree().physics_frame


func test_a_hard_wall_hit_costs_the_cell_and_a_scrape_does_not() -> void:
	_host.board(_derelict)
	_ship.gs = _gs
	var full := _gs.cell.left
	# Door 1's corridor is rows 5..7; the ceiling over column 8 is solid wall
	await _ram_ceiling(Vector2i(8, 6), 30.0)
	assert_float(_gs.cell.left).override_failure_message("a scrape is free").is_equal(full)
	await _ram_ceiling(Vector2i(8, 6), 160.0)
	assert_float(_gs.cell.left).override_failure_message("a hard hit costs the cell").is_less(full)
	assert_bool(_ship.is_destroyed()).is_false()
