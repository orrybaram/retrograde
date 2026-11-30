extends GdUnitTestSuite

## The first derelict's doors (Derelict01, the Spine): each door's lock sits behind a grate,
## and the ship opens it by pinging through the grate. Real rings fired in the real interior:
## a tap from in front of door 1 opens lock 1; no tap from anywhere the ship can get to opens
## lock 2; a ping charged to strength 1.6 (a hold of about 0.9 s) from in front of door 2's
## grate column does; and lock 2 can't be heard at all before door 1 is open.

const SCENE := "res://scenes/interiors/Derelict01.tscn"
const DT := 1.0 / 60.0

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

## Fire one ring of `strength` from the centre of `cell` and step it till it dies. Which
## locks heard it (door numbers), each lock forgotten first.
func _fire(cell: Vector2i, strength: float) -> Array[int]:
	for n in _in.locks:
		(_in.locks[n] as GrateLock)._heard = false
	for lights in _in.shaft_lights.values():
		for l: ShaftLight in lights:
			l._since = ShaftLight.NEVER
	_pulse.global_position = _in.to_global(_in.cell_center(cell))
	var pulse := _pulse
	pulse.send(strength)
	var guard := 600
	while pulse.ring_count() > 0 and guard > 0:
		guard -= 1
		pulse._process(DT)
	var out: Array[int] = []
	for n in _in.locks:
		if (_in.locks[n] as GrateLock).is_heard():
			out.append(n)
	return out

## Every cell the ship can get to from the start with the doors as they are.
func _reachable() -> Array[Vector2i]:
	var start := _in.cell_of(_in.spawn_position())
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := c + side
			if seen.has(n) or not _in.is_open(n):
				continue
			var ch := _in.cell_char(n)
			if Interior.DOORS.contains(ch) and not _in.is_door_open(Interior.DOORS.find(ch) + 1):
				continue
			seen[n] = true
			queue.append(n)
	var out: Array[Vector2i] = []
	out.assign(seen.keys())
	return out

func _grate_column(n: int) -> int:
	return _in.cells_of(Interior.LOCKS[n - 1])[0].x


func test_the_spine_has_two_doors_each_with_a_lock_behind_a_grate() -> void:
	assert_int(_in.doors.size()).is_equal(2)
	assert_int(_in.locks.size()).is_equal(2)
	for n in [1, 2]:
		var lock_cell: Vector2i = _in.cells_of(Interior.LOCKS[n - 1])[0]
		assert_str(_in.cell_char(lock_cell + Vector2i.DOWN)).is_equal(Interior.GRATE)
		assert_bool(_in.is_door_open(n)).is_false()
	# Door 1's lock is one grate tile deep, door 2's three
	assert_str(_in.cell_char(_in.cells_of("a")[0] + Vector2i(0, 2))).is_equal(".")
	for k in range(1, 4):
		assert_str(_in.cell_char(_in.cells_of("b")[0] + Vector2i(0, k))).is_equal(Interior.GRATE)


func test_a_shut_door_and_a_grate_stop_the_ship() -> void:
	var ship := load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	add_child(auto_free(ship))
	ship.collision_mask |= FlyingState.INTERIOR_LAYER
	BoardedState.place_ship(ship, Transform2D(0.0, _in.cell_center(Vector2i(13, 6))), Vector2(150, 0))
	for i in 60:
		await get_tree().physics_frame
	assert_float(ship.global_position.x).is_less(_in.door(1).rect.position.x)
	BoardedState.place_ship(ship, Transform2D(-PI / 2.0, _in.cell_center(Vector2i(14, 6))), Vector2(0, -150))
	for i in 60:
		await get_tree().physics_frame
	assert_float(ship.global_position.y).is_greater(5.0 * Interior.TILE)


func test_a_tap_in_front_of_door_1_opens_lock_1() -> void:
	var col := _grate_column(1)
	for cell in [Vector2i(col, 5), Vector2i(col, 6), Vector2i(col, 7), Vector2i(col + 1, 6), Vector2i(col - 1, 7)]:
		assert_array(_fire(cell, 1.0)).contains([1])


func test_lock_2_is_never_heard_before_door_1_opens() -> void:
	for cell in _reachable():
		assert_array(_fire(cell, 3.0)).not_contains([2])


