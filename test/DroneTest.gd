extends GdUnitTestSuite

## The drone inside a derelict flies like the ship, scaled down: thrust along the nose,
## reverse brakes to a stop, a top speed and a gentle drag; a wall is a soft bounce.

const DT := 1.0 / 60.0

func _run(v: Vector2, seconds: float, thrust: bool, reverse := false, facing := 0.0) -> Vector2:
	for i in roundi(seconds / DT):
		v = Drone.step_velocity(v, facing, thrust, reverse, 0.0, DT)
	return v


func test_its_numbers() -> void:
	assert_float(Drone.RADIUS).is_equal(6.0)
	assert_float(Drone.THRUST).is_equal(240.0)
	assert_float(Drone.MAX_SPEED).is_equal(150.0)
	assert_float(Drone.TURN_SPEED).is_equal(3.6)
	assert_float(Drone.DAMPING).is_equal(0.55)
	assert_float(Drone.BOUNCE).is_equal(0.35)


func test_thrust_pushes_along_the_nose() -> void:
	var v := Drone.step_velocity(Vector2.ZERO, 0.0, true, false, 0.0, 0.1)
	assert_float(v.x).is_equal_approx(24.0 * exp(-0.055), 0.01)
	assert_float(v.y).is_equal_approx(0.0, 0.0001)
	var up := Drone.step_velocity(Vector2.ZERO, -PI / 2.0, true, false, 0.0, 0.1)
	assert_float(up.y).is_less(-22.0)


func test_it_tops_out() -> void:
	var v := _run(Vector2.ZERO, 5.0, true)
	assert_float(v.length()).is_equal_approx(Drone.MAX_SPEED, 0.01)


func test_reverse_brakes_to_a_stop_and_never_backs_up() -> void:
	var v := _run(Vector2(150, 0), 1.0, false, true)
	assert_vector(v).is_equal(Vector2.ZERO)
	v = _run(Vector2.ZERO, 0.5, false, true)
	assert_vector(v).is_equal(Vector2.ZERO)


func test_it_drifts_down_on_its_own() -> void:
	var v := _run(Vector2(100, 0), 1.0, false)
	assert_float(v.x).is_equal_approx(100.0 * exp(-0.55), 0.5)


func test_it_turns_at_its_rate() -> void:
	assert_float(Drone.step_turn(0.0, 1.0, 0.5)).is_equal_approx(1.8, 0.0001)
	assert_float(Drone.step_turn(0.0, -1.0, 1.0)).is_equal_approx(-3.6, 0.0001)
	assert_float(Drone.step_turn(1.0, 0.0, 1.0)).is_equal(1.0)


func test_a_wall_bounces_it_back_softly() -> void:
	# Into a wall facing up (normal -Y... the wall is below, its face points up)
	var v := Drone.bounce(Vector2(30, 100), Vector2.UP)
	assert_float(v.y).is_equal_approx(-35.0, 0.0001)
	assert_float(v.x).is_equal_approx(30.0, 0.0001)
	# Already leaving it: left alone
	assert_vector(Drone.bounce(Vector2(0, -10), Vector2.UP)).is_equal(Vector2(0, -10))


func test_it_carries_a_ping_with_the_normal_recharge() -> void:
	var d: Drone = auto_free(Drone.new())
	add_child(d)
	assert_object(d.sonar).is_not_null()
	assert_bool(d.sonar.sweep).is_true()
	d.sonar.charging = true
	d.sonar.fire()
	assert_bool(d.sonar.is_recharging()).is_true()


func test_it_knocks_softly_off_a_wall() -> void:
	var wall := StaticBody2D.new()
	wall.collision_layer = Drone.INTERIOR_LAYER
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(200, 20)
	shape.shape = rect
	wall.add_child(shape)
	wall.position = Vector2(0, 40)
	add_child(auto_free(wall))
	var d: Drone = auto_free(Drone.new())
	add_child(d)
	d.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	d.velocity = Vector2(0, 120)
	for i in 30:
		d._move(d.velocity * DT)
		if d.knocks > 0:
			break
	assert_int(d.knocks).is_equal(1)
	assert_float(d.velocity.y).is_equal_approx(-120.0 * Drone.BOUNCE, 0.5)
