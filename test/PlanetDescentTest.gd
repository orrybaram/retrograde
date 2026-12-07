extends GdUnitTestSuite

## Descending into a planet by falling into step with its dust (PlanetDescent): the rules for
## the dust's speed, being in step, the band, and how a growing planet carries a ship along.


func _planet(planet_name: String, parent: Node = null, descent := false, r := 400.0, at := Vector2.ZERO) -> Planet:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.name = planet_name
	planet.planet_name = planet_name
	planet.radius = r
	planet.position = at
	planet.enable_orbiting = false
	planet.descent_enabled = descent
	if parent:
		parent.add_child(planet)
	else:
		planet.planet_type = Planet.PlanetType.SUN
		add_child(planet)
	return planet


func test_circular_speed_holds_a_ship_in_orbit() -> void:
	# The pull (a force) over the ship's mass is the centripetal acceleration v^2 / d
	var v := PlanetDescent.circular_speed(1.0e9, 4000.0, 2.0)
	assert_float(v * v / 4000.0).is_equal_approx(1.0e9 / (4000.0 * 4000.0) / 2.0, 0.001)


func test_dust_turns_the_way_a_parked_orbit_does() -> void:
	var offset := Vector2(1000, 0)
	var dust := PlanetDescent.dust_velocity(offset, 300.0, false)
	assert_vector(dust).is_equal_approx(offset.normalized().orthogonal() * 300.0, Vector2.ONE * 0.01)
	assert_vector(PlanetDescent.dust_velocity(offset, 300.0, true)).is_equal_approx(-dust, Vector2.ONE * 0.01)


func test_the_band_sits_between_its_two_radii() -> void:
	assert_bool(PlanetDescent.in_band(1000.0 * PlanetDescent.BAND_INNER - 1.0, 1000.0)).is_false()
	assert_bool(PlanetDescent.in_band(1000.0 * PlanetDescent.BAND_INNER, 1000.0)).is_true()
	assert_bool(PlanetDescent.in_band(1000.0 * PlanetDescent.BAND_OUTER, 1000.0)).is_true()
	assert_bool(PlanetDescent.in_band(1000.0 * PlanetDescent.BAND_OUTER + 1.0, 1000.0)).is_false()


func test_in_step_is_close_to_the_dust_velocity() -> void:
	var dust := Vector2(0, -400)
	assert_bool(PlanetDescent.is_in_step(dust, dust)).is_true()
	assert_bool(PlanetDescent.is_in_step(dust + Vector2(90, 0), dust)).is_true()
	assert_bool(PlanetDescent.is_in_step(dust + Vector2(110, 0), dust)).is_false()
	# Going the other way round is as far out of step as it gets
	assert_bool(PlanetDescent.is_in_step(-dust, dust)).is_false()


func test_growing_carries_a_matched_ship_and_keeps_it_matched() -> void:
	var strength := 1.0e9
	var ship_mass := 1.5
	var offset := Vector2(3000, 1000)
	var dist := offset.length()
	var rel := PlanetDescent.dust_velocity(offset, PlanetDescent.circular_speed(strength, dist, ship_mass), false)
	var factor := 1.3
	var moved := PlanetDescent.carry(offset, rel, factor)
	assert_vector(moved[0]).is_equal_approx(offset * factor, Vector2.ONE * 0.01)
	# Mass grows with the square of the radius: the grown planet pulls with strength * f^2
	var dust_after := PlanetDescent.dust_velocity(moved[0],
			PlanetDescent.circular_speed(strength * factor * factor, moved[0].length(), ship_mass), false)
	assert_vector(moved[1]).is_equal_approx(dust_after, Vector2.ONE * 0.01)


func test_scale_runs_from_far_below_to_authored() -> void:
	assert_float(PlanetDescent.scale_for(0.0, 0.1)).is_equal_approx(0.1, 0.0001)
	assert_float(PlanetDescent.scale_for(1.0, 0.1)).is_equal(1.0)
	# Geometric: half way down it has grown by the same factor it has left to grow
	assert_float(PlanetDescent.scale_for(0.5, 0.01)).is_equal_approx(0.1, 0.0001)


func test_far_below_the_giants_fill_the_screen_and_moons_stay_smaller() -> void:
	var sonder := 6400.0 * PlanetDescent.far_scale(6400.0)
	var rook := 1600.0 * PlanetDescent.far_scale(1600.0)
	var cairn := 448.0 * PlanetDescent.far_scale(448.0)
	assert_float(sonder).is_equal_approx(PlanetDescent.FAR_FIT_PX, 0.01)
	assert_bool(sonder > rook and rook > cairn).is_true()
	assert_float(cairn).is_greater(50.0)
	# Never bigger than authored
	assert_float(PlanetDescent.far_scale(10.0)).is_equal(1.0)


