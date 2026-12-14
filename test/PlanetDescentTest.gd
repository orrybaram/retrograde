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
	assert_bool(PlanetDescent.in_band(1000.0 * PlanetDescent.band_inner - 1.0, 1000.0)).is_false()
	assert_bool(PlanetDescent.in_band(1000.0 * PlanetDescent.band_inner, 1000.0)).is_true()
	assert_bool(PlanetDescent.in_band(1000.0 * PlanetDescent.band_outer, 1000.0)).is_true()
	assert_bool(PlanetDescent.in_band(1000.0 * PlanetDescent.band_outer + 1.0, 1000.0)).is_false()


func test_in_step_is_close_to_the_dust_velocity() -> void:
	var dust := Vector2(0, -400)
	assert_bool(PlanetDescent.is_in_step(dust, dust)).is_true()
	var reach := 400.0 * PlanetDescent.tolerance
	assert_bool(PlanetDescent.is_in_step(dust + Vector2(reach - 10.0, 0), dust)).is_true()
	assert_bool(PlanetDescent.is_in_step(dust + Vector2(reach + 10.0, 0), dust)).is_false()
	# Going the other way round is as far out of step as it gets
	assert_bool(PlanetDescent.is_in_step(-dust, dust)).is_false()


func test_far_below_a_body_does_not_pull_and_in_orbit_it_pulls_whole() -> void:
	assert_float(PlanetDescent.pull_for(0.0)).is_equal(PlanetDescent.far_pull)
	assert_float(PlanetDescent.pull_for(1.0)).is_equal(1.0)
	assert_float(PlanetDescent.pull_for(0.5)).is_equal_approx(lerpf(PlanetDescent.far_pull, 1.0, 0.5), 0.0001)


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


## Sinking (and falling back) eases in and out: gentle at both ends, through the middle at half.
func test_the_sink_eases_in_and_out() -> void:
	assert_float(PlanetDescent.sink_depth(0.0)).is_equal(0.0)
	assert_float(PlanetDescent.sink_depth(1.0)).is_equal(1.0)
	assert_float(PlanetDescent.sink_depth(0.5)).is_equal_approx(0.5, 0.0001)
	assert_float(PlanetDescent.sink_depth(0.1)).is_less(0.05)
	assert_float(PlanetDescent.sink_depth(0.9)).is_greater(0.95)


## The sink begins only in step with the fins out, and once begun runs through to orbit at a
## whole one in SINK_TIME, whatever the ship does.
func test_the_sink_begins_in_step_with_the_fins_out_and_runs_through() -> void:
	assert_bool(PlanetDescent.starts_sink(true, true)).is_true()
	assert_bool(PlanetDescent.starts_sink(true, false)).is_false()
	assert_bool(PlanetDescent.starts_sink(false, true)).is_false()
	var dt := 0.5
	assert_float(PlanetDescent.sink_step(0.2, dt)).is_equal_approx(0.2 + dt / PlanetDescent.SINK_TIME, 0.0001)
	assert_float(PlanetDescent.sink_step(0.99, dt)).is_equal(1.0)


## Fins out is both strafes and no thrust: one strafe, or either thrust, folds them in.
func test_fins_out_is_both_strafes_without_thrust() -> void:
	var ship := auto_free(Ship.new()) as Ship
	assert_bool(PlanetDescent.fins_out(ship)).is_false()
	ship.want_strafe_left = true
	assert_bool(PlanetDescent.fins_out(ship)).is_false()
	ship.want_strafe_right = true
	assert_bool(PlanetDescent.fins_out(ship)).is_true()
	ship.want_turn_left = true
	assert_bool(PlanetDescent.fins_out(ship)).is_true()
	ship.want_thrust = true
	assert_bool(PlanetDescent.fins_out(ship)).is_false()
	ship.want_thrust = false
	ship.want_reverse_thrust = true
	assert_bool(PlanetDescent.fins_out(ship)).is_false()


