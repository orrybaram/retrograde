extends GdUnitTestSuite

## A block the magnet pulls in but that is wedged on debris short of the nose (MagnetSnag):
## the magnet set the block going at the ship's speed plus the pull every step, so it shoved
## the debris into the ship, and the ship sped up without end. Now a pull that stops closing
## lets go: the ship keeps the nudge of the block landing on the debris, and no more.

var _world: Node2D
var _ship: Ship


func before_test() -> void:
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	_world.add_child(_ship)
	_ship.get_node("HarvestCone").free()
	# The game's ship weighs 3 (Main.tscn); the bare scene's is a placeholder
	_ship.mass = 3.0
	_ship.base_mass = 3.0
	_ship.update_mass()
	await get_tree().process_frame


func after_test() -> void:
	Input.action_release("action")
	Freight.clear_all(get_tree())
	if is_instance_valid(_ship):
		_ship.free()


## A heavy slab of loose debris: a free box `size` px at `at`. Frozen, it is fixed in place.
func _slab(at: Vector2, size: Vector2, m := 11.0, frozen := false) -> RigidBody2D:
	var b := RigidBody2D.new()
	b.gravity_scale = 0.0
	b.mass = m
	b.freeze = frozen
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = size
	cs.shape = r
	b.add_child(cs)
	b.global_position = at
	_world.add_child(b)
	return b


## Hold `action` for `steps` physics steps (armed, as after letting it up), or until the
## ship carries `stop_on` (when given).
func _hold(steps: int, stop_on: Freight = null) -> void:
	Input.action_press("action")
	(_ship.state_machine.current_state as FlyingState)._action_armed = true
	for i in steps:
		if stop_on and _ship.freight == stop_on:
			break
		await get_tree().physics_frame
	Input.action_release("action")


# --- the tracker ---

func test_a_pull_that_keeps_closing_never_snags() -> void:
	var s := MagnetSnag.new()
	var gap := 25.0
	for i in 120:
		assert_bool(s.stuck(gap, 0.0, 1.0 / 60.0)).is_false()
		gap = maxf(gap - 20.0 / 60.0, 0.0) if gap > 3.0 else gap
		if gap <= 3.0:
			break

func test_turning_the_last_bit_counts_as_headway() -> void:
	var s := MagnetSnag.new()
	var turn := 0.5
	while turn > Freight.SEAT_ANGLE:
		assert_bool(s.stuck(2.0, turn, 1.0 / 60.0)).is_false()
		turn -= minf(turn * Freight.MAGNET_GAIN, Freight.MAGNET_SPIN) / 60.0

func test_a_pull_that_stops_closing_snags() -> void:
	var s := MagnetSnag.new()
	var stuck := false
	for i in 30:
		stuck = s.stuck(10.0, 0.0, 1.0 / 60.0)
		if stuck:
			break
	assert_bool(stuck).is_true()

func test_reset_forgets_the_last_pull() -> void:
	var s := MagnetSnag.new()
	s.stuck(1.0, 0.0, 1.0 / 60.0)
	s.reset()
	assert_bool(s.stuck(10.0, 0.0, 1.0)).is_false()

# --- in flight ---

func test_a_block_wedged_on_something_fixed_lets_go_and_the_ship_stays_put() -> void:
	var nose := _ship.to_global(Ship.NOSE)
	var b := ScrapBlock.make(10, false)
	_world.add_child(b)
	b.global_position = nose + Vector2(22.0 - ScrapBlock.LUG.x, 0.0)
	# A fixed slab between the nose and the block's Lug: the block can't come
	_slab(nose + Vector2(11.0, 0.0), Vector2(14, 40), 11.0, true)
	await get_tree().physics_frame
	var flying := _ship.state_machine.current_state as FlyingState
	assert_object(flying.freight_in_reach()).is_same(b)
	await _hold(180)
	assert_float(_ship.linear_velocity.length()).override_failure_message(
		"the wedged block shoved the ship to %.0f px/s" % _ship.linear_velocity.length()).is_less(100.0)
	assert_bool(_ship.is_carrying()).is_false()
	assert_float(flying.magnet_progress()).is_equal(0.0)

## Loose debris between the nose and the block was pressed into the ship: each step the
## magnet set the block going at the ship's speed plus the pull, so the ship sped backwards
## ever faster. The pulled block passes through loose debris instead.
func test_a_block_behind_loose_debris_comes_through_it_without_shoving_the_ship() -> void:
	for m in [0.5, 11.0]:
		var nose := _ship.to_global(Ship.NOSE)
		var b := ScrapBlock.make(10, false)
		_world.add_child(b)
		b.global_position = nose + Vector2(22.0 - ScrapBlock.LUG.x, 0.0)
		var slab := _slab(nose + Vector2(11.0, 0.0), Vector2(14, 40), m)
		await get_tree().physics_frame
		var peak := 0.0
		Input.action_press("action")
		(_ship.state_machine.current_state as FlyingState)._action_armed = true
		for i in 120:
			peak = maxf(peak, _ship.linear_velocity.length())
			await get_tree().physics_frame
		Input.action_release("action")
		assert_float(peak).override_failure_message(
			"debris of mass %.1f shoved the ship to %.0f px/s" % [m, peak]).is_less(20.0)
		assert_object(_ship.freight).is_same(b)
		_ship.let_go()
		_ship.linear_velocity = Vector2.ZERO
		slab.free()
		b.free()
		await get_tree().physics_frame

func test_a_clear_block_still_comes_onto_the_nose() -> void:
	var nose := _ship.to_global(Ship.NOSE)
	var b := ScrapBlock.make(10, false)
	_world.add_child(b)
	b.global_position = nose + Vector2(22.0 - ScrapBlock.LUG.x, 0.0)
	await get_tree().physics_frame
	await _hold(180, b)
	assert_bool(_ship.is_carrying()).is_true()
	assert_object(_ship.freight).is_same(b)

func test_hitching_a_block_wedged_on_something_fixed_lets_go_too() -> void:
	var held := ScrapBlock.make(10, false)
	_world.add_child(held)
	assert_bool(_ship.carry(held, true)).is_true()
	await get_tree().physics_frame
	var front := _ship.to_global(_ship.stack_front())
	var b := ScrapBlock.make(20, false)
	_world.add_child(b)
	b.global_rotation = _ship.global_rotation
	b.global_position = front + Vector2(22.0 - ScrapBlock.LUG.x, 0.0)
	_slab(front + Vector2(11.0, 0.0), Vector2(14, 40), 11.0, true)
	await get_tree().physics_frame
	assert_object((_ship.state_machine.current_state as CarryingState).hitch_in_reach()).is_same(b)
	await _hold(180)
	assert_float(_ship.linear_velocity.length()).override_failure_message(
		"the wedged block shoved the ship to %.0f px/s" % _ship.linear_velocity.length()).is_less(100.0)
	assert_array(_ship.stack).is_empty()
	assert_bool(_ship.is_carrying()).override_failure_message("a snagged hitch never lets go of the load").is_true()
