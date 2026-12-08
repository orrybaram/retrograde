extends GdUnitTestSuite

## A planet's layer carrying the ship (PlanetDescent.put_ship, rising out of orbit or sinking
## in) moves it across the world under its own exhaust. While the carry lasts each exhaust's
## twin, in the ship's own space, burns in its place, so the trail stays behind the ship; the
## hand-over never restarts either, so neither trail is cut off.

var _ship: Ship


func before_test() -> void:
	_ship = auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(_ship)


func _jets() -> Array[GPUParticles2D]:
	return [_ship.thruster_particles, _ship.boost_particles, _ship.side_thruster_particles]


func test_every_exhaust_has_a_twin_in_the_ships_own_space() -> void:
	for p in _jets():
		var twin := _ship._twins[p]
		assert_bool(p.local_coords).is_false()
		assert_bool(twin.local_coords).is_true()
		assert_object(twin.get_parent()).is_same(_ship)


func test_the_twin_burns_while_the_ship_is_carried() -> void:
	var jet := _ship.thruster_particles
	var twin := _ship._twins[jet]
	jet.emitting = true
	_ship._follow_carry(0.016)
	assert_float(jet.amount_ratio).is_equal(1.0)
	assert_float(twin.amount_ratio).is_equal(0.0)
	_ship.carried()
	_ship._follow_carry(0.016)
	assert_float(jet.amount_ratio).is_equal(0.0)
	assert_float(twin.amount_ratio).is_equal(1.0)
	# Both still burning: nothing restarted, the world one just stops making particles
	assert_bool(jet.emitting).is_true()
	assert_bool(twin.emitting).is_true()


func test_the_twin_follows_how_the_exhaust_is_steered() -> void:
	var jet := _ship.side_thruster_particles
	jet.position = Vector2(0, -7)
	jet.emitting = true
	_ship._follow_carry(0.016)
	var twin := _ship._twins[jet]
	assert_vector(twin.position).is_equal(Vector2(0, -7))
	assert_object(twin.process_material).is_same(jet.process_material)
	assert_bool(twin.emitting).is_true()


func test_the_trail_left_in_the_world_fades_while_carried_and_is_back_after() -> void:
	var jet := _ship.thruster_particles
	_ship.carried()
	_ship._follow_carry(Ship.WAKE_FADE / 2.0)
	assert_float(jet.self_modulate.a).is_equal_approx(0.5, 0.01)
	_ship._follow_carry(Ship.WAKE_FADE)
	assert_float(jet.self_modulate.a).is_equal(0.0)
	_ship._carried_at = Engine.get_physics_frames() - Ship.CARRY_FRAMES - 1
	_ship._follow_carry(0.016)
	assert_float(jet.self_modulate.a).is_equal(1.0)
	assert_float(jet.amount_ratio).is_equal(1.0)
	assert_float(_ship._twins[jet].amount_ratio).is_equal(0.0)


func test_a_carry_a_frame_or_two_old_still_counts() -> void:
	_ship._carried_at = Engine.get_physics_frames() - Ship.CARRY_FRAMES
	assert_bool(_ship.is_carried()).is_true()
	_ship._carried_at -= 1
	assert_bool(_ship.is_carried()).is_false()
