extends GdUnitTestSuite


const SCENE := "res://scenes/interiors/Derelict01.tscn"
const DT := 1.0 / 60.0
const BY_PORT := Vector2i(17, 8)

var _gs: GameState
var _in: Interior

func before_test() -> void:
	_gs = auto_free(GameState.new())
	add_child(_gs)
	_in = load(SCENE).instantiate() as Interior
	add_child(auto_free(_in))
	await await_idle_frame()


func test_one_locked_door_and_the_port_in_the_right_holds_bulkhead() -> void:
	assert_int(_in.doors.size()).is_equal(1)
	assert_bool(_in.is_door_open(1)).is_false()
	assert_array(_in.cells_of("1")).contains_exactly([Vector2i(7, 4), Vector2i(7, 5)])
	assert_object(_in.port.door).is_same(_in.door(1))
	for cell in _in.cells_of(Interior.PORT):
		assert_bool(_in.is_open(cell)).is_false()
		assert_bool(_in.is_open(cell + Vector2i.UP)).is_true()
	assert_vector(_in.port.out()).is_equal_approx(Vector2.UP, Vector2(0.001, 0.001))
	assert_bool(_in.port.is_unlocked()).is_false()


func test_a_ping_does_nothing_to_the_port() -> void:
	var pulse: SonarPulse = auto_free(SonarPulse.new())
	add_child(pulse)
	pulse.enter_realm(_in)
	pulse.global_position = _in.to_global(_in.cell_center(BY_PORT))
	pulse.send(3.0)
	for i in 600:
		if pulse.ring_count() == 0:
			break
		pulse._process(DT)
	assert_bool(_in.port.is_unlocked()).is_false()
	assert_bool(_in.is_door_open(1)).is_false()


func test_the_link_opens_the_left_door_marks_it_and_tells_the_crew() -> void:
	var crew := _CrewEar.new()
	crew.add_to_group(&"odd_return")
	add_child(auto_free(crew))
	_gs.progress.set_stage(Progress.Stage.ORDINARY)
	var t: DerelictTerminal = auto_free(DerelictTerminal.new())
	add_child(t)
	_in.ship = auto_free(RigidBody2D.new())
	add_child(_in.ship)
	(_in.ship as Node2D).global_transform = _in.port.seat()
	assert_bool(_in.open_terminal()).is_true()
	assert_bool(_gs.progress.holds(Progress.OPENED_DOORS, "derelict_01/door_1")).is_false()
	t.finish()
	for i in 600:
		if t.phase() == DerelictTerminal.Phase.MENU:
			break
		await get_tree().process_frame
	assert_int(t._menu_items.size()).is_equal(4)
	assert_str(t.shown_text()).contains("DOOR LOCKED")
	t.choose("HOLD 1")
	assert_str(t.shown_text()).contains("DOOR UNLOCKED")
	assert_bool(t.is_open()).override_failure_message("still up, for the logs").is_true()
	t.close()
	assert_bool(_gs.progress.holds(Progress.OPENED_DOORS, "derelict_01/door_1")).is_true()
	await await_millis(int((DataPort.OPEN_DELAY + Door.SLIDE_TIME) * 1000) + 200)
	assert_bool(_in.is_door_open(1)).is_true()
	assert_bool(_in.door(1).collision.disabled).is_true()
	assert_int(crew.heard).is_equal(1)
	var again := load(SCENE).instantiate() as Interior
	add_child(auto_free(again))
	assert_bool(again.is_door_open(1)).is_true()
	assert_bool(again.port.is_unlocked()).is_true()
	await await_idle_frame()
	assert_int(crew.heard).is_equal(1)
	(_in.ship as Node2D).global_transform = _in.port.seat()
	assert_bool(_in.open_terminal()).is_true()
	assert_int(t.phase()).is_equal(DerelictTerminal.Phase.MENU)
	t.close()
	await await_idle_frame()


func test_a_shut_door_stops_the_ship() -> void:
	var ship := load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	add_child(auto_free(ship))
	ship.collision_mask |= FlyingState.INTERIOR_LAYER
	BoardedState.place_ship(ship, Transform2D(PI, _in.cell_center(Vector2i(9, 4))), Vector2(-150, 0))
	for i in 60:
		await get_tree().physics_frame
	assert_float(ship.global_position.x).is_greater(_in.door(1).rect.end.x)


func test_a_hard_bump_aboard_does_no_damage() -> void:
	var ship := load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	add_child(auto_free(ship))
	ship.gs = _gs
	ship.collision_mask |= FlyingState.INTERIOR_LAYER
	var hits: Array[float] = []
	var on_hit := func(amount: float, _severity: float) -> void: hits.append(amount)
	EventBus.ship_damaged.connect(on_hit)
	BoardedState.place_ship(ship, Transform2D(PI, _in.cell_center(Vector2i(9, 4))), Vector2(-600, 0))
	for i in 60:
		await get_tree().physics_frame
	EventBus.ship_damaged.disconnect(on_hit)
	assert_float(ship.global_position.x).is_greater(_in.door(1).rect.end.x)
	assert_array(hits).is_empty()


func test_walls_and_doors_do_not_glow() -> void:
	assert_int(_in.walls.find_children("*", "SonarGlow", true, false).size()).is_equal(0)
	assert_int(_in.door(1).find_children("*", "SonarGlow", true, false).size()).is_equal(0)


class _CrewEar extends Node:
	var heard := 0
	func left_door_opened() -> bool:
		heard += 1
		return true
