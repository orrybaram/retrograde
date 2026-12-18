extends GdUnitTestSuite


class Heard extends MinimapTarget:
	var at := Vector2.ZERO
	var key := "heard"
	var radius := 3000.0
	var visible := true

	func get_minimap_position() -> Vector2:
		return at

	func is_minimap_visible() -> bool:
		return visible

	func search_radius() -> float:
		return radius

	func search_key() -> String:
		return key


var _gs: GameState


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


func _heard(at := Vector2.ZERO, key := "heard") -> Heard:
	var target := Heard.new()
	target.at = at
	target.key = key
	return target


func _list(target: MinimapTarget) -> Array[MinimapTarget]:
	var list: Array[MinimapTarget] = [target]
	return list


func test_the_offset_is_a_fixed_hash_of_the_key() -> void:
	for key in ["fuel_tank", "solar_array", "dorsal_arm", "solar_array_2", "hauler_Sun/Veld", "x"]:
		var offset := MinimapTarget.search_offset(key, 3000.0)
		assert_vector(MinimapTarget.search_offset(key, 3000.0)).is_equal(offset)
		assert_float(offset.length()).is_between(0.25 * 3000.0 - 0.01, 0.7 * 3000.0 + 0.01)


func test_different_keys_get_different_offsets() -> void:
	assert_vector(MinimapTarget.search_offset("fuel_tank", 3000.0)) \
		.is_not_equal(MinimapTarget.search_offset("solar_array", 3000.0))


func test_the_offset_never_rolls_the_shared_dice() -> void:
	var state := RNG.rng.state
	MinimapTarget.search_offset("fuel_tank", 3000.0)
	assert_int(RNG.rng.state).is_equal(state)


func test_the_area_holds_the_thing_off_its_centre() -> void:
	var target := _heard(Vector2(12000, -4000), "fuel_tank")
	var areas := Minimap.search_areas_of(_list(target), _gs.progress)
	assert_int(areas.size()).is_equal(1)
	var center: Vector2 = areas[0]["center"]
	assert_float(areas[0]["radius"]).is_equal(3000.0)
	assert_str(areas[0]["key"]).is_equal("fuel_tank")
	assert_bool(center.distance_to(target.at) < 3000.0).is_true()
	assert_bool(center.distance_to(target.at) > 0.0).is_true()


func test_the_area_follows_the_thing_when_the_day_turns() -> void:
	var target := _heard(Vector2(12000, -4000), "fuel_tank")
	var offset := MinimapTarget.search_offset("fuel_tank", 3000.0)
	target.at = Vector2(9000, 6500)
	var areas := Minimap.search_areas_of(_list(target), _gs.progress)
	assert_vector(areas[0]["center"]).is_equal(Vector2(9000, 6500) + offset)


func test_a_pinpointed_area_is_gone() -> void:
	var target := _heard()
	_gs.progress.mark(Progress.PINPOINTED, target.key)
	assert_array(Minimap.search_areas_of(_list(target), _gs.progress)).is_empty()


func test_an_area_goes_with_the_thing() -> void:
	var target := _heard()
	target.visible = false
	assert_array(Minimap.search_areas_of(_list(target), _gs.progress)).is_empty()


func test_sections_and_the_wreck_are_searched_for_and_derelicts_are_not() -> void:
	assert_float(SectionMinimapTarget.new(null).search_radius()).is_equal(2250.0)
	assert_float(HaulerWreckMinimapTarget.new(null).search_radius()).is_equal(2250.0)
	assert_float(DerelictMinimapTarget.new(null).search_radius()).is_equal(0.0)
	assert_float(MinimapTarget.new().search_radius()).is_equal(0.0)
	var derelict: Array[MinimapTarget] = [DerelictMinimapTarget.new(null)]
	assert_array(Minimap.search_areas_of(derelict, _gs.progress)).is_empty()


func test_the_camera_view_pinpoints_for_good() -> void:
	var minimap := auto_free(Minimap.new()) as Minimap
	add_child(minimap)
	minimap.set_process(false)
	var target := _heard(Vector2(5000, 0), "fuel_tank")
	minimap.register_target(target)

	minimap.pinpoint(Rect2(4000, 400, 2000, 1000))
	assert_int(minimap.search_areas().size()).is_equal(1)
	assert_bool(_gs.progress.holds(Progress.PINPOINTED, "fuel_tank")).is_false()

	minimap.pinpoint(Rect2(4000, -500, 2000, 1000))
	assert_bool(_gs.progress.holds(Progress.PINPOINTED, "fuel_tank")).is_true()
	minimap.pinpoint(Rect2(-1000, -500, 2000, 1000))
	assert_array(minimap.search_areas()).is_empty()