## Out of orbit the rise starts RISE_PAD radii past the band's outer edge.
func test_rising_starts_a_pad_past_the_band() -> void:
	var from := PlanetDescent.rise_from(2.7)
	assert_float(from).is_equal_approx(3.2, 0.0001)
	assert_float(PlanetDescent.rise_depth(2.7, from)).is_equal(1.0)
	assert_float(PlanetDescent.rise_depth(from, from)).is_equal(1.0)
	assert_float(PlanetDescent.rise_depth(from + PlanetDescent.RISE_SPAN * 0.5, from)).is_equal_approx(0.5, 0.0001)
	assert_float(PlanetDescent.rise_depth(from + PlanetDescent.RISE_SPAN, from)).is_equal(0.0)
	assert_float(PlanetDescent.rise_depth(from * 2.0, from)).is_equal(0.0)


## Rising runs through to far below in RISE_TIME, through the same ease as the sink: the last
## step into deep space is a small one, so the carry settles instead of stopping dead.
func test_rising_runs_through_and_settles_at_the_top() -> void:
	var dt := 1.0 / 60.0
	assert_float(PlanetDescent.rise_step(1.0, dt)).is_equal_approx(1.0 - dt / PlanetDescent.RISE_TIME, 0.0001)
	assert_float(PlanetDescent.rise_step(0.001, dt)).is_equal(0.0)
	var mid := PlanetDescent.sink_depth(0.5) - PlanetDescent.sink_depth(0.5 - dt / PlanetDescent.RISE_TIME)
	var last := PlanetDescent.sink_depth(dt / PlanetDescent.RISE_TIME)
	assert_float(last).is_less(mid * 0.1)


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


## A body's own far_zoom makes it that much bigger far below, but never past its authored size.
func test_far_zoom_grows_a_body_far_below() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun, true, 1600.0)
	veld.far_zoom = 2.0
	await await_idle_frame()
	assert_float(PlanetDescent.far_scale_of(veld)).is_equal_approx(PlanetDescent.far_scale(1600.0) * 2.0, 0.0001)
	assert_float(veld.radius).is_equal_approx(1600.0 * PlanetDescent.far_scale(1600.0) * 2.0, 0.01)
	veld.far_zoom = 1000.0
	assert_float(PlanetDescent.far_scale_of(veld)).is_equal(1.0)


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


## A sink or a rise begun is never left part-way: each runs through to the next layer.
func test_a_sink_or_rise_begun_runs_through_to_the_next_layer() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun, true)
	await await_idle_frame()
	var descent := veld.get_node("Descent") as PlanetDescent
	descent._set_layer(PlanetDescent.Layer.SINKING)
	descent._sink = 0.3
	var dt := 1.0 / 60.0
	for i in ceili(PlanetDescent.SINK_TIME / dt) + 2:
		descent._physics_process(dt)
	assert_int(descent.layer).is_equal(PlanetDescent.Layer.ORBIT)
	assert_bool(veld.ghost).is_false()
	descent._set_layer(PlanetDescent.Layer.RISING)
	descent._sink = 0.7
	for i in ceili(PlanetDescent.RISE_TIME / dt) + 2:
		descent._physics_process(dt)
	assert_int(descent.layer).is_equal(PlanetDescent.Layer.FAR)
	assert_float(descent.depth).is_equal(0.0)


