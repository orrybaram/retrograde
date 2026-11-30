extends GdUnitTestSuite

## A derelict's inside (Interior): walls from its layout, merged into rectangles; a realm of
## its own for the Sweep, so its walls and the world's never meet each other's rings; and a
## breach that lets the ship out once it has been away from the start.

const LAYOUT := [
	"#########",
	"#B.S...C#",
	"##..#####",
	"#########",
]

var _interior: Interior

func _make() -> Interior:
	var i := Interior.new()
	i.layout = PackedStringArray(LAYOUT)
	i.derelict_key = "test"
	add_child(auto_free(i))
	return i


func test_runs_of_wall_merge_into_rectangles() -> void:
	var rects := Interior.wall_rects(PackedStringArray(LAYOUT))
	var cells := 0
	for r in rects:
		cells += r.get_area()
	assert_int(cells).is_equal(36 - 9)
	assert_bool(rects.has(Rect2i(0, 0, 9, 1))).is_true()
	assert_bool(rects.has(Rect2i(0, 3, 9, 1))).is_true()
	assert_bool(rects.has(Rect2i(4, 2, 5, 1))).is_true()


func test_the_grid_reads_back() -> void:
	var i := _make()
	assert_str(i.cell_char(Vector2i(1, 1))).is_equal("B")
	assert_str(i.cell_char(Vector2i(-1, 0))).is_equal(" ")
	assert_bool(i.is_open(Vector2i(2, 2))).is_true()
	assert_bool(i.is_open(Vector2i(0, 2))).is_false()
	assert_vector(i.spawn_position()).is_equal(Vector2(3.5, 1.5) * Interior.TILE)
	assert_vector(i.console_position()).is_equal(Vector2(7.5, 1.5) * Interior.TILE)
	assert_array(i.markers.keys()).contains_exactly_in_any_order(["S", "C"])


func test_no_drone_and_it_is_dark() -> void:
	var i := _make()
	assert_object(i.find_child("Drone", true, false)).is_null()
	var mat := i.find_child("Art", false, false).material as ShaderMaterial
	assert_object(mat).is_not_null()
	assert_float(mat.get_shader_parameter("ambient")).is_less(0.15)
	# With no ship aboard, it reads as at the start
	assert_vector(i.ship_position()).is_equal(i.spawn_position())


func test_its_walls_ring_only_inside() -> void:
	var i := _make()
	var inside := SonarPulse.active_surfaces(get_tree(), i)
	assert_int(inside.size()).is_greater(1)
	for s in SonarPulse.active_surfaces(get_tree()):
		assert_object(s.realm()).is_null()
	for s in inside:
		assert_bool(i.is_ancestor_of(s)).is_true()


func test_the_world_never_rings_inside() -> void:
	var i := _make()
	var world := Node2D.new()
	add_child(auto_free(world))
	var s := SonarSurface.new()
	world.add_child(s)
	s.set_polygons([PackedVector2Array([Vector2(0, 0), Vector2(50, 0), Vector2(50, 50)])] as Array[PackedVector2Array])
	assert_bool(SonarPulse.active_surfaces(get_tree()).has(s)).is_true()
	assert_bool(SonarPulse.active_surfaces(get_tree(), i).has(s)).is_false()
	# And a pulse moved into it (the ship's, aboard) rings there, and back out again
	var pulse: SonarPulse = auto_free(SonarPulse.new())
	add_child(pulse)
	pulse.enter_realm(i)
	assert_object(pulse.realm()).is_same(i)
	pulse.enter_realm(null)
	assert_object(pulse.realm()).is_null()


func test_listeners_are_heard_only_in_their_realm() -> void:
	var i := _make()
	var outside := Node2D.new()
	outside.add_to_group("sonar_listeners")
	add_child(auto_free(outside))
	var within := Node2D.new()
	within.add_to_group("sonar_listeners")
	i.add_child(within)
	assert_bool(SonarPulse.listeners_in(get_tree(), i).has(within)).is_true()
	assert_bool(SonarPulse.listeners_in(get_tree(), i).has(outside)).is_false()
	assert_bool(SonarPulse.listeners_in(get_tree()).has(within)).is_false()


func test_the_breach_lets_out_only_after_leaving_the_start() -> void:
	var i := _make()
	var left := [0]
	i.left_through_breach.connect(func() -> void: left[0] += 1)
	var ship := Node2D.new()
	add_child(auto_free(ship))
	i.ship = ship
	ship.global_position = i.to_global(i.cell_center(Vector2i(1, 1)))
	i._physics_process(0.016)
	assert_int(left[0]).is_equal(0)
	assert_bool(i.is_exit_armed()).is_false()
	ship.global_position = i.to_global(i.cell_center(Vector2i(7, 1)))
	i._physics_process(0.016)
	assert_bool(i.is_exit_armed()).is_true()
	ship.global_position = i.to_global(i.cell_center(Vector2i(1, 1)))
	i._physics_process(0.016)
	i._physics_process(0.016)
	assert_int(left[0]).is_equal(1)


