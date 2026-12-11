extends GdUnitTestSuite

## Turning against a static wall never flings the ship off it (FlyingState.wall_turn_velocity).

const UP: Array[Vector2] = [Vector2(0, -1)]  # a floor below: its normal points up into the ship

func test_a_ship_at_rest_keeps_none_of_the_push() -> void:
	var v := FlyingState.wall_turn_velocity(Vector2(10, -20), Vector2.ZERO, UP)
	assert_vector(v).is_equal(Vector2.ZERO)

func test_a_wall_still_stops_a_ship_flying_into_it() -> void:
	var v := FlyingState.wall_turn_velocity(Vector2(50, 0), Vector2(50, 80), UP)
	assert_vector(v).is_equal(Vector2(50, 0))

func test_sliding_along_a_wall_gains_no_speed() -> void:
	var v := FlyingState.wall_turn_velocity(Vector2(70, -15), Vector2(40, 0), UP)
	assert_float(v.y).is_equal_approx(0.0, 0.001)
	assert_float(v.length()).is_less_equal(40.0 + 0.001)

func test_a_ship_already_leaving_keeps_leaving_no_faster() -> void:
	var v := FlyingState.wall_turn_velocity(Vector2(0, -60), Vector2(0, -20), UP)
	assert_vector(v).is_equal_approx(Vector2(0, -20), Vector2(0.001, 0.001))

func test_a_corner_holds_on_both_walls() -> void:
	var corner: Array[Vector2] = [Vector2(0, -1), Vector2(-1, 0)]
	var v := FlyingState.wall_turn_velocity(Vector2(-30, -30), Vector2.ZERO, corner)
	assert_vector(v).is_equal(Vector2.ZERO)