func test_the_gravity_rings_fade_in_with_the_depth() -> void:
	assert_float(PlanetDescent.ring_fade_for(0.0)).is_equal(0.0)
	assert_float(PlanetDescent.ring_fade_for(1.0)).is_equal(1.0)
	var half := PlanetDescent.ring_fade_for(0.5)
	assert_float(half).is_greater(0.0)
	assert_float(half).is_less(0.5)
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun, true)
	await await_idle_frame()
	var descent := veld.get_node("Descent") as PlanetDescent
	assert_float(veld.ring_fade).is_equal(0.0)
	descent.depth = 0.5
	descent._place(null)
	assert_float(veld.ring_fade).is_equal_approx(half, 0.0001)
	descent._set_layer(PlanetDescent.Layer.ORBIT)
	assert_float(veld.ring_fade).is_equal(1.0)
	assert_float(sun.ring_fade).is_equal(1.0)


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
	assert_float(OrbitalRingSpawner.band_radius(0.0, 140.0)).is_equal_approx(140.0 * PlanetDescent.band_inner, 0.01)
	assert_float(OrbitalRingSpawner.band_radius(1.0, 1600.0)).is_equal_approx(1600.0 * PlanetDescent.band_outer, 0.01)
	# A body's own band (Rook's) overrides the default
	assert_float(OrbitalRingSpawner.band_radius(0.0, 1600.0, Vector2(1.2, 2.7))).is_equal_approx(1920.0, 0.01)
	assert_float(OrbitalRingSpawner.band_radius(1.0, 1600.0, Vector2(1.2, 2.7))).is_equal_approx(4320.0, 0.01)
	assert_bool(PlanetDescent.in_band(1600.0 * 2.6, 1600.0, Vector2(1.2, 2.7))).is_true()
	assert_bool(PlanetDescent.in_band(1600.0 * 2.6, 1600.0)).is_false()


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



func test_far_below_the_layer_moves_at_half_rate_and_in_orbit_at_full() -> void:
	assert_float(PlanetDescent.parallax_for(0.0)).is_equal(PlanetDescent.FAR_PARALLAX)
	assert_float(PlanetDescent.parallax_for(1.0)).is_equal(1.0)
	assert_float(PlanetDescent.parallax_for(0.5)).is_equal_approx(lerpf(PlanetDescent.FAR_PARALLAX, 1.0, 0.5), 0.001)


func test_near_the_body_the_ship_crosses_it_at_the_parallax() -> void:
	var p := 0.5
	var near := 1000.0
	# Where the ship sees the body: from its orbit place, shifted toward the ship
	var seen := func(ship: Vector2) -> Vector2: return ship - PlanetDescent.parallax_shift(ship, p, near)
	var a: Vector2 = seen.call(Vector2(300, 100))
	var b: Vector2 = seen.call(Vector2(500, 100))
	# 200 px flown through deep space is 100 px across the layer
	assert_vector(b - a).is_equal_approx(Vector2(100, 0), Vector2.ONE * 0.01)
	# In orbit nothing is shifted
	assert_vector(PlanetDescent.parallax_shift(Vector2(300, 100), 1.0, near)).is_equal(Vector2.ZERO)


func test_far_from_the_body_its_shift_levels_off() -> void:
	var near := 1000.0
	var at_edge := PlanetDescent.parallax_shift(Vector2(near, 0), 0.5, near)
	var just_past := PlanetDescent.parallax_shift(Vector2(near + 1.0, 0), 0.5, near)
	var far_off := PlanetDescent.parallax_shift(Vector2(1.0e6, 0), 0.5, near)
	assert_float(just_past.x - at_edge.x).is_equal_approx(0.5, 0.01)
	# Never more than twice the near reach, times (1 - parallax)
	assert_float(far_off.x).is_less_equal(near * 2.0 * 0.5 + 0.01)
	assert_float(far_off.x).is_greater(near * 0.5)


func test_the_haze_clears_as_the_ship_sinks() -> void:
	assert_float(PlanetDescent.haze_for(0.0)).is_equal(PlanetDescent.HAZE_FAR)
	assert_float(PlanetDescent.haze_for(1.0)).is_equal(0.0)
	var far: Array = OrbitalRingSpawner.orbit_look(0.0)
	var orbit: Array = OrbitalRingSpawner.orbit_look(1.0)
	assert_float((far[0] as Color).r).is_less(1.0)
	assert_that(orbit[0]).is_equal(Color.WHITE)
	# Far below, orbital scrap draws over its disc but under deep space (z 0)
	assert_int(far[1]).is_greater(PlanetDescent.FAR_Z)
	assert_int(far[1]).is_less(0)