func test_a_grown_planet_keeps_its_surface_pull() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var surface := veld.surface_gravity()
	veld.set_size_scale(2.0)
	assert_float(veld.radius).is_equal(800.0)
	assert_float(veld.surface_gravity()).is_equal_approx(surface, 0.0001)
	assert_float(veld.field_radius()).is_equal(800.0 * veld.gravity_radius_multiplier)
	var core := veld.get_node("CollisionShape2D") as CollisionShape2D
	assert_float((core.shape as CircleShape2D).radius).is_equal_approx(800.0 * veld.collision_radius_ratio, 0.01)
	for ore in veld.get_ore_deposits():
		assert_float(ore.position.length()).is_equal_approx(ore.surface_radius(), 0.01)
	veld.set_size_scale(1.0)
	assert_float(veld.radius).is_equal(400.0)
	assert_float(veld.authored_radius()).is_equal(400.0)


func test_a_ghost_pulls_less_toward_its_centre() -> void:
	# Outside, and for anything solid, the usual inverse square
	assert_float(PlanetGravityField.pull(1000.0, 20.0, 10.0, true)).is_equal_approx(1000.0 / 400.0, 0.0001)
	assert_float(PlanetGravityField.pull(1000.0, 5.0, 10.0, false)).is_equal_approx(1000.0 / 25.0, 0.0001)
	# Inside a ghost: it matches at the surface and falls to nothing at the centre
	assert_float(PlanetGravityField.pull(1000.0, 10.0, 10.0, true)).is_equal_approx(1000.0 / 100.0, 0.0001)
	assert_float(PlanetGravityField.pull(1000.0, 5.0, 10.0, true)).is_equal_approx(5.0, 0.0001)
	assert_float(PlanetGravityField.pull(1000.0, 0.0, 10.0, true)).is_equal(0.0)


func test_only_a_descent_planet_carries_a_descent() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun, true)
	var rook := _planet("Rook", veld)
	assert_object(veld.get_node_or_null("Descent")).is_instanceof(PlanetDescent)
	assert_object(rook.get_node_or_null("Descent")).is_null()
	assert_object(sun.get_node_or_null("Descent")).is_null()


func test_far_below_a_descent_planet_is_a_ghost_and_in_orbit_it_is_solid() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun, true)
	await await_idle_frame()
	var descent := veld.get_node("Descent") as PlanetDescent
	var far := 400.0 * PlanetDescent.far_scale(400.0)
	assert_bool(veld.ghost).is_true()
	assert_float(veld.radius).is_equal_approx(far, 0.01)
	assert_float(veld.get_node("PlanetVisual").modulate.a).is_equal(1.0)
	descent._set_layer(PlanetDescent.Layer.ORBIT)
	assert_bool(veld.ghost).is_false()
	assert_float(veld.radius).is_equal(400.0)
	descent._set_layer(PlanetDescent.Layer.FAR)
	assert_float(veld.radius).is_equal_approx(far, 0.01)


func test_outlook_frames_the_gap_and_never_zooms_in() -> void:
	assert_float(PlanetDescent.outlook_for(270.0, 1.0)).is_equal(1.0)
	assert_float(PlanetDescent.outlook_for(540.0, 1.0)).is_equal_approx(0.5, 0.0001)
	assert_float(PlanetDescent.outlook_for(1.0e6, 1.0)).is_equal(PlanetDescent.MIN_OUTLOOK)
	assert_float(PlanetDescent.outlook_for(-5.0, 1.0)).is_equal(1.0)


func test_in_orbit_the_camera_pulls_back_only_at_the_fields_edge() -> void:
	assert_float(PlanetDescent.edge_share(500.0, 1000.0)).is_equal(0.0)
	assert_float(PlanetDescent.edge_share(1000.0 * (1.0 - PlanetDescent.EDGE_ZONE), 1000.0)).is_equal(0.0)
	assert_float(PlanetDescent.edge_share(850.0, 1000.0)).is_between(0.1, 0.9)
	assert_float(PlanetDescent.edge_share(1000.0, 1000.0)).is_equal(1.0)


func test_a_moon_inside_its_planets_field_leads() -> void:
	var sun := _planet("Sun")
	var crom := _planet("Crom", sun, true, 400.0, Vector2(100000, 0))
	var dross := _planet("Dross", crom, true, 100.0, Vector2(800, 0))
	await await_idle_frame()
	# At their authored sizes (in orbit), as Dross and Crom nest in the home system
	crom.get_node("Descent")._set_layer(PlanetDescent.Layer.ORBIT)
	dross.get_node("Descent")._set_layer(PlanetDescent.Layer.ORBIT)
	var near_dross := dross.global_position + Vector2(150, 0)
	assert_object(PlanetDescent.leads(get_tree(), near_dross)).is_same(dross.get_node("Descent"))
	# Out of the moon's field but in the planet's, the planet leads
	var near_crom := crom.global_position + Vector2(-600, 0)
	assert_object(PlanetDescent.leads(get_tree(), near_crom)).is_same(crom.get_node("Descent"))
	assert_object(PlanetDescent.leads(get_tree(), crom.global_position + Vector2(0, 50000))).is_null()


