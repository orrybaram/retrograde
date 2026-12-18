extends GdUnitTestSuite

const SCREEN := Vector2(533.0, 300.0)
const LAP := 48

var _system: Node2D
var _road: BuoyRoad
var _gs: GameState


func before_test() -> void:
	Calendar.reset()
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_system = auto_free(load("res://scenes/HomeSystem.tscn").instantiate()) as Node2D
	add_child(_system)
	await get_tree().process_frame
	_road = BuoyRoad.find(get_tree())


func after_test() -> void:
	Freight.clear_all(get_tree())
	Calendar.reset()


func _station() -> Node2D:
	return _system.get_node("Sun/Veld/Rook/SpaceStation") as Node2D


func _gate() -> Gate:
	return _system.get_node("Sun/Veld/Gate") as Gate


func test_the_road_holds_on_every_day_of_the_orbit() -> void:
	var veld := _system.get_node("Sun/Veld") as Planet
	var tallow := _system.get_node("Sun/Veld/BigDerelict") as Node2D
	for day in range(1, LAP + 1):
		Calendar.restore(day)
		_road.lay()
		var pairs := _road.pairs
		var why := "day %d" % day
		var ring := OrbitalMotion.body_position_on(_gate(), day)
		var home := Transform2D(_station().global_rotation, OrbitalMotion.body_position_on(_station(), day))
		var rook := OrbitalMotion.body_position_on(_system.get_node("Sun/Veld/Rook") as Node2D, day)
		var rock := ring + _gate().rock.position.rotated(_gate().global_rotation)
		var sees_ring := false
		for i in pairs.size():
			var at := pairs[i].origin
			for lamp: Vector2 in [at - pairs[i].y * BuoyRoad.LANE_HALF, at + pairs[i].y * BuoyRoad.LANE_HALF]:
				var hull := (home.affine_inverse() * lamp).abs()
				assert_bool(hull.x < 960.0 and hull.y < 290.0).override_failure_message("%s pair %d in SRV-7" % [why, i]).is_false()
				assert_float(lamp.distance_to(rock)).override_failure_message("%s pair %d in the boulder" % [why, i]).is_greater(GateRock.RADIUS + 30.0)
				assert_float(lamp.distance_to(ring)).override_failure_message("%s pair %d on the ring" % [why, i]).is_greater(Gate.RADIUS + Gate.RING_WIDTH / 2.0 + 40.0)
			var to_ring := (ring - at).abs() - Vector2.ONE * Gate.RADIUS
			sees_ring = sees_ring or (to_ring.x < SCREEN.x - 60.0 and to_ring.y < SCREEN.y - 60.0)
			assert_float(at.distance_to(OrbitalMotion.body_position_on(tallow, day))).override_failure_message("%s pair %d shows the TALLOW" % [why, i]).is_greater(2100.0)
			if i > 0:
				assert_float(at.distance_to(pairs[i - 1].origin)).override_failure_message("%s pair %d too far on" % [why, i]).is_less(SCREEN.y * 2.0 - 60.0)
		assert_bool(sees_ring).override_failure_message("%s: the ring on screen from the road" % why).is_true()
		var to_rook := INF
		for pair in pairs:
			to_rook = minf(to_rook, pair.origin.distance_to(rook))
		assert_float(to_rook).override_failure_message(why).is_less(1200.0)
		assert_float(pairs[-1].origin.distance_to(OrbitalMotion.body_position_on(veld, day))).override_failure_message(why).is_less(1100.0)


func test_red_is_on_the_left_heading_for_veld() -> void:
	_road.lay()
	var pair := _road.pairs[8]
	var ahead := pair.origin.direction_to(_road.pairs[9].origin)
	assert_float(ahead.dot(pair.x)).is_greater(0.7)
	assert_float(ahead.cross(-pair.y)).is_less(0.0)


func test_the_light_runs_toward_veld() -> void:
	assert_float(BuoyRoad.glow(0, 0.0)).is_equal(1.0)
	assert_float(BuoyRoad.glow(3, 3.0 / BuoyRoad.RUN_SPEED)).is_equal_approx(1.0, 0.001)
	assert_float(BuoyRoad.glow(3, 0.0)).is_equal(BuoyRoad.DIM)


func test_a_pair_goes_on_the_scope_once_it_has_been_near() -> void:
	_road.lay()
	var mark := BuoyMinimapTarget.new(_road, 4)
	assert_bool(mark.is_minimap_visible()).is_false()
	var ship := auto_free(Node2D.new()) as Node2D
	ship.add_to_group("ship")
	add_child(ship)
	ship.global_position = _road.pairs[4].origin
	_road._note_seen()
	assert_bool(mark.is_minimap_visible()).is_true()
	assert_bool(mark.is_charted()).is_false()
	assert_bool(BuoyMinimapTarget.new(_road, 12).is_minimap_visible()).is_false()
