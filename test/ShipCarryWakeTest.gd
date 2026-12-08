extends GdUnitTestSuite

## A planet's layer carrying the ship (PlanetDescent.put_ship, rising out of orbit or sinking
## in) moves it across the world under its own exhaust. While the carry lasts the exhausts ride
## in the ship's own space, so the trail stays behind it; once it stops they go back to the world.

var _ship: Ship


func before_test() -> void:
	_ship = auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(_ship)


func _jets() -> Array[GPUParticles2D]:
	return [_ship.thruster_particles, _ship.boost_particles, _ship.side_thruster_particles]


func test_the_exhaust_rides_with_the_ship_while_it_is_carried() -> void:
	for p in _jets():
		assert_bool(p.local_coords).is_false()
	_ship.carried()
	_ship._follow_carry()
	for p in _jets():
		assert_bool(p.local_coords).is_true()


func test_the_exhaust_goes_back_to_the_world_once_the_carry_stops() -> void:
	_ship.carried()
	_ship._follow_carry()
	_ship._carried_at = Engine.get_physics_frames() - Ship.CARRY_FRAMES - 1
	_ship._follow_carry()
	for p in _jets():
		assert_bool(p.local_coords).is_false()


func test_a_carry_a_frame_or_two_old_still_counts() -> void:
	_ship._carried_at = Engine.get_physics_frames() - Ship.CARRY_FRAMES
	assert_bool(_ship.is_carried()).is_true()
	_ship._carried_at -= 1
	assert_bool(_ship.is_carried()).is_false()
