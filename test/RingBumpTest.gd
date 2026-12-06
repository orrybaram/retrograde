extends GdUnitTestSuite

## Ring pieces are real bodies (PieceBody): the ship knocks them tumbling off and
## feels their weight, knocked pieces scatter the ones they hit, and only a very fast hit
## costs the Aux cell, a little - and never kills (#205).

var _world: Node2D
var _ship: Ship
var _piece: OrbitalNode


func before_test() -> void:
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_ship = auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	_ship.mass = 3.0  # as Main.tscn flies it
	_world.add_child(_ship)
	_ship.gs = auto_free(GameState.new()) as GameState  # the cell a hit costs
	_ship.global_position = Vector2(-300, 0)
	OrbitalNode._cached_ship = null
	_piece = ResourceNodePool.get_instance("Debris1", _world)
	_piece.global_position = Vector2.ZERO
	_piece.rotation = 0.0
	_piece._rotation_speed = 0.0
	await _frames(2)


func after_test() -> void:
	if is_instance_valid(_piece):
		ResourceNodePool.return_instance(_piece)
	OrbitalNode._cached_ship = null


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Fly the ship at `speed` straight at the piece until it has hit, and a little after.
func _ram(speed: float) -> void:
	_ship.global_position = Vector2(-60.0 - speed * 0.1, -10.0)
	_ship.linear_velocity = Vector2(speed, 0)
	await _frames(20)


func test_an_untouched_piece_holds_still() -> void:
	_piece._rotation_speed = 0.4
	_piece.body.left_position = Vector2.INF  # re-seat with its spin
	await _frames(2)
	var at := _piece.global_position
	await _frames(60)
	assert_vector(_piece.global_position).is_equal(at)
	assert_bool(_piece.body.knocked).is_false()
	# It turns its idle spin all the same
	assert_float(absf(_piece.rotation)).is_greater(0.2)


## A full-size slab outweighs the ship (11.25 against 3.0): it gets shoved off slowly and
## takes most of the ship's speed.
func test_a_moderate_hit_knocks_the_piece_off_and_the_ship_feels_it() -> void:
	await _ram(250.0)
	assert_bool(_piece.body.knocked).is_true()
	assert_float(_piece.body.linear_velocity.length()).is_between(20.0, 100.0)
	assert_float(_piece.global_position.length()).is_greater(1.0)
	assert_float(_ship.linear_velocity.x).is_between(250.0 * 0.05, 250.0 * 0.5)
	# Only the flight's own drain (a fraction of a second), no hit
	assert_float(_ship.gs.cell.left).is_greater(_ship.gs.cell.capacity - 1.0)


func test_a_very_fast_hit_costs_a_little_cell() -> void:
	await _ram(800.0)
	assert_bool(_piece.body.knocked).is_true()
	var lost := _ship.gs.cell.capacity - _ship.gs.cell.left - 1.0  # less the flight's own drain
	assert_float(lost).is_greater(0.0)
	assert_float(lost).is_less_equal((800.0 - PieceBody.KNOCK_DAMAGE_SPEED) * _ship.crash_damage_multiplier \
		* PieceBody.KNOCK_DAMAGE_SCALE * Ship.REPAIR_SECONDS_PER_POINT)


## However hard: a piece's knock is capped under Ship.FATAL_DAMAGE.
func test_a_ring_piece_never_kills_even_at_huge_speed() -> void:
	assert_bool(FlyingState.knock_can_kill(_piece.body, false)).is_false()
	var damage := FlyingState.knock_damage(_piece.body, 100000.0, _ship.damage_threshold, _ship.crash_damage_multiplier)
	assert_float(damage).is_greater_equal(Ship.FATAL_DAMAGE)
	_ship.take_damage(damage, FlyingState.knock_can_kill(_piece.body, false))
	assert_bool(_ship.is_gone()).is_false()
	assert_float(_ship.gs.cell.capacity - _ship.gs.cell.left).is_equal_approx(Ship.nonfatal_cap() * Ship.REPAIR_SECONDS_PER_POINT, 0.5)
	_ship._last_hit_time = -INF
	await _ram(3000.0)
	assert_bool(_ship.is_gone()).is_false()


func test_a_ring_piece_only_hurts_well_past_cruise_speed() -> void:
	assert_float(FlyingState.knock_threshold(_piece.body, _ship.damage_threshold)).is_greater(_ship.cruise_speed)
	assert_float(FlyingState.knock_damage_scale(_piece.body)).is_less(1.0)


func test_the_heaviest_scrap_slows_the_ship_without_stopping_it() -> void:
	ResourceNodePool.return_instance(_piece)
	_piece = ResourceNodePool.get_instance("Container", _world)
	_piece.global_position = Vector2.ZERO
	_piece.rotation = 0.0
	_piece._rotation_speed = 0.0
	await _frames(2)
	assert_float(_piece.body.mass).is_equal_approx(0.9, 0.001)
	_ship.global_position = Vector2(-80, 0)
	_ship.linear_velocity = Vector2(250, 0)
	await _frames(20)
	assert_bool(_piece.body.knocked).is_true()
	assert_float(_ship.linear_velocity.x).is_between(250.0 * 0.5, 250.0 * 0.9)
	# Only the flight's own drain (a fraction of a second), no hit
	assert_float(_ship.gs.cell.left).is_greater(_ship.gs.cell.capacity - 1.0)


func test_a_placed_piece_takes_its_body_along() -> void:
	await get_tree().physics_frame
	_piece.global_position = Vector2(400, 400)
	await _frames(3)
	assert_vector(_piece.global_position).is_equal(Vector2(400, 400))
	assert_vector(_piece.body.global_position).is_equal(Vector2(400, 400))


func test_a_knocked_piece_knocks_the_piece_it_runs_into() -> void:
	var other := ResourceNodePool.get_instance("Debris1", _world) as OrbitalNode
	other.global_position = Vector2(0, 400)
	other.rotation = 0.0
	other._rotation_speed = 0.0
	await _frames(3)
	_piece.body.knock()
	_piece.body.linear_velocity = Vector2(0, 300)
	await _frames(90)
	assert_bool(other.body.knocked).is_true()
	assert_float(other.global_position.y).is_greater(405.0)
	ResourceNodePool.return_instance(other)


func test_untouched_pieces_that_overlap_never_shove_each_other() -> void:
	var other := ResourceNodePool.get_instance("Debris1", _world) as OrbitalNode
	other.global_position = Vector2(10, 5)
	other.rotation = 0.0
	other._rotation_speed = 0.0
	await _frames(60)
	assert_bool(_piece.body.knocked).is_false()
	assert_bool(other.body.knocked).is_false()
	assert_vector(_piece.global_position).is_equal(Vector2.ZERO)
	assert_vector(other.global_position).is_equal(Vector2(10, 5))
	ResourceNodePool.return_instance(other)
