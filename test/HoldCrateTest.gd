extends GdUnitTestSuite

## Containers in a derelict's hold (HoldCrate) and the Freight magnet aboard (BoardedState):
## clamping by any of the four Lugs, no container that budges unclamped, the cargo floor's
## lip that stops containers but not the ship, and a laden ship that moves its load any way
## it flies but doesn't turn.

const TILE := 45.0
## A plain room, 10 x 5 cells of deck inside the walls.
const LAYOUT := [
	"############",
	"#..........#",
	"#..........#",
	"#..........#",
	"#..........#",
	"#..........#",
	"############",
]

var _world: Node2D
var _interior: Interior
var _ship: Ship

func before_test() -> void:
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_interior = Interior.new()
	_interior.layout = PackedStringArray(LAYOUT)
	_interior.tile = TILE
	_interior.derelict_key = "hold_test"
	_world.add_child(_interior)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	_ship.mass = 3.0  # as in Main
	_world.add_child(_ship)
	_ship.state_machine.change_state("BoardedState")
	_interior.ship = _ship
	await get_tree().physics_frame

func after_test() -> void:
	for a in ["action", "thrust", "reverse_thrust", "turn_left", "turn_right", "strafe_left", "strafe_right"]:
		Input.action_release(a)
	NavSystem.track_home()