func test_what_orbits_a_shifted_body_stays_where_it_is() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun, true, 1600.0, Vector2(5000, 0))
	var stn := auto_free(Node2D.new()) as Node2D
	stn.add_to_group(&"deep_space")
	stn.position = Vector2(-1300, 0)
	veld.add_child(stn)
	var ground := auto_free(Node2D.new()) as Node2D
	ground.position = Vector2(0, 100)
	veld.add_child(ground)
	await await_idle_frame()
	var descent := veld.get_node("Descent") as PlanetDescent
	var stn_at := stn.global_position
	var ground_at := ground.position
	# Shift the body as the parallax would, then place what orbits it
	veld.parallax_offset = Vector2(200, -50)
	PlanetDescent._put(veld, PlanetDescent._rest(veld) + veld.parallax_offset)
	descent._spread_deep()
	assert_vector(veld.position).is_equal(Vector2(5200, -50))
	assert_vector(stn.global_position).is_equal_approx(stn_at, Vector2.ONE * 0.01)
	# The ground goes with the body
	assert_vector(ground.position).is_equal(ground_at)


func test_the_chart_puts_a_shifted_body_on_its_orbit_not_where_it_is_drawn() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun, true, 1600.0, Vector2(5000, 0))
	await await_idle_frame()
	var on_orbit := veld.global_position
	veld.parallax_offset = Vector2(200, -50)
	PlanetDescent._put(veld, PlanetDescent._rest(veld) + veld.parallax_offset)
	assert_vector(SystemMap.chart_position(veld)).is_equal_approx(on_orbit, Vector2.ONE * 0.01)


func test_a_body_put_back_by_its_orbit_takes_that_as_its_rest() -> void:
	var n := auto_free(Node2D.new()) as Node2D
	n.position = Vector2(10, 0)
	PlanetDescent._put(n, Vector2(30, 0))
	assert_vector(PlanetDescent._rest(n)).is_equal(Vector2(10, 0))
	# A new day places it somewhere else: that is where it rests now
	n.position = Vector2(50, 0)
	assert_vector(PlanetDescent._rest(n)).is_equal(Vector2(50, 0))


func test_a_ship_put_where_it_sees_the_body_sees_it_there() -> void:
	for seen in [100.0, 600.0, 1500.0, 9000.0]:
		var d := PlanetDescent.true_distance(seen, 0.5, 1000.0)
		var shift := PlanetDescent.parallax_shift(Vector2(d, 0), 0.5, 1000.0)
		assert_float(d - shift.x).is_equal_approx(seen, 0.05)
	# Near the body it is just the seen distance over the parallax
	assert_float(PlanetDescent.true_distance(300.0, 0.5, 1000.0)).is_equal_approx(600.0, 0.05)

func test_a_crater_fades_out_before_it_reaches_past_the_rim() -> void:
	assert_float(PlanetVisual.edge_fade(0.0, 10.0, 100.0)).is_equal(1.0)
	assert_float(PlanetVisual.edge_fade(90.0, 10.0, 100.0)).is_equal(0.0)
	assert_float(PlanetVisual.edge_fade(95.0, 10.0, 100.0)).is_equal(0.0)
	var near_rim := PlanetVisual.edge_fade(85.0, 10.0, 100.0)
	assert_float(near_rim).is_greater(0.0)
	assert_float(near_rim).is_less(1.0)


func test_a_load_puts_the_named_bodies_in_orbit_and_the_rest_far_below() -> void:
	var veld := _planet("Veld", null, true)
	var sonder := _planet("Sonder", null, true, 400.0, Vector2(90000, 0))
	await await_idle_frame()
	PlanetDescent.set_orbits(get_tree(), PackedStringArray([veld.save_key()]))
	assert_bool(veld.ghost).is_false()
	assert_bool(sonder.ghost).is_true()
	assert_array(Array(PlanetDescent.in_orbit(get_tree()))).contains_exactly([veld.save_key()])
	PlanetDescent.set_orbits(get_tree(), PackedStringArray())
	assert_bool(veld.ghost).is_true()
	assert_array(Array(PlanetDescent.in_orbit(get_tree()))).is_empty()
