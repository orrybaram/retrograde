extends GdUnitTestSuite

## The cell gauge on the dial's left arc (CellGauge): ten amber blocks climbing from the
## bottom, red from LOW down; its name at the arc's foot, which gives way to a blinking
## REST on reserve; a spend flashes the stretch it took. And the BoostGauge's Aux notch
## follows the cell's ceiling.


func _gauge() -> CellGauge:
	var gauge := auto_free(CellGauge.new()) as CellGauge
	add_child(gauge)
	return gauge


func test_it_lights_ten_blocks_from_the_bottom_and_fills_the_top_one_partway() -> void:
	assert_int(CellGauge.lit_blocks(1.0)).is_equal(10)
	assert_int(CellGauge.lit_blocks(0.25)).is_equal(3)
	assert_int(CellGauge.lit_blocks(0.001)).is_equal(1)
	assert_int(CellGauge.lit_blocks(0.0)).is_equal(0)
	assert_float(CellGauge.block_fill(0.25, 0)).is_equal(1.0)
	assert_float(CellGauge.block_fill(0.25, 2)).is_equal_approx(0.5, 0.0001)
	assert_float(CellGauge.block_fill(0.25, 3)).is_equal(0.0)
	# The bottom of the sweep is the bottom-left of the dial, the top its top-left
	assert_float(Vector2.from_angle(CellGauge.angle_at(0.0)).y).is_greater(0.0)
	assert_float(Vector2.from_angle(CellGauge.angle_at(1.0)).y).is_less(0.0)
	assert_float(Vector2.from_angle(CellGauge.angle_at(0.5)).x).is_less(0.0)


func test_blue_when_ok_red_once_it_warns() -> void:
	assert_object(CellGauge.color_for(Cell.level_for(Cell.LENGTH))).is_equal(Colors.GAUGE_BATTERY)
	assert_object(CellGauge.color_for(Cell.level_for(Cell.LENGTH * 0.29))).is_equal(Colors.DANGER)
	assert_object(CellGauge.color_for(Cell.level_for(0.0))).is_equal(Colors.DANGER)


func test_rest_shows_only_on_reserve() -> void:
	var gauge := _gauge()
	gauge.set_cell(1.0, Cell.Level.OK)
	assert_bool(gauge.shows_rest()).is_false()
	gauge.set_cell(0.2, Cell.Level.LOW)
	assert_bool(gauge.shows_rest()).is_false()
	gauge.set_cell(0.0, Cell.Level.RESERVE, 0.8)
	assert_bool(gauge.shows_rest()).is_true()
	assert_bool(gauge.is_processing()).is_true()  # REST blinks
	gauge.set_cell(1.0, Cell.Level.OK)
	assert_bool(gauge.shows_rest()).is_false()
	assert_bool(CellGauge.tag_lit(0.1)).is_true()
	assert_bool(CellGauge.tag_lit(0.6)).is_false()


func test_low_blinks_its_name_and_ok_holds_still() -> void:
	var gauge := _gauge()
	gauge.set_cell(0.2, Cell.Level.LOW)
	assert_bool(gauge.is_processing()).is_true()
	gauge.set_cell(1.0, Cell.Level.OK)
	gauge._process(CellGauge.FLASH_TIME + 0.01)
	assert_bool(gauge.is_processing()).is_false()


func test_a_spend_flashes_the_blocks_it_took_and_the_drain_does_not() -> void:
	var gauge := _gauge()
	gauge.set_cell(0.5, Cell.Level.OK)
	assert_float(gauge.flash).is_equal(0.0)  # the first feed only sets it
	# A frame's drain
	gauge.set_cell(0.5 - 0.02 / Cell.LENGTH, Cell.Level.OK)
	assert_float(gauge.flash).is_equal(0.0)
	# A ping
	var before := gauge.ratio
	gauge.set_cell(before - Cell.PING_COST / Cell.LENGTH, Cell.Level.OK)
	assert_float(gauge.flash).is_equal(CellGauge.FLASH_TIME)
	assert_float(gauge.flash_to).is_equal_approx(before, 0.0001)
	assert_float(gauge.flash_from).is_equal_approx(before - Cell.PING_COST / Cell.LENGTH, 0.0001)
	assert_bool(gauge.is_processing()).is_true()
	# It fades away on its own
	gauge._process(CellGauge.FLASH_TIME + 0.01)
	assert_float(gauge.flash).is_equal(0.0)
	assert_bool(gauge.is_processing()).is_false()
	# A refill never flashes
	gauge.set_cell(1.0, Cell.Level.OK)
	assert_float(gauge.flash).is_equal(0.0)


## A load or the dev panel sets the cell outright (Cell.jumps): no flash, however far it drops.
func test_a_jump_never_flashes() -> void:
	var gauge := _gauge()
	var cell := Cell.new()
	cell.restore(1000.0)
	gauge.set_cell(cell.ratio(), cell.level(), cell.reserve_ratio(), cell.jumps)
	cell.restore(200.0)
	gauge.set_cell(cell.ratio(), cell.level(), cell.reserve_ratio(), cell.jumps)
	assert_float(gauge.flash).is_equal(0.0)
	cell.set_left(50.0)
	gauge.set_cell(cell.ratio(), cell.level(), cell.reserve_ratio(), cell.jumps)
	assert_float(gauge.flash).is_equal(0.0)
	# ...but a spend after it still does
	cell.spend(10.0)
	gauge.set_cell(cell.ratio(), cell.level(), cell.reserve_ratio(), cell.jumps)
	assert_float(gauge.flash).is_equal(CellGauge.FLASH_TIME)


func test_a_spend_onto_the_reserve_flashes_the_last_of_the_cell() -> void:
	var gauge := _gauge()
	gauge.set_cell(0.01, Cell.Level.LOW)
	gauge.set_cell(0.0, Cell.Level.RESERVE, 0.95)
	assert_float(gauge.flash).is_greater(0.0)
	assert_float(gauge.flash_from).is_equal(0.0)
	assert_float(gauge.flash_to).is_equal_approx(0.01, 0.0001)


func test_the_aux_notch_follows_the_cells_ceiling_with_a_ghost_at_one_x() -> void:
	var boost := auto_free(BoostGauge.new()) as BoostGauge
	add_child(boost)
	assert_float(boost.cruise_notch_angle()).is_equal_approx(BoostGauge.engine_angle(1.0), 0.0001)
	var cell := Cell.new()
	cell.set_left(Cell.LENGTH * 0.15)
	boost.set_cell(cell.aux_ceiling(), Colors.DANGER)
	assert_float(boost.aux_ceiling).is_equal_approx(0.75, 0.0001)
	assert_float(boost.cruise_notch_angle()).is_equal_approx(BoostGauge.engine_angle(0.75), 0.0001)
	# Lower thrust sits further down the bar (toward its 0x end at the bottom)
	assert_float(boost.cruise_notch_angle()).is_greater(BoostGauge.engine_angle(1.0))
	assert_object(boost.notch_color).is_equal(Colors.DANGER)
	cell.empty()
	boost.set_cell(cell.aux_ceiling(), Colors.DANGER)
	assert_float(boost.cruise_notch_angle()).is_equal_approx(BoostGauge.engine_angle(Cell.FLOOR), 0.0001)
