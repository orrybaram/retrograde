extends GdUnitTestSuite


const ROOK_SURFACE := "res://assets/planets/rook_surface.tres"
const VELD_SURFACE := "res://assets/planets/veld_surface.tres"


func _planet(surface: PlanetSurface, r := 400.0) -> Planet:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.planet_name = "Test"
	planet.planet_type = Planet.PlanetType.BARREN
	planet.radius = r
	planet.enable_orbiting = false
	planet.surface = surface
	add_child(planet)
	return planet


func _visual(planet: Planet) -> PlanetVisual:
	return planet.get_node("PlanetVisual") as PlanetVisual


func test_rook_has_its_painted_face() -> void:
	var scene: Node = (load("res://scenes/HomeSystem.tscn") as PackedScene).instantiate()
	var rook := scene.get_node("Sun/Veld/Rook") as Planet
	assert_object(rook.surface).is_not_null()
	assert_str(rook.surface.resource_path).is_equal(ROOK_SURFACE)
	scene.free()


func test_the_baked_face_has_its_map_and_craters() -> void:
	var surface := load(ROOK_SURFACE) as PlanetSurface
	assert_object(surface.map).is_not_null()
	assert_vector(surface.map.get_size()).is_equal(Vector2(1024, 512))
	assert_int(surface.craters.size()).is_between(1, PlanetSurface.MAX_CRATERS)
	for k in surface.craters:
		assert_float(Vector3(k.x, k.y, k.z).length()).is_equal_approx(1.0, 0.001)
		assert_float(k.w).is_between(0.0, 0.5)


func test_a_painted_body_draws_its_face_instead_of_craters() -> void:
	var visual := _visual(_planet(load(ROOK_SURFACE)))
	var disc := visual.get_node_or_null("SurfaceDisc") as Sprite2D
	assert_object(disc).is_not_null()
	assert_object((disc.material as ShaderMaterial).shader).is_not_null()
	assert_int(visual._features.size()).is_equal(0)


func test_any_other_body_keeps_its_rolled_craters() -> void:
	var visual := _visual(_planet(null))
	assert_object(visual.get_node_or_null("SurfaceDisc")).is_null()
	assert_int(visual._features.size()).is_equal(PlanetVisual.CRATERS)


func test_the_face_fits_the_disc_and_follows_the_light_haze_and_turn() -> void:
	var planet := _planet(load(ROOK_SURFACE), 400.0)
	var visual := _visual(planet)
	var disc := visual.get_node("SurfaceDisc") as Sprite2D
	visual.light_dir = Vector2.UP
	visual.haze = 0.4
	visual._turn = 1.2
	visual._sync_surface_disc(planet.radius)
	assert_vector(disc.scale * disc.texture.get_size()).is_equal_approx(Vector2(800, 800), Vector2(0.01, 0.01))
	var mat := disc.material as ShaderMaterial
	assert_vector(mat.get_shader_parameter(&"light_dir")).is_equal_approx(Vector2.UP, Vector2(0.001, 0.001))
	assert_float(mat.get_shader_parameter(&"haze")).is_equal_approx(0.4, 0.001)
	assert_float(mat.get_shader_parameter(&"turn")).is_equal_approx(1.2, 0.001)
	planet.set_size_scale(2.0)
	visual._sync_surface_disc(planet.radius)
	assert_vector(disc.scale * disc.texture.get_size()).is_equal_approx(Vector2(1600, 1600), Vector2(0.01, 0.01))


func test_veld_has_its_painted_face_and_looms_over_rook_from_deep_space() -> void:
	var scene: Node = (load("res://scenes/HomeSystem.tscn") as PackedScene).instantiate()
	var veld := scene.get_node("Sun/Veld") as Planet
	var rook := scene.get_node("Sun/Veld/Rook") as Planet
	assert_str(veld.surface.resource_path).is_equal(VELD_SURFACE)
	var veld_far := veld.radius * PlanetDescent.far_scale_of(veld)
	assert_float(veld_far).is_equal_approx(560.0, 1.0)
	assert_float(veld_far).is_equal_approx(rook.radius * PlanetDescent.far_scale_of(rook) * 2.0, 1.0)
	scene.free()


func test_velds_face_leans_its_cap_over_and_its_dust_blows_on_in_orbit() -> void:
	var surface := load(VELD_SURFACE) as PlanetSurface
	assert_vector(surface.map.get_size()).is_equal(Vector2(1536, 768))
	assert_int(surface.craters.size()).is_between(1, PlanetSurface.MAX_CRATERS)
	var visual := _visual(_planet(surface))
	var mat := (visual.get_node("SurfaceDisc") as Sprite2D).material as ShaderMaterial
	assert_float(mat.get_shader_parameter(&"tilt")).is_equal_approx(surface.tilt, 0.001)
	assert_float(mat.get_shader_parameter(&"dust")).is_equal_approx(surface.dust, 0.001)
	visual.turning = 0.0
	var turn := visual._turn
	var drift := visual._drift
	visual._process(1.0)
	assert_float(visual._turn).is_equal(turn)
	assert_float(visual._drift).is_greater(drift)
	assert_float(mat.get_shader_parameter(&"drift")).is_equal_approx(visual._drift, 0.001)


func test_rook_has_no_dust_and_no_lean() -> void:
	var visual := _visual(_planet(load(ROOK_SURFACE)))
	visual._process(1.0)
	assert_float(visual._drift).is_equal(0.0)
	assert_float((visual._surface_disc.material as ShaderMaterial).get_shader_parameter(&"tilt")).is_equal(0.0)
