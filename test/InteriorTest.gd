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


func test_no_drone() -> void:
	var i := _make()
	assert_object(i.find_child("Drone", true, false)).is_null()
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



# --- Looks and the minimap ----------------------------------------------------------------

## Dark inside: the deck, walls and doors go through the lamp, over a black backdrop.
func test_the_art_is_drawn_in_the_dark() -> void:
	var i := _make()
	var lamp := i.find_child("Art", false, false).material as ShaderMaterial
	assert_object(lamp).is_not_null()
	assert_float(lamp.get_shader_parameter("ambient")).is_equal(Interior.AMBIENT)
	assert_object(i.find_child("WallArt", false, false).material).is_same(lamp)
	assert_object(i.find_child("Backdrop", false, false)).is_not_null()


## What the minimap's beam traces aboard: the faces of the walls onto the deck, a cell edge
## each, and nothing between two solid cells.
func test_the_minimap_traces_the_walls_that_face_the_deck() -> void:
	var i := _make()
	var edges := i.sweep_edges()
	assert_int(edges.size() % 2).is_equal(0)
	var mids := []
	for k in range(0, edges.size(), 2):
		assert_float(edges[k].distance_to(edges[k + 1])).is_equal_approx(Interior.TILE, 0.01)
		mids.append(edges[k].lerp(edges[k + 1], 0.5) - i.global_position)
	var t := Interior.TILE
	assert_bool(mids.has(Vector2(3.5, 1.0) * t)).override_failure_message("the wall over the corridor").is_true()
	assert_bool(mids.has(Vector2(5.5, 2.0) * t)).override_failure_message("the wall under it").is_true()
	assert_bool(mids.has(Vector2(8.0, 1.5) * t)).override_failure_message("the far wall's face").is_true()
	assert_bool(mids.has(Vector2(8.5, 3.0) * t)).override_failure_message("not between two walls").is_false()