func test_walls_block_rings_but_give_nothing_back() -> void:
	var i := _make()
	var wall_surfaces := i.walls.find_children("*", "SonarSurface", true, false)
	assert_int(wall_surfaces.size()).is_greater(0)
	for s: SonarSurface in wall_surfaces:
		var m := s.get_sonar_material()
		assert_bool(m.is_solid()).override_failure_message("a wall still blocks a ring").is_true()
		assert_bool(m.echo).override_failure_message("no reflected arc").is_false()
		assert_bool(m.reactive).override_failure_message("no glow").is_false()
	assert_int(i.walls.find_children("*", "SonarGlow", true, false).size()).is_equal(0)



# --- The dark and the Sweep (SonarReveal) -------------------------------------------------

## A ring of `strength` from `cell`, stepped `seconds` through the interior's walls, stamped
## into `i`'s reveal every step. Returns the ring.
func _sweep(i: Interior, cell: Vector2i, strength: float, seconds: float) -> SonarRing:
	var at := i.to_global(i.cell_center(cell))
	var ring := SonarRing.new(at, strength, SonarPulse.END_RADIUS * strength, SonarPulse.LIFETIME * strength, SonarPulse.START_RADIUS)
	var surfaces := SonarPulse.active_surfaces(get_tree(), i)
	var t := 0.0
	while t < seconds:
		ring.age += 1.0 / 60.0
		ring.advance(surfaces)
		t += 1.0 / 60.0
		i.reveal.stamp([ring], t, i.global_position)
	return ring


func test_a_ring_lights_the_deck_it_sweeps_and_the_wall_it_meets_but_not_past_it() -> void:
	var i := _make()
	assert_float(i.reveal.lit_time(i.cell_center(Vector2i(5, 1)))).is_equal(SonarReveal.NEVER)
	_sweep(i, Vector2i(3, 1), 1.0, 0.6)
	# Along the corridor, and the face of the wall above it
	assert_float(i.reveal.lit_time(i.cell_center(Vector2i(5, 1)))).is_greater(0.0)
	assert_float(i.reveal.lit_time(i.cell_rect(Vector2i(3, 0)).end - Vector2(20, 3))).is_greater(0.0)
	# Not through the wall: the top of the wall row, and the row past the bottom wall
	assert_float(i.reveal.lit_time(i.cell_rect(Vector2i(3, 0)).position + Vector2(20, 2))).is_equal(SonarReveal.NEVER)
	assert_float(i.reveal.lit_time(i.cell_center(Vector2i(6, 3)))).is_equal(SonarReveal.NEVER)


func test_a_cell_is_lit_when_the_front_passes_not_for_the_whole_ring() -> void:
	var i := _make()
	_sweep(i, Vector2i(3, 1), 1.0, 0.8)
	var near := i.reveal.lit_time(i.cell_center(Vector2i(4, 1)))
	var far := i.reveal.lit_time(i.cell_center(Vector2i(7, 1)))
	assert_float(near).is_greater(0.0)
	assert_float(far).is_greater(near)


func test_the_reveal_reaches_the_shader() -> void:
	var i := _make()
	var mat := i.find_child("Art", false, false).material as ShaderMaterial
	assert_object(i.reveal.texture()).is_not_null()
	assert_vector(Vector2(i.reveal.texture().get_size())).is_equal(Vector2(i.reveal.size))
	assert_vector(mat.get_shader_parameter("reveal_size")).is_equal(Vector2(i.reveal.size) * SonarReveal.CELL)


func test_walls_stay_dark_and_the_deck_is_lit() -> void:
	var i := _make()
	var deck := i.find_child("Art", false, false).material as ShaderMaterial
	var walls := i.find_child("WallArt", false, false).material as ShaderMaterial
	assert_bool(deck.get_shader_parameter("use_reveal") != false).override_failure_message("the deck is lit by a ring (the default)").is_true()
	assert_bool(walls.get_shader_parameter("use_reveal")).override_failure_message("a ring never lights the walls").is_false()


func test_the_chart_holds_what_the_sweep_found_walls_bright_deck_faint() -> void:
	var i := _make()
	var tex := i.chart_texture()
	assert_vector(Vector2(tex.get_size())).is_equal(Vector2(i.reveal.size))
	_sweep(i, Vector2i(3, 1), 1.0, 0.6)
	i._update_chart()
	var img: Image = i._chart
	var at := func(local: Vector2) -> Color:
		var c := i.reveal.cell_of(local)
		return img.get_pixel(c.x, c.y)
	assert_float(at.call(i.cell_center(Vector2i(5, 1))).a).is_equal_approx(Interior.CHART_DECK.a, 0.01)
	# The wall face over the corridor is on the chart, bright
	assert_float(at.call(i.cell_rect(Vector2i(3, 0)).end - Vector2(20, 3)).a).is_equal_approx(Interior.CHART_WALL.a, 0.01)
	# Unswept: clear
	assert_float(at.call(i.cell_rect(Vector2i(3, 0)).position + Vector2(20, 2)).a).is_equal(0.0)


func test_the_chart_is_remembered() -> void:
	var i := _make()
	_sweep(i, Vector2i(3, 1), 1.0, 0.6)
	var seen := i.reveal.seen.duplicate()
	var again := _make()
	again.reveal.remember(seen)
	again._update_chart()
	var c := again.reveal.cell_of(again.cell_center(Vector2i(5, 1)))
	assert_float(again._chart.get_pixel(c.x, c.y).a).is_greater(0.0)
