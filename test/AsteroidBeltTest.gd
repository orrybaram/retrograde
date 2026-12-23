extends GdUnitTestSuite

var _belt: AsteroidBelt
var _ship: Ship


func before_test() -> void:
	_belt = auto_free(AsteroidBelt.new()) as AsteroidBelt
	add_child(_belt)
	_ship = auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(_ship)


func _put(at: Vector2, velocity := Vector2.ZERO) -> void:
	PhysicsServer2D.body_set_state(_ship.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, at))
	_ship.global_position = at
	_ship.linear_velocity = velocity


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func test_rocks_exist_only_near_a_ship_in_the_belt() -> void:
	_put(Vector2(240000.0, 0.0))
	await _frames(6)
	assert_int(_belt.rocks.size()).is_equal(0)
	_put(_belt.clear_spot(Vector2(203000.0, 0.0)))
	await _frames(6)
	assert_int(_belt.rocks.size()).is_greater(20)
	_put(Vector2(240000.0, 0.0))
	await _frames(6)
	assert_int(_belt.rocks.size()).is_equal(0)


func test_a_sliding_rock_reports_its_real_speed_to_the_damage_rule() -> void:
	_put(_belt.clear_spot(Vector2(203000.0, 0.0)))
	await _frames(12)
	for rock: BeltRock in _belt.rocks.values():
		var lane := _belt.layout.lanes[rock.key.x]
		assert_float(rock.linear_velocity.length()).is_equal_approx(absf(lane.slide), 4.0)


# Rams the nearest rock's middle at a set closing speed and returns the damage taken
func _ram(speed: float) -> float:
	var spot := _belt.clear_spot(Vector2(203000.0, 0.0))
	_put(spot)
	await _frames(6)
	var target: BeltRock = null
	for rock: BeltRock in _belt.rocks.values():
		if rock.art.reach() > 100.0 and (target == null or rock.global_position.distance_to(spot) < target.global_position.distance_to(spot)):
			target = rock
	var hits: Array[float] = [0.0]
	var note := func(amount: float, _share: float) -> void: hits[0] += amount
	EventBus.ship_damaged.connect(note)
	var way := spot.direction_to(target.global_position)
	var edge := target.art.edge_toward(target.global_transform.basis_xform_inv(-way))
	_put(target.global_position - way * (edge + 30.0), target.linear_velocity + way * speed)
	await _frames(ceili(60.0 * 50.0 / speed) + 20)
	EventBus.ship_damaged.disconnect(note)
	return hits[0]


func test_a_creeping_touch_does_no_harm() -> void:
	assert_float(await _ram(40.0)).is_equal(0.0)


func test_a_fast_hit_does() -> void:
	assert_float(await _ram(180.0)).is_greater(5.0)


func test_reaching_the_belt_puts_it_on_the_chart_for_good() -> void:
	var gs := auto_free(GameState.new()) as GameState
	gs.set_process(false)
	add_child(gs)
	_put(Vector2(BeltLayout.OUTER + 800.0, 0.0))
	await _frames(6)
	assert_bool(gs.progress.flagged(Progress.BELT_CHARTED)).is_false()
	_put(_belt.clear_spot(Vector2(BeltLayout.OUTER - 500.0, 0.0)))
	await _frames(6)
	assert_bool(gs.progress.flagged(Progress.BELT_CHARTED)).is_true()


func test_the_chart_rings_the_sun_with_dots() -> void:
	var dots := SystemMap.belt_dots(Vector2(400, 300), Rect2(0, 0, 800, 600), 0.0009)
	assert_int(dots.size()).is_greater(400)
	for at in dots:
		assert_float(at.distance_to(Vector2(400, 300))).is_between(BeltLayout.INNER * 0.0009 - 3.0, BeltLayout.OUTER * 0.0009 + 3.0)


func test_a_stray_flies_in_and_breaks_into_solid_pieces() -> void:
	var before := RNG.rng.state
	_put(_belt.clear_spot(Vector2(203000.0, 0.0)))
	await _frames(12)
	assert_bool(_belt.strays.send(_belt, _ship.global_position)).is_true()
	assert_float(_belt.strays.stray.global_position.distance_to(_ship.global_position)).is_greater(640.0)
	var at := [Vector2.INF]
	_belt.strays.broke.connect(func(spot: Vector2) -> void: at[0] = spot)
	for i in 420:
		await get_tree().physics_frame
		if at[0] != Vector2.INF:
			break
	assert_vector(at[0]).is_not_equal(Vector2.INF)
	assert_object(_belt.strays.stray).is_null()
	assert_int(_belt.strays.loose.size()).is_greater(4)
	assert_bool(_belt.strays.loose[0].freeze).is_false()
	assert_that(RNG.rng.state).is_equal(before)


func test_leaving_the_belt_clears_the_pieces() -> void:
	_put(_belt.clear_spot(Vector2(203000.0, 0.0)))
	await _frames(12)
	_belt.strays.send(_belt, _ship.global_position)
	_put(Vector2(240000.0, 0.0))
	await _frames(4)
	assert_int(_belt.strays.loose.size()).is_equal(0)


func test_the_scope_echoes_every_rock_and_shapes_only_the_big_ones() -> void:
	_put(_belt.clear_spot(Vector2(203000.0, 0.0)))
	await _frames(6)
	for rock: BeltRock in _belt.rocks.values():
		var target := BeltRockMinimapTarget.new(rock)
		assert_bool(target.is_minimap_visible()).is_true()
		assert_float(target.echo_world_radius()).is_greater(10.0)
		assert_bool(target.echo_outline().is_empty()).is_equal(rock.art.reach() < BeltRockMinimapTarget.SHAPED_ABOVE)