func test_lodged_freight_rides_out_with_the_ground() -> void:
	var sun := _planet("Sun")
	var rook := _planet("Rook", sun, false, 400.0, Vector2(50000, 0))
	await await_idle_frame()
	var piece := auto_free(Freight.new()) as Freight
	var ground := Mount.authored_ground_radius(rook)
	# Sunk 10 px into the ground
	piece.lodge_in(rook, Vector2(0, -(ground - 10.0)))
	assert_float(piece.lodged_spot().distance_to(rook.global_position)).is_equal_approx(ground - 10.0, 0.01)
	rook.set_size_scale(2.0)
	assert_float(piece.lodged_spot().distance_to(rook.global_position)).is_equal_approx(Mount.ground_radius(rook) - 10.0, 0.01)
	assert_vector(piece.lodged_offset).is_equal(Vector2(0, -(ground - 10.0)))
	# Shrunk far below, the piece is out of sight and out of reach until it grows back
	piece.collision_layer = 4
	rook.set_size_scale(0.25)
	assert_float(piece.lodged_spot().distance_to(rook.global_position)).is_equal_approx(Mount.ground_radius(rook) - 10.0, 0.01)
	piece._sync_far()
	assert_bool(piece.visible).is_false()
	assert_int(piece.collision_layer).is_equal(0)
	rook.set_size_scale(1.0)
	piece._sync_far()
	assert_bool(piece.visible).is_true()
	assert_int(piece.collision_layer).is_equal(4)


func test_the_hauler_wreck_stays_on_the_ground() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun)
	var wreck := HaulerWreck.new()
	veld.add_child(wreck)
	await await_idle_frame()
	assert_float(wreck.position.length()).is_equal_approx(Mount.ground_radius(veld), 0.01)
	veld.set_size_scale(0.25)
	assert_float(wreck.position.length()).is_equal_approx(Mount.ground_radius(veld), 0.01)
	assert_vector(wreck.scale).is_equal_approx(Vector2.ONE * 0.25, Vector2.ONE * 0.0001)


func test_inside_a_moons_field_only_the_moon_pulls() -> void:
	var sun := _planet("Sun")
	var crom := _planet("Crom", sun, false, 400.0, Vector2(100000, 0))
	var dross := _planet("Dross", crom, false, 100.0, Vector2(800, 0))
	await await_idle_frame()
	assert_bool(PlanetGravityField.in_a_moons_field(crom, dross.global_position + Vector2(150, 0))).is_true()
	assert_bool(PlanetGravityField.in_a_moons_field(crom, crom.global_position + Vector2(-600, 0))).is_false()
	# Crom's own field shields it from the Sun the same way; a moon has no moons
	assert_bool(PlanetGravityField.in_a_moons_field(sun, crom.global_position + Vector2(-600, 0))).is_true()
	assert_bool(PlanetGravityField.in_a_moons_field(dross, dross.global_position)).is_false()


func test_orbital_scrap_rides_the_band_as_the_body_grows() -> void:
	assert_float(OrbitalRingSpawner.band_radius(0.0, 140.0)).is_equal_approx(140.0 * PlanetDescent.BAND_INNER, 0.01)
	assert_float(OrbitalRingSpawner.band_radius(1.0, 1600.0)).is_equal_approx(1600.0 * PlanetDescent.BAND_OUTER, 0.01)


func test_deep_space_spreads_with_the_zoom_and_fades() -> void:
	var far := PlanetDescent.far_scale(1600.0)
	# Far below it is where it was rolled; in orbit it has spread as far as the body grew
	assert_float(OrbitalRingSpawner.deep_radius(1000.0, far, far)).is_equal_approx(1000.0, 0.01)
	assert_float(OrbitalRingSpawner.deep_radius(1000.0, 1.0, far)).is_equal_approx(1000.0 / far, 0.1)
	assert_float(OrbitalRingSpawner.deep_alpha(0.0)).is_equal(1.0)
	assert_float(OrbitalRingSpawner.deep_alpha(1.0)).is_equal(0.0)


func test_a_deep_space_child_spreads_out_and_comes_back() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun, true, 1600.0)
	var stn := auto_free(Node2D.new()) as Node2D
	stn.add_to_group(&"deep_space")
	stn.position = Vector2(-1300, 0)
	veld.add_child(stn)
	await await_idle_frame()
	var descent := veld.get_node("Descent") as PlanetDescent
	descent._set_layer(PlanetDescent.Layer.ORBIT)
	assert_float(stn.position.x).is_equal_approx(-1300.0 / PlanetDescent.far_scale(1600.0), 0.5)
	assert_float(stn.modulate.a).is_equal(0.0)
	descent._set_layer(PlanetDescent.Layer.FAR)
	assert_vector(stn.position).is_equal(Vector2(-1300, 0))
	assert_float(stn.modulate.a).is_equal(1.0)