func test_a_seen_thing_is_located_on_the_chart() -> void:
	var target := _heard(Vector2(5000, 0), "fuel_tank")
	assert_array(Minimap.located_of(_list(target), _gs.progress)).is_empty()
	_gs.progress.mark(Progress.PINPOINTED, "fuel_tank")
	var marks := Minimap.located_of(_list(target), _gs.progress)
	assert_int(marks.size()).is_equal(1)
	assert_vector(marks[0]["position"]).is_equal(Vector2(5000, 0))
	assert_str(marks[0]["label"]).is_equal("CONTACT")
	target.at = Vector2(7000, 100)
	assert_vector(Minimap.located_of(_list(target), _gs.progress)[0]["position"]).is_equal(Vector2(7000, 100))


func test_the_mark_goes_once_out_of_play() -> void:
	var target := _heard()
	_gs.progress.mark(Progress.PINPOINTED, target.key)
	target.visible = false
	assert_array(Minimap.located_of(_list(target), _gs.progress)).is_empty()


func test_the_mark_snaps_to_an_area() -> void:
	var area := {"center": Vector2(1000, 0), "radius": 3000.0, "key": "k", "target": null}
	var areas: Array[Dictionary] = [area]
	var to_chart := func(world: Vector2) -> Vector2: return world * 0.1
	assert_dict(SystemMap.snap_area(areas, Vector2(100, 0), 0.1, to_chart)).is_equal(area)
	assert_dict(SystemMap.snap_area(areas, Vector2(150, 0), 0.1, to_chart)).is_equal(area)
	assert_dict(SystemMap.snap_area(areas, Vector2(170, 0), 0.1, to_chart)).is_empty()
	assert_dict(SystemMap.snap_area(areas, Vector2(1, 0) + Vector2(10, 0), 0.001,
		func(world: Vector2) -> Vector2: return world * 0.001)).is_equal(area)


class Riding extends Heard:
	var node: Node2D

	func get_minimap_position() -> Vector2:
		return node.global_position

	func get_minimap_node() -> Node2D:
		return node


func test_a_search_waypoint_rides_with_the_area_across_a_day() -> void:
	var thing: Node2D = auto_free(Node2D.new())
	add_child(thing)
	thing.global_position = Vector2(1000, 0)
	var target := Riding.new()
	target.node = thing
	var area: Dictionary = Minimap.search_areas_of(_list(target), _gs.progress)[0]
	var waypoint := SystemMap.search_waypoint(area, area["center"])
	assert_vector(waypoint.get_position()).is_equal(target.search_center())

	thing.global_position = Vector2(-4000, 2500)
	assert_vector(waypoint.get_position()).is_equal(target.search_center())
	assert_str(waypoint.get_label()).is_equal(SystemMap.SEARCH_WAYPOINT_LABEL)


func test_a_search_waypoint_is_reached_where_the_area_now_is() -> void:
	var thing: Node2D = auto_free(Node2D.new())
	add_child(thing)
	var target := Riding.new()
	target.node = thing
	var area: Dictionary = Minimap.search_areas_of(_list(target), _gs.progress)[0]
	var waypoint := SystemMap.search_waypoint(area, area["center"])
	var old_center: Vector2 = area["center"]
	thing.global_position = Vector2(20000, 0)
	assert_bool(NavSystem.waypoint_reached(waypoint, old_center)).is_false()
	assert_bool(NavSystem.waypoint_reached(waypoint, target.search_center())).is_true()


func test_a_search_waypoint_stays_put_once_its_thing_is_gone() -> void:
	var thing := Node2D.new()
	add_child(thing)
	thing.global_position = Vector2(500, 500)
	var target := Riding.new()
	target.node = thing
	var area: Dictionary = Minimap.search_areas_of(_list(target), _gs.progress)[0]
	var waypoint := SystemMap.search_waypoint(area, area["center"])
	var last := waypoint.get_position()
	thing.free()
	assert_vector(waypoint.get_position()).is_equal(last)
	assert_bool(waypoint.is_valid()).is_true()


func test_a_search_waypoint_without_a_node_is_fixed() -> void:
	var area: Dictionary = Minimap.search_areas_of(_list(_heard(Vector2(10, 10))), _gs.progress)[0]
	var waypoint := SystemMap.search_waypoint(area, area["center"])
	assert_object(waypoint).is_not_instanceof(SearchAreaTrackingTarget)
	assert_vector(waypoint.get_position()).is_equal(area["center"])
