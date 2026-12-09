extends GdUnitTestSuite

## The garden in SRV-7's observatory globe (#353): nothing at all before the globe is bought,
## then the trellis standing empty before any plant is, each plant going from sprout to grown to full by the days since it was bought
## (Garden.stage_for), shown at once when bought and kept through a resumed ledger, and none
## of it on the wrecked station once the storm has hit.

var _gs: GameState
var _globe: Observatory
var _garden: Garden


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	_gs.make_station_intact()
	Calendar.restore(Calendar.FIRST_DAY)
	StationGoods.record(_gs.progress, StationGoods.OBSERVATORY, Calendar.day)
	_globe = load("res://entities/structures/sr7/Observatory.tscn").instantiate() as Observatory
	add_child(_globe)
	await get_tree().process_frame
	_garden = Garden.find(get_tree())


func after_test() -> void:
	_globe.free()
	Calendar.restore(Calendar.FIRST_DAY)


# --- The stage rule -------------------------------------------------------------------

func test_a_plant_is_a_sprout_on_the_day_then_grown_then_full() -> void:
	assert_int(Garden.stage_for(-1)).is_equal(Garden.Stage.NONE)
	assert_int(Garden.stage_for(0)).is_equal(Garden.Stage.SPROUT)
	assert_int(Garden.stage_for(1)).is_equal(Garden.Stage.GROWN)
	assert_int(Garden.stage_for(2)).is_equal(Garden.Stage.GROWN)
	assert_int(Garden.stage_for(3)).is_equal(Garden.Stage.FULL)
	assert_int(Garden.stage_for(40)).is_equal(Garden.Stage.FULL)


func test_the_stage_counts_from_the_day_bought() -> void:
	var p := Progress.new()
	StationGoods.record(p, StationGoods.VINE, 5)
	assert_int(Garden.stage_of(p, StationGoods.VINE, 5)).is_equal(Garden.Stage.SPROUT)
	assert_int(Garden.stage_of(p, StationGoods.VINE, 7)).is_equal(Garden.Stage.GROWN)
	assert_int(Garden.stage_of(p, StationGoods.VINE, 8)).is_equal(Garden.Stage.FULL)
	assert_int(Garden.stage_of(p, StationGoods.FERN, 8)).override_failure_message("not owned").is_equal(Garden.Stage.NONE)


# --- In the globe ---------------------------------------------------------------------

func test_no_garden_before_the_globe_is_bought() -> void:
	var p := _gs.progress
	p.unmark(Progress.STATION_GOODS, "%s%s%d" % [StationGoods.OBSERVATORY, StationGoods.SEP, Calendar.day])
	StationGoods.record(p, StationGoods.FERN, Calendar.day)  # a dev grant: no globe to stand in
	_globe.refresh()
	_garden.refresh()
	assert_bool(_globe.built).is_false()
	assert_bool(_garden.trellis_shown()).override_failure_message("no trellis without the globe").is_false()
	assert_int(_garden.stage(StationGoods.FERN)).is_equal(Garden.Stage.NONE)
	StationGoods.record(p, StationGoods.OBSERVATORY, Calendar.day)
	assert_bool(_globe.built).override_failure_message("the globe up on the purchase").is_true()
	assert_bool(_garden.trellis_shown()).override_failure_message("the trellis with it").is_true()
	assert_int(_garden.stage(StationGoods.FERN)).is_equal(Garden.Stage.SPROUT)


func test_the_trellis_stands_empty_before_anything_is_bought() -> void:
	assert_object(_garden).is_not_null()
	assert_bool(_garden.trellis_shown()).is_true()
	for id in StationGoods.PLANTS:
		assert_int(_garden.stage(id)).override_failure_message("no %s yet" % id).is_equal(Garden.Stage.NONE)


func test_a_bought_plant_sprouts_at_once_grows_by_the_day_and_keeps_through_a_load() -> void:
	Calendar.restore(2)
	_garden.refresh()
	StationGoods.record(_gs.progress, StationGoods.FERN, Calendar.day)
	assert_int(_garden.stage(StationGoods.FERN)).override_failure_message("a sprout on the day").is_equal(Garden.Stage.SPROUT)
	assert_int(_garden.stage(StationGoods.VINE)).is_equal(Garden.Stage.NONE)

	Calendar.set_day(3)
	assert_int(_garden.stage(StationGoods.FERN)).is_equal(Garden.Stage.GROWN)
	Calendar.set_day(4)
	assert_int(_garden.stage(StationGoods.FERN)).is_equal(Garden.Stage.GROWN)
	Calendar.set_day(5)
	assert_int(_garden.stage(StationGoods.FERN)).is_equal(Garden.Stage.FULL)

	# A load: the ledger comes back from its Store, the day is put back, the world announced
	_gs.progress = _gs.progress.resumed()
	Calendar.restore(5)
	EventBus.planets_restored.emit()
	assert_int(_garden.stage(StationGoods.FERN)).override_failure_message("still full after a load").is_equal(Garden.Stage.FULL)


func test_nothing_shows_on_the_wreck_once_the_storm_has_hit() -> void:
	for id in StationGoods.PLANTS:
		StationGoods.record(_gs.progress, id, Calendar.day)
	assert_int(_garden.stage(StationGoods.MARIGOLD)).is_equal(Garden.Stage.SPROUT)
	_gs.progress.flag(Progress.STORM_HIT)
	SpaceStation.refresh_all(get_tree())
	assert_bool(_garden.trellis_shown()).override_failure_message("no trellis on the wreck").is_false()
	assert_bool(_garden.visible).is_false()
	for id in StationGoods.PLANTS:
		assert_int(_garden.stage(id)).override_failure_message("no %s on the wreck" % id).is_equal(Garden.Stage.NONE)
		assert_bool(StationGoods.owns(_gs.progress, id)).override_failure_message("%s still in the ledger" % id).is_true()
	# A new day doesn't bring them back
	Calendar.set_day(Calendar.day + 3)
	assert_bool(_garden.visible).is_false()
	assert_int(_garden.stage(StationGoods.VINE)).is_equal(Garden.Stage.NONE)
