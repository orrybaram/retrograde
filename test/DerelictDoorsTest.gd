extends GdUnitTestSuite

## MV TALLOW's locked door (Derelict01, #294): the door from the middle hold to the left hold
## is opened by a switch in the crew cabin under the right hold, which the ship can't get
## into. A floor grate in the right hold looks into the cabin, and a ring through it reaches
## the switch (a GrateLock). Real rings fired in the real interior.

const SCENE := "res://scenes/interiors/Derelict01.tscn"
const DT := 1.0 / 60.0
## The right hold's grate cells (2,7),(3,7) in the interior's grid, and the deck over them.
const GRATE: Array[Vector2i] = [Vector2i(17, 9), Vector2i(18, 9)]
const OVER_GRATE: Array[Vector2i] = [Vector2i(17, 8), Vector2i(18, 8)]

var _gs: GameState
var _in: Interior
## The ship's ping, as it rings aboard (SonarPulse.enter_realm).
var _pulse: SonarPulse

func before_test() -> void:
	_gs = auto_free(GameState.new())
	add_child(_gs)
	_in = load(SCENE).instantiate() as Interior
	add_child(auto_free(_in))
	_pulse = auto_free(SonarPulse.new())
	add_child(_pulse)
	_pulse.enter_realm(_in)
	await await_idle_frame()

## Fire one ring of `strength` from the centre of `cell` and step it till it dies. Whether
## the lock heard it (forgotten first).
func _fire(cell: Vector2i, strength: float) -> bool:
	var lock := _in.lock(1)
	lock._heard = false
	lock._open_in = -1.0
	lock._answer_in = -1.0
	_pulse.global_position = _in.to_global(_in.cell_center(cell))
	_pulse.send(strength)
	var guard := 600
	while _pulse.ring_count() > 0 and guard > 0:
		guard -= 1
		_pulse._process(DT)
	return lock.is_answering()


func test_one_locked_door_and_its_switch_in_the_cabin_under_the_grate() -> void:
	assert_int(_in.doors.size()).is_equal(1)
	assert_int(_in.locks.size()).is_equal(1)
	assert_bool(_in.is_door_open(1)).is_false()
	for g in GRATE:
		assert_str(_in.cell_char(g)).is_equal(Interior.GRATE)
		assert_bool(_in.is_open(g + Vector2i.UP)).is_true()
	var lock_cell: Vector2i = _in.cells_of("a")[0]
	assert_int(lock_cell.y).is_greater(GRATE[0].y)
	# One grate deep, cabin floor between: no shaft lights
	assert_bool(_in.shaft_lights.has(1)).is_false()
	# The door is between the left and middle holds, at rows 3-4 of the holds
	assert_array(_in.cells_of("1")).contains_exactly([Vector2i(7, 4), Vector2i(7, 5)])


func test_a_tap_over_the_grate_reaches_the_switch() -> void:
	for cell in OVER_GRATE:
		assert_bool(_fire(cell, 1.0)).override_failure_message("from %s" % cell).is_true()


func test_nothing_from_the_middle_hold_reaches_it() -> void:
	for y in range(1, 9):
		for x in range(8, 14):
			assert_bool(_fire(Vector2i(x, y), 3.0)).override_failure_message("from %d,%d" % [x, y]).is_false()


func test_the_switch_opens_the_left_door_marks_it_and_tells_the_crew() -> void:
	var crew := _CrewEar.new()
	crew.add_to_group(&"odd_return")
	add_child(auto_free(crew))
	assert_bool(_fire(OVER_GRATE[0], 1.0)).is_true()
	_gs.progress.set_stage(Progress.Stage.ORDINARY)  # before the storm: no NAV LOG
	var t: DerelictTerminal = auto_free(DerelictTerminal.new())
	add_child(t)
	_in.ship = auto_free(RigidBody2D.new())
	add_child(_in.ship)
	_in.lock(1)._process(GrateLock.OPEN_DELAY + 0.01)
	_in._process(DT)
	assert_bool(t.is_open()).override_failure_message("the ping raises the computer").is_true()
	assert_bool(_gs.progress.holds(Progress.OPENED_DOORS, "derelict_01/door_1")).is_false()
	t.finish()
	for i in 600:
		if t.phase() == DerelictTerminal.Phase.MENU:
			break
		await get_tree().process_frame
	assert_array(t._menu_items.map(func(m: Dictionary) -> String: return m["label"])) \
		.contains_exactly([Loc.t(DerelictTerminal.OPEN_DOOR), "CREW LOG", "DISCONNECT"])
	t.choose(Loc.t(DerelictTerminal.OPEN_DOOR))
	assert_bool(t.is_open()).override_failure_message("still up, for the logs").is_true()
	t.close()
	assert_bool(_gs.progress.holds(Progress.OPENED_DOORS, "derelict_01/door_1")).is_true()
	await await_millis(int(Door.SLIDE_TIME * 1000) + 200)
	assert_bool(_in.is_door_open(1)).is_true()
	assert_bool(_in.door(1).collision.disabled).is_true()
	assert_int(crew.heard).is_equal(1)
	# Loaded again (a save, a second boarding): open from the start, and the crew aren't told again
	var again := load(SCENE).instantiate() as Interior
	add_child(auto_free(again))
	assert_bool(again.is_door_open(1)).is_true()
	assert_bool(again.lock(1).is_heard()).is_true()
	await await_idle_frame()
	assert_int(crew.heard).is_equal(1)
	# The switch answers again, so the logs can be reread
	_in.lock(1).on_sonar_touched()
	_in.lock(1)._process(GrateLock.OPEN_DELAY + 0.01)
	_in._process(DT)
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


## Bumping a wall or a shut door aboard, however hard, costs the hull nothing.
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


func test_grates_and_the_lock_glow_but_walls_and_doors_do_not() -> void:
	assert_int(_in.walls.find_children("*", "SonarGlow", true, false).size()).is_equal(0)
	assert_int(_in.door(1).find_children("*", "SonarGlow", true, false).size()).is_equal(0)
	assert_int(_in.grates.find_children("*", "SonarGlow", true, false).size()).is_greater(0)
	assert_object(_in.lock(1).glow).is_not_null()


class _CrewEar extends Node:
	var heard := 0
	func left_door_opened() -> bool:
		heard += 1
		return true
