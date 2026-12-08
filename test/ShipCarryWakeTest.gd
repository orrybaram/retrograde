extends GdUnitTestSuite

## The exhaust trails are drawn in their own frame (ExhaustWake): it stands still in the world
## and never turns, so a trail is left where it was blown and doesn't swing round as the ship
## spins. A planet's layer carrying the ship (PlanetDescent.put_ship) shifts the frame the same
## way, so rising out of orbit the ship never overtakes its own trail.

var _ship: Ship


func before_test() -> void:
	_ship = auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(_ship)
	_ship.global_position = Vector2(500, 300)
	_ship.wake.origin = Vector2(100, 100)


func _jets() -> Array[GPUParticles2D]:
	return [_ship.thruster_particles, _ship.boost_particles, _ship.side_thruster_particles]


func test_each_exhaust_draws_through_a_twin_in_the_wake() -> void:
	for p in _jets():
		var twin := _ship.wake.twins[p]
		assert_object(twin.get_parent()).is_same(_ship.wake)
		assert_bool(twin.local_coords).is_true()
		assert_float(p.amount_ratio).is_equal(0.0)


func test_the_wake_is_drawn_beneath_the_hull() -> void:
	assert_int(_ship.wake.get_index()).is_less(_ship.get_node("Body").get_index())


func test_the_frame_stands_still_and_never_turns_as_the_ship_flies() -> void:
	_ship.global_position = Vector2(900, -200)
	_ship.global_rotation = 1.3
	_ship.wake.sync()
	assert_vector(_ship.wake.global_position).is_equal_approx(Vector2(100, 100), Vector2.ONE * 0.01)
	assert_float(_ship.wake.global_rotation).is_equal_approx(0.0, 0.0001)


func test_a_carry_shifts_the_frame_with_the_ship() -> void:
	_ship.carried(Vector2(-40, 25))
	_ship.wake.sync()
	assert_vector(_ship.wake.global_position).is_equal_approx(Vector2(60, 125), Vector2.ONE * 0.01)


func test_the_twin_blows_from_the_nozzle_the_way_the_ship_points() -> void:
	var jet := _ship.thruster_particles
	jet.emitting = true
	(jet.process_material as ParticleProcessMaterial).direction = Vector3(-1, 0, 0)
	_ship.global_rotation = PI / 2.0  # nose down the screen: the jet blows up it
	_ship.wake.sync()
	var twin := _ship.wake.twins[jet]
	var m := twin.process_material as ParticleProcessMaterial
	assert_vector(Vector2(m.direction.x, m.direction.y)).is_equal_approx(Vector2(0, -1), Vector2.ONE * 0.001)
	var nozzle := jet.global_position - _ship.wake.origin
	assert_vector(Vector2(m.emission_shape_offset.x, m.emission_shape_offset.y)).is_equal_approx(nozzle, Vector2.ONE * 0.01)
	assert_bool(twin.emitting).is_true()
	# The frame is far off: the twin is drawn round the nozzle, not culled round the frame
	assert_bool(twin.visibility_rect.has_point(nozzle)).is_true()


func test_the_twin_takes_the_rest_of_how_the_exhaust_is_set() -> void:
	var jet := _ship.boost_particles
	var src := jet.process_material as ParticleProcessMaterial
	src.initial_velocity_max = 777.0
	src.color = Color.RED
	jet.lifetime = 0.5
	_ship.wake.sync()
	var twin := _ship.wake.twins[jet]
	var m := twin.process_material as ParticleProcessMaterial
	assert_float(m.initial_velocity_max).is_equal(777.0)
	assert_object(m.color).is_equal(Color.RED)
	assert_float(twin.lifetime).is_equal(0.5)
	jet.emitting = false
	_ship.wake.sync()
	assert_bool(twin.emitting).is_false()
