extends GdUnitTestSuite

## The dev panel's DESCENT readout (DevPanel.descent_readout_text) and its tuning statics.


func _planet(planet_name: String, parent: Node = null, descent := false, r := 400.0) -> Planet:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.name = planet_name
	planet.planet_name = planet_name
	planet.radius = r
	planet.enable_orbiting = false
	planet.descent_enabled = descent
	if parent:
		parent.add_child(planet)
	else:
		planet.planet_type = Planet.PlanetType.SUN
		add_child(planet)
	return planet


func test_outside_every_field_it_says_so_and_shows_the_tuning() -> void:
	var text := DevPanel.descent_readout_text(get_tree())
	assert_str(text).contains("no field")
	assert_str(text).contains("TOL")


func test_in_a_leading_field_it_reads_out_the_in_step_check() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun, true)
	await await_idle_frame()
	var descent := veld.get_node("Descent") as PlanetDescent
	descent.leading = true
	descent.dist_ratio = 1.5
	descent.dust_v = Vector2(0, -400)
	descent.rel_v = Vector2(0, -400)
	descent.in_step = true
	var text := DevPanel.descent_readout_text(get_tree())
	assert_str(text).contains("VELD")
	assert_str(text).contains("IN BAND")
	assert_str(text).contains("IN STEP")
	assert_str(text).contains("miss 0%")


func test_far_below_a_body_has_none_of_its_pull() -> void:
	var sun := _planet("Sun")
	var veld := _planet("Veld", sun, true)
	await await_idle_frame()
	assert_float(veld.pull_scale).is_equal(PlanetDescent.far_pull)
	(veld.get_node("Descent") as PlanetDescent)._set_layer(PlanetDescent.Layer.ORBIT)
	assert_float(veld.pull_scale).is_equal(1.0)
	assert_float(sun.pull_scale).is_equal(1.0)