func test_no_tap_from_anywhere_opens_lock_2() -> void:
	_in.door(1).open(false)
	var reach := _reachable()
	assert_int(reach.size()).is_greater(60)
	for cell in reach:
		assert_array(_fire(cell, 1.0)).not_contains([2])


func test_a_charged_ping_in_front_of_the_grate_column_opens_lock_2() -> void:
	_in.door(1).open(false)
	var col := _grate_column(2)
	for cell in [Vector2i(col, 5), Vector2i(col, 6), Vector2i(col, 7)]:
		assert_array(_fire(cell, 1.6)).contains([2])
	# Just short of it, a weak charge still dies in the grate
	assert_array(_fire(Vector2i(col, 7), 1.2)).not_contains([2])


## Lock 2's shaft is three grates deep, with a light on each; lock 1's, one grate, has none.
## A ring lights the ones it reaches, nearest the deck first, so a charge that falls short
## still shows how far it got.
func test_the_lights_down_lock_2s_shaft_show_how_far_a_ring_got() -> void:
	assert_bool(_in.shaft_lights.has(1)).is_false()
	var lights: Array = _in.shaft_lights[2]
	assert_int(lights.size()).is_equal(3)
	_in.door(1).open(false)
	var col := _grate_column(2)
	var lit := func() -> Array:
		return lights.map(func(l: ShaftLight) -> bool: return l.is_lit())
	# A tap from the corridor gets partway: some lit, never the deepest
	_fire(Vector2i(col, 7), 1.0)
	var tap: Array = lit.call()
	assert_bool(tap[0]).override_failure_message("the nearest light: %s" % [tap]).is_true()
	assert_bool(tap[2]).override_failure_message("not the deepest: %s" % [tap]).is_false()
	# A charge that reaches the lock lights them all, and they stay on
	assert_array(_fire(Vector2i(col, 5), 1.6)).contains([2])
	assert_array(lit.call()).is_equal([true, true, true])
	for l: ShaftLight in lights:
		l._since = ShaftLight.NEVER
	assert_array(lit.call()).is_equal([true, true, true])


func test_a_heard_lock_opens_its_door_and_marks_it() -> void:
	var col := _grate_column(1)
	_pulse.global_position = _in.to_global(_in.cell_center(Vector2i(col, 6)))
	_pulse.send(1.0)
	var guard := 600
	while _pulse.ring_count() > 0 and guard > 0:
		guard -= 1
		_pulse._process(DT)
	var lock := _in.lock(1)
	assert_bool(lock.is_heard()).is_true()
	assert_bool(_gs.progress.holds(Progress.OPENED_DOORS, "derelict_01/door_1")).is_true()
	assert_int(lock.glow.traces).is_equal(1)
	assert_bool(_in.is_door_open(1)).is_false()  # not until the delay
	lock._process(GrateLock.OPEN_DELAY + 0.01)
	await await_millis(int(Door.SLIDE_TIME * 1000) + 200)
	assert_bool(_in.is_door_open(1)).is_true()
	assert_bool(_in.door(1).collision.disabled).is_true()
	# Its outline is gone from the rings
	await await_idle_frame()
	var surfaces := SonarPulse.active_surfaces(get_tree(), _in)
	for s in surfaces:
		assert_bool(_in.door(1).is_ancestor_of(s)).is_false()


func test_doors_already_opened_start_open() -> void:
	_gs.progress.mark(Progress.OPENED_DOORS, "derelict_01/door_2")
	var again := load(SCENE).instantiate() as Interior
	add_child(auto_free(again))
	assert_bool(again.is_door_open(2)).is_true()
	assert_bool(again.door(2).collision.disabled).is_true()
	assert_bool(again.lock(2).is_heard()).is_true()
	assert_bool(again.is_door_open(1)).is_false()


func test_grates_and_locks_still_glow_but_walls_and_doors_do_not() -> void:
	assert_int(_in.walls.find_children("*", "SonarGlow", true, false).size()).is_equal(0)
	assert_int(_in.door(1).find_children("*", "SonarGlow", true, false).size()).is_equal(0)
	assert_int(_in.grates.find_children("*", "SonarGlow", true, false).size()).is_greater(0)
	assert_object(_in.lock(1).glow).is_not_null()
