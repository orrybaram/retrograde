extends GdUnitTestSuite


var _rook: Planet
var _visual: PlanetVisual
var _wreck: MallowWreck


func before_test() -> void:
	_rook = auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	_rook.planet_name = "Test"
	_rook.planet_type = Planet.PlanetType.BARREN
	_rook.radius = 1600.0
	_rook.enable_orbiting = false
	_rook.surface = load("res://assets/planets/rook_surface.tres")
	add_child(_rook)
	_visual = _rook.get_node("PlanetVisual") as PlanetVisual
	_wreck = MallowWreck.new()
	_rook.add_child(_wreck)


func _face(turn: float) -> void:
	_visual._turn = turn
	_visual._sync_surface_disc(_rook.radius)
	_wreck._follow()


func test_rook_carries_the_wreck_and_the_stern() -> void:
	var scene: Node = (load("res://scenes/HomeSystem.tscn") as PackedScene).instantiate()
	assert_object(scene.get_node("Sun/Veld/Rook/MallowWreck")).is_instanceof(MallowWreck)
	assert_object(scene.get_node("Sun/Veld/Rook/MallowStern")).is_instanceof(MallowStern)
	scene.free()


func test_the_wreck_keeps_to_its_crater_all_the_way_round() -> void:
	for i in 12:
		var turn := TAU * i / 12.0
		_face(turn)
		for hull in _wreck.halves:
			# Undo the turn as PlanetSurface.gdshader does: the same spot on the map every time
			var p: Vector3 = hull._g(0, 0) / hull.ground
			var q := Vector3(p.x * cos(turn) - p.z * sin(turn), p.y, p.x * sin(turn) + p.z * cos(turn))
			assert_float(angle_difference(atan2(q.x, q.z), MallowWreck.LON)).is_equal_approx(0.0, 0.001)
			assert_float(asin(q.y)).is_equal_approx(MallowWreck.LAT, 0.001)


func test_the_wreck_waits_for_the_surface_to_be_drawn_again() -> void:
	_face(1.0)
	_visual._turn = 2.0
	_wreck._follow()
	assert_float(_wreck.halves[0].turn).is_equal_approx(1.0, 0.0001)
	_visual._sync_surface_disc(_rook.radius)
	_wreck._follow()
	assert_float(_wreck.halves[0].turn).is_equal_approx(2.0, 0.0001)


func test_the_wreck_grows_with_rook() -> void:
	_rook.set_size_scale(0.5)
	_wreck._follow()
	assert_vector(_wreck.scale).is_equal_approx(Vector2.ONE * 0.5 * MallowWreck.SIZE, Vector2(0.001, 0.001))
	assert_float(_wreck.halves[0].ground * _wreck.scale.x).is_equal_approx(_rook.radius, 0.01)


func test_ships_pass_in_front_of_the_part_past_the_edge() -> void:
	assert_int(PlanetDescent.ORBIT_Z + _wreck.halves[0].z_index).is_less(0)
	assert_int(PlanetDescent.ORBIT_Z + _wreck.halves[1].z_index).is_greater(1)


func test_the_stern_rides_the_ring() -> void:
	var stern := MallowStern.new()
	_rook.add_child(stern)
	assert_float(stern.position.length()).is_equal_approx(_rook.radius * MallowStern.ORBIT_RADII, 0.1)
	_rook.set_size_scale(0.25)
	stern._physics_process(0.016)
	assert_float(stern.position.length()).is_equal_approx(_rook.radius * MallowStern.ORBIT_RADII, 0.1)


func test_nothing_round_the_back_is_drawn_over_rooks_face() -> void:
	assert_bool(_wreck.halves[0].over).is_false()
	assert_bool(_wreck.halves[1].over).is_true()
	var back := [Vector3(0, 0, -5), Vector3(10, 0, -5), Vector3(10, 10, -1)]
	assert_array(MallowHull.in_front(back, true)).is_empty()
	var across := [Vector3(0, 0, -10), Vector3(10, 0, -10), Vector3(10, 10, 10), Vector3(0, 10, 10)]
	var cut := MallowHull.in_front(across, true)
	assert_int(cut.size()).is_equal(4)
	for p: Vector3 in cut:
		assert_float(p.z).is_greater_equal(0.0)
		assert_float(p.y).is_greater_equal(5.0)
	assert_array(MallowHull.in_front([Vector3(0, 0, 4), Vector3(8, 0, -4)], false)).is_equal([Vector3(0, 0, 4), Vector3(4, 0, 0)])


func test_the_glow_goes_behind_her_only_where_she_stands_past_the_edge() -> void:
	_face(PI / 2 - MallowWreck.LON)
	var at_her := Vector2(cos(MallowWreck.LAT), sin(MallowWreck.LAT)).angle()
	assert_float(_visual.behind_at(at_her)).is_equal_approx(1.0, 0.001)
	for away: float in [-PI / 2, PI, -PI / 4]:
		assert_float(_visual.behind_at(away)).is_equal(0.0)
	_face(-PI / 2 - MallowWreck.LON)
	assert_float(_visual.behind_at(PI - at_her)).is_equal_approx(1.0, 0.001)
	assert_float(_visual.behind_at(at_her - 0.3)).is_equal(0.0)
	for hidden: float in [0.0, PI]:
		_face(hidden - MallowWreck.LON)
		for i in 16:
			assert_float(_visual.behind_at(TAU * i / 16.0)).is_equal(0.0)


func test_the_parted_glow_adds_up_to_the_whole() -> void:
	for alpha: float in [0.1, 0.4, 0.75]:
		for behind: float in [0.0, 0.3, 0.5, 1.0]:
			var over := PlanetVisual.parted_alpha(alpha, behind, false)
			var under := PlanetVisual.parted_alpha(alpha, behind, true)
			assert_float(1.0 - (1.0 - over) * (1.0 - under)).is_equal_approx(alpha, 0.0001)