func _step(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame

func _center(cell: Vector2i) -> Vector2:
	return _interior.to_global(_interior.cell_center(cell))

## The ship parked `gap` px off `f`'s Lug on side `side`, nose facing it, at rest.
func _park_at_lug(f: HoldCrate, side: int, gap := 14.0) -> void:
	var lug := f.to_global(f.lug_at(side))
	var out := HoldCrate.LUG_SIDES[side].rotated(f.global_rotation)
	var rot := (-out).angle()
	var nose := lug + out * gap
	BoardedState.place_ship(_ship, Transform2D(rot, nose - Ship.NOSE.rotated(rot)))

## Hold `action` until the magnet clamps (or `frames` run out).
func _clamp(frames := 120) -> void:
	Input.action_release("action")
	await _step(2)
	Input.action_press("action")
	for i in frames:
		await get_tree().physics_frame
		if _ship.is_carrying():
			break
	Input.action_release("action")
	await _step(1)

func _crate(cell: Vector2i) -> HoldCrate:
	return _interior.add_container(HoldCrate.Kind.CRATE, [cell])


func test_layers_match_the_ship_states() -> void:
	assert_int(HoldCrate.INTERIOR_LAYER).is_equal(FlyingState.INTERIOR_LAYER)
	assert_int(HoldCrate.LIP_LAYER).is_equal(FlyingState.LIP_LAYER)
	assert_int(_ship.collision_mask & FlyingState.LIP_LAYER).is_equal(0)


func test_containers_come_in_two_sizes_with_four_lugs() -> void:
	var placed := _interior.place_containers(PackedStringArray(["sc.AA", "....B", "X...B", "X...."]), Vector2i(1, 1))
	assert_int(placed.size()).is_equal(5)
	assert_int(placed[0].kind).is_equal(HoldCrate.Kind.CRATE)
	assert_int(placed[1].kind).is_equal(HoldCrate.Kind.CREDIT)
	assert_vector(placed[0].size).is_equal(Vector2(TILE - HoldCrate.GAP, TILE - HoldCrate.GAP))
	var can := placed[2]
	assert_int(can.kind).is_equal(HoldCrate.Kind.CAN)
	assert_vector(can.size).is_equal(Vector2(2 * TILE - HoldCrate.GAP, TILE - HoldCrate.GAP))
	assert_vector(can.position).is_equal_approx(Vector2(5.0, 1.5) * TILE, Vector2.ONE * 0.01)
	assert_float(placed[3].rotation).is_equal_approx(PI / 2.0, 0.001)  # B stands on end
	assert_int(placed[4].kind).is_equal(HoldCrate.Kind.ARTIFACT)
	assert_bool(placed[4].stands_fast()).is_true()
	assert_bool(placed[0].stands_fast()).is_true()  # a small crate too: only a clamp moves it
	# One Lug mid-side per side
	for i in 4:
		assert_vector(can.lug_at(i)).is_equal(HoldCrate.LUG_SIDES[i] * can.size * 0.5)
	# The interior's, not the world's
	assert_bool(can.is_in_group("freight")).is_false()
	assert_bool(can.is_in_group(HoldCrate.GROUP)).is_true()
	# The artifact is chunk STONE_1 of the Veld Gate, on end as it is in the chunk's own frame
	# (not turned), its box its size, its Lugs on its jagged faces, as heavy as the ship
	var stone := placed[4]
	assert_float(stone.rotation).is_equal(0.0)
	assert_bool(stone.is_big()).is_true()
	assert_array(Array(stone.outline)).is_equal(Array(GateChunks.outline(GateChunks.STONE_1)))
	assert_vector(stone.size).is_equal_approx(Freight.bounds(stone.outline).size, Vector2.ONE * 0.01)
	assert_float(stone.size.y).override_failure_message("on end: its long side up").is_greater(stone.size.x)
	assert_float(stone.size.y).override_failure_message("fits a 90 px doorway").is_less_equal(2 * TILE - HoldCrate.GAP)
	assert_float(stone.mass).is_equal(HoldCrate.ARTIFACT_MASS)
	for i in 4:
		var lug := stone.lug_at(i)
		assert_float(_to_outline(stone.outline, lug)).override_failure_message("Lug %d off the face" % i).is_less(0.01)
		assert_float((lug - Freight.bounds(stone.outline).get_center()).dot(HoldCrate.LUG_SIDES[i])).is_greater(25.0)
	# Off the wall on its left, clear of it by the gap; overhanging the open deck to its right
	var box := Freight.bounds(stone.outline)
	box.position += stone.position
	assert_float(box.position.x).is_equal_approx(TILE + HoldCrate.GAP * 0.5, 0.01)


## How far `p` is from the nearest edge of `poly`.
static func _to_outline(poly: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	for i in poly.size():
		var on := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		best = minf(best, on.distance_to(p))
	return best


func test_clamping_aboard_by_each_lug() -> void:
	for side in 4:
		var crate := _crate(Vector2i(5, 3))
		var at := crate.global_position
		_park_at_lug(crate, side)
		await _clamp()
		assert_bool(_ship.is_carrying()).override_failure_message("side %d did not clamp" % side).is_true()
		assert_object(_ship.freight).is_same(crate)
		assert_vector(crate.lug_facing).is_equal(HoldCrate.LUG_SIDES[side])
		assert_str(_ship.state_machine.get_current_state_name()).is_equal("BoardedState")
		# The ship was drawn onto the Lug; the crate held still
		assert_vector(crate.global_position).is_equal_approx(at, Vector2.ONE * 1.0)
		var released := _ship.let_go()
		assert_object(released).is_same(crate)
		assert_object(crate.get_parent()).is_same(_interior)
		assert_str(_ship.state_machine.get_current_state_name()).is_equal("BoardedState")
		crate.free()


## The gate stone, in the middle of the room (open deck all round), clamps by each of the
## Lugs on its jagged faces and holds still while the ship is drawn on.
func test_the_gate_stone_clamps_by_each_face() -> void:
	for side in 4:
		var stone := _interior.add_container(HoldCrate.Kind.ARTIFACT, [Vector2i(5, 2), Vector2i(5, 3)])
		var at := stone.global_position
		_park_at_lug(stone, side)
		await _clamp()
		assert_bool(_ship.is_carrying()).override_failure_message("side %d did not clamp" % side).is_true()
		assert_object(_ship.freight).is_same(stone)
		assert_vector(stone.lug_facing).is_equal(HoldCrate.LUG_SIDES[side])
		assert_vector(stone.global_position).is_equal_approx(at, Vector2.ONE * 1.0)
		_ship.let_go()
		stone.free()


func test_a_big_can_clamps_and_tows() -> void:
	var can := _interior.add_container(HoldCrate.Kind.CAN, [Vector2i(4, 3), Vector2i(5, 3)])
	_park_at_lug(can, 1)  # its top
	await _clamp()
	assert_object(_ship.freight).is_same(can)
	# Pull it up a little: it comes with the ship
	var before := can.global_position
	BoardedState.place_ship(_ship, _ship.global_transform, Vector2(0, -60))
	await _step(20)
	assert_float(can.global_position.y).is_less(before.y - 10.0)


func test_no_container_budges_unclamped() -> void:
	for kind in [HoldCrate.Kind.CAN, HoldCrate.Kind.CRATE, HoldCrate.Kind.CREDIT]:
		var cells: Array[Vector2i] = [Vector2i(5, 3)]
		if kind == HoldCrate.Kind.CAN:
			cells.append(Vector2i(6, 3))
		var c := _interior.add_container(kind, cells)
		var at := c.global_position
		# Ram it from the left at speed
		BoardedState.place_ship(_ship, Transform2D(0.0, at + Vector2(-120, 0)))
		for i in 40:
			_ship.linear_velocity = Vector2(150, 0)
			await get_tree().physics_frame
		assert_vector(c.global_position).override_failure_message("%s moved" % c.label).is_equal(at)
		assert_float(_ship.global_position.x).is_less(at.x - c.size.x * 0.5)
		c.free()


func test_the_lip_stops_a_container_but_not_the_ship() -> void:
	# Cargo floor: columns 1-5; ship-only: 6-10
	_interior.add_cargo_area(Vector2i(1, 1), Vector2i(5, 5))
	var edge := _interior.to_global(Vector2(6 * TILE, 0)).x
	assert_bool(_interior.is_cargo(Vector2i(5, 3))).is_true()
	assert_bool(_interior.is_cargo(Vector2i(6, 3))).is_false()
	assert_int(_interior.lip_rects().size()).is_equal(1)  # one run down the cargo floor's edge
	# The ship flies straight over it
	BoardedState.place_ship(_ship, Transform2D(0.0, _center(Vector2i(4, 1))))
	for i in 60:
		_ship.linear_velocity = Vector2(150, 0)
		await get_tree().physics_frame
	assert_float(_ship.global_position.x).is_greater(edge + TILE)


func test_the_lip_stops_a_clamped_container_too() -> void:
	_interior.add_cargo_area(Vector2i(1, 1), Vector2i(5, 5))
	var edge := _interior.to_global(Vector2(6 * TILE, 0)).x
	var crate := _crate(Vector2i(3, 3))
	_park_at_lug(crate, 0)  # its left: the ship pushes it east
	await _clamp()
	assert_bool(_ship.is_carrying()).is_true()
	Input.action_press("thrust")
	await _step(150)
	Input.action_release("thrust")
	var front := crate.global_position.x + crate.size.x * 0.5
	assert_float(front).is_less_equal(edge + 1.0)
	assert_float(front).is_greater(edge - 10.0)


func test_laden_aboard_the_ship_does_not_turn() -> void:
	# In the open, nothing in the way: still no turn
	var crate := _crate(Vector2i(5, 3))
	_park_at_lug(crate, 0)
	await _clamp()
	assert_bool(_ship.is_carrying()).is_true()
	var heading := _ship.rotation
	for a in ["turn_left", "turn_right"]:
		Input.action_press(a)
		await _step(30)
		Input.action_release(a)
		assert_float(absf(angle_difference(heading, _ship.rotation))).override_failure_message(a).is_less(0.02)


## Clamped by its left Lug, a crate goes east and west (push, pull) and sideways too (strafe).
func test_a_load_moves_any_way_the_ship_flies() -> void:
	var crate := _crate(Vector2i(5, 3))
	_park_at_lug(crate, 0)
	await _clamp()
	assert_bool(_ship.is_carrying()).is_true()
	var at := crate.global_position
	# Strafing slides it across
	Input.action_press("strafe_right")
	await _step(40)
	Input.action_release("strafe_right")
	assert_float(absf(crate.global_position.y - at.y)).override_failure_message("strafe").is_greater(5.0)
	# Push: it goes east
	at = crate.global_position
	Input.action_press("thrust")
	await _step(60)
	Input.action_release("thrust")
	assert_float(crate.global_position.x).is_greater(at.x + 10.0)
	# Pull: it comes back west
	var pushed := crate.global_position.x
	Input.action_press("reverse_thrust")
	await _step(180)  # laden, it is slow to stop and come about
	Input.action_release("reverse_thrust")
	assert_float(crate.global_position.x).is_less(pushed - 10.0)


## A pushed load stops dead against a loose crate: the crate doesn't give.
func test_a_load_does_not_shove_another_crate() -> void:
	var crate := _crate(Vector2i(3, 3))
	var other := _crate(Vector2i(5, 3))
	var at := other.global_position
	_park_at_lug(crate, 0)
	await _clamp()
	Input.action_press("thrust")
	await _step(90)
	Input.action_release("thrust")
	assert_vector(other.global_position).is_equal(at)
	assert_float(crate.global_position.x + crate.size.x * 0.5).is_less_equal(at.x - other.size.x * 0.5 + 1.0)


func test_laden_speed_is_capped() -> void:
	var crate := _crate(Vector2i(2, 3))
	_park_at_lug(crate, 0)
	await _clamp()
	BoardedState.place_ship(_ship, _ship.global_transform, Vector2(300, 0))
	await _step(1)
	assert_float(_ship.linear_velocity.length()).is_less_equal(BoardedState.LADEN_SPEED + 0.5)
	assert_float(_ship.linear_velocity.length()).is_greater(BoardedState.LADEN_SPEED - 5.0)


func test_holding_action_lets_go_aboard() -> void:
	var crate := _crate(Vector2i(5, 3))
	_park_at_lug(crate, 0)
	await _clamp()
	assert_bool(_ship.is_carrying()).is_true()
	Input.action_press("action")
	await _step(int(CarryingState.RELEASE_HOLD * 60.0) + 10)
	Input.action_release("action")
	assert_bool(_ship.is_carrying()).is_false()
	assert_object(crate.get_parent()).is_same(_interior)
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("BoardedState")


func test_leaving_with_a_load_on_lets_go_of_it() -> void:
	var crate := _crate(Vector2i(5, 3))
	_park_at_lug(crate, 0)
	await _clamp()
	_ship.state_machine.change_state("FlyingState")
	assert_bool(_ship.is_carrying()).is_false()
	assert_object(crate.get_parent()).is_same(_interior)


## With a load on, the ship settles square to the hold, so a can that just
## fits a doorway goes through straight (BoardedState.squared_spin).
func test_a_laden_ship_settles_square_to_the_hold() -> void:
	var step := 1.0 / 60.0
	assert_float(BoardedState.squared_spin(0.0, step)).is_equal(0.0)
	assert_float(BoardedState.squared_spin(PI / 2.0, step)).is_equal_approx(0.0, 0.001)
	assert_float(BoardedState.squared_spin(0.1, step)).is_less(0.0)  # tilted on: eases back
	assert_float(BoardedState.squared_spin(PI / 2.0 - 0.1, step)).is_greater(0.0)
	assert_float(BoardedState.squared_spin(-PI + 0.05, step)).is_less(0.0)
	# It never overshoots in one step
	assert_float(absf(BoardedState.squared_spin(0.2, step) * step)).is_less_equal(0.2)
