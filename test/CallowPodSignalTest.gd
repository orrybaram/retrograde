extends GdUnitTestSuite


var _gs: GameState


func before_test() -> void:
	RobotRadio.reset()
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


func after_test() -> void:
	Freight.clear_all(get_tree())
	RobotRadio.reset()


func _pod(descent := false) -> CallowPod:
	var sun := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	sun.name = "Sun"
	sun.enable_orbiting = false
	add_child(sun)
	var veld := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	veld.name = "Veld"
	veld.radius = 2400.0
	veld.enable_orbiting = false
	veld.descent_enabled = descent
	sun.add_child(veld)
	var pod := auto_free(CallowPod.new()) as CallowPod
	veld.add_child(pod)
	return pod


func _list(pod: CallowPod) -> Array[MinimapTarget]:
	return [CallowPodMinimapTarget.new(pod)] as Array[MinimapTarget]


func test_nothing_on_the_chart_until_the_crew_mention_it() -> void:
	var list := _list(_pod())
	RobotRadio.mark_seen(CrewChatter.TOW_KEY)
	assert_array(Minimap.search_areas_of(list, _gs.progress)).is_empty()
	RobotRadio.mark_seen(CrewChatter.POD_RUMOUR_KEY)
	assert_int(Minimap.search_areas_of(list, _gs.progress).size()).is_equal(1)
	assert_array(Minimap.located_of(list, _gs.progress)).is_empty()


func test_once_seen_it_is_a_named_mark_even_emptied() -> void:
	var pod := _pod()
	var list := _list(pod)
	RobotRadio.mark_seen(CrewChatter.POD_RUMOUR_KEY)
	_gs.progress.mark(Progress.PINPOINTED, CallowPodMinimapTarget.KEY)
	assert_array(Minimap.search_areas_of(list, _gs.progress)).is_empty()
	_gs.progress.flag(Progress.SEEDS_FOUND)
	var marks := Minimap.located_of(list, _gs.progress)
	assert_int(marks.size()).is_equal(1)
	assert_str(marks[0]["label"]).is_equal("STORES POD")
	assert_vector(marks[0]["position"]).is_equal_approx(pod.global_position, Vector2(0.5, 0.5))


func test_no_search_for_a_pod_already_emptied() -> void:
	var list := _list(_pod())
	RobotRadio.mark_seen(CrewChatter.POD_RUMOUR_KEY)
	_gs.progress.flag(Progress.SEEDS_FOUND)
	assert_array(Minimap.search_areas_of(list, _gs.progress)).is_empty()


func test_from_velds_orbit_the_chart_keeps_it_where_it_was() -> void:
	var pod := _pod(true)
	await await_idle_frame()
	await await_idle_frame()
	RobotRadio.mark_seen(CrewChatter.POD_RUMOUR_KEY)
	var list := _list(pod)
	var was: Vector2 = Minimap.search_areas_of(list, _gs.progress)[0]["center"]
	assert_bool(list[0].hidden_by_layer()).is_false()
	assert_vector(pod.chart_position()).is_equal_approx(pod.global_position, Vector2(0.5, 0.5))
	var descent := pod.parent_planet.get_node("Descent") as PlanetDescent
	descent._set_layer(PlanetDescent.Layer.ORBIT)
	assert_float(pod.position.length()).is_greater(6000.0)
	var area: Dictionary = Minimap.search_areas_of(list, _gs.progress)[0]
	assert_vector(area["center"]).is_equal_approx(was, Vector2(0.5, 0.5))
	assert_bool(list[0].hidden_by_layer()).override_failure_message("no echo, no sighting from orbit").is_true()
	var waypoint := SystemMap.search_waypoint(area, area["center"])
	descent._set_layer(PlanetDescent.Layer.FAR)
	assert_vector(waypoint.get_position()).override_failure_message("set from orbit, right after it").is_equal_approx(was, Vector2(0.5, 0.5))


func test_seen_before_anyone_mentions_it_it_goes_on_the_chart_by_name() -> void:
	var pod := _pod()
	var minimap := auto_free(Minimap.new()) as Minimap
	add_child(minimap)
	minimap.set_process(false)
	minimap.targets = _list(pod)
	minimap.pinpoint(Rect2(pod.global_position + Vector2(5000, 0), Vector2(100, 100)))
	assert_array(minimap.located()).is_empty()
	minimap.pinpoint(Rect2(pod.global_position - Vector2(200, 200), Vector2(400, 400)))
	assert_str(minimap.located()[0]["label"]).is_equal("STORES POD")
	assert_array(minimap.search_areas()).is_empty()
