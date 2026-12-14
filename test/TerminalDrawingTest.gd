extends GdUnitTestSuite

## The terminal's drawings (TerminalDrawing): the shapes the pen makes, and where words go.


## 12 drawn and 8 blank, over a corner at 15: 0 to 12, then 20 to 30.
func test_dashes_run_on_round_a_corner() -> void:
	var legs := TerminalDrawing.dash_legs(PackedVector2Array([Vector2.ZERO, Vector2(15, 0), Vector2(15, 15)]), TerminalDrawing.DASH)
	assert_that(legs).is_equal(PackedVector2Array([Vector2.ZERO, Vector2(12, 0), Vector2(15, 5), Vector2(15, 15)]))


func test_the_night_is_away_from_the_sun() -> void:
	var at := Vector2(100, 100)
	for p in TerminalDrawing.night(at, 50.0, Vector2(-1000, 100)):
		assert_float(p.x).is_greater_equal(100.0 - 0.01)
		assert_float(p.distance_to(at)).is_less_equal(50.01)


func test_where_a_word_sits() -> void:
	assert_that(TerminalDrawing.word_box(Vector2(100, 10), "ROOK")).is_equal(Rect2(100, 10, 40, 20))
	assert_that(TerminalDrawing.word_box(Vector2(100, 10), "ROOK", TerminalDrawing.Side.CENTER)).is_equal(Rect2(80, 10, 40, 20))
	assert_that(TerminalDrawing.word_box(Vector2(100, 10), "ROOK", TerminalDrawing.Side.RIGHT)).is_equal(Rect2(60, 10, 40, 20))


## A dark page's drawing names nothing but its own number.
func test_a_dark_figure_names_nothing() -> void:
	var figure := ManualFigure.new()
	add_child(auto_free(figure))
	figure.size = Vector2(628, 580)
	for id in [Manual.REGULATOR, Manual.ORBIT]:
		figure.show_page(id, true)
		await get_tree().process_frame
		await get_tree().process_frame
		assert_array(Array(figure.written())).is_equal(["FIG " + id])
		figure.show_page(id, false)
		await get_tree().process_frame
		await get_tree().process_frame
		assert_int(figure.written().size()).is_greater(2)


## Each piece of SRV-7 still out is named on the plan, and nothing that is home is.
func test_the_plan_names_only_what_is_missing() -> void:
	var plan := StationPlan.new()
	add_child(auto_free(plan))
	plan.size = Vector2(628, 580)
	assert_array(StationPlan.PIECES.keys()).contains_exactly_in_any_order(GameState.station_pieces())
	var all := PackedStringArray(GameState.station_pieces().map(Sections.label))
	for out: PackedStringArray in [all, PackedStringArray([Sections.label(Sections.SOLAR_ARRAY_2)]), PackedStringArray()]:
		plan.show_missing(out)
		await get_tree().process_frame
		await get_tree().process_frame
		assert_array(Array(plan.written())).contains_exactly_in_any_order(Array(out))


## A cell with a drop left in it still shows one slot, and only a full one shows them all.
func test_the_cells_slots() -> void:
	assert_int(ShipFigure.slots(0.0)).is_equal(0)
	assert_int(ShipFigure.slots(0.01)).is_equal(1)
	assert_int(ShipFigure.slots(0.5)).is_equal(4)
	assert_int(ShipFigure.slots(1.0)).is_equal(8)
