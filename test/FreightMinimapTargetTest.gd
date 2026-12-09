extends GdUnitTestSuite

## Loose cargo comes back on the minimap's sonar in blue (FreightMinimapTarget), and so do
## SRV-7's Sections' pings; buried pieces and Sections themselves don't echo as plain cargo.

var _world: Node2D

func before_test() -> void:
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)

func after_test() -> void:
	Freight.clear_all(get_tree())


func test_loose_cargo_echoes_blue() -> void:
	var f := Freight.spawn(_world, Vector2(300, 0))
	var t := FreightMinimapTarget.new(f)
	assert_bool(t.is_minimap_visible()).is_true()
	assert_object(t.echo_color()).is_equal(Colors.CARGO_ECHO)
	assert_vector(t.get_minimap_position()).is_equal(Vector2(300, 0))
	assert_float(t.echo_world_radius()).is_greater(0.0)


func test_buried_cargo_stays_off_the_scope() -> void:
	var f := Freight.spawn(_world, Vector2(300, 0))
	f.buried = true
	assert_bool(FreightMinimapTarget.new(f).is_minimap_visible()).is_false()


func test_a_section_is_left_to_its_own_ping() -> void:
	var f := Freight.spawn_section(_world, Sections.FUEL_TANK, Vector2(300, 0))
	assert_bool(FreightMinimapTarget.new(f).is_minimap_visible()).is_false()


func test_a_freed_piece_drops_off_the_scope() -> void:
	var f := Freight.spawn(_world, Vector2(300, 0))
	var t := FreightMinimapTarget.new(f)
	f.free()
	assert_bool(t.is_minimap_visible()).is_false()


func test_section_pings_are_blue() -> void:
	assert_object(SectionMinimapTarget.new(null).echo_color()).is_equal(Colors.CARGO_ECHO)
