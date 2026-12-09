extends GdUnitTestSuite

## SRV-7's observatory globe (Observatory) and string lights (#354, StationGoodLook): an empty
## frame and no lights until bought, up at once on the purchase, kept through a resumed ledger,
## and the glass and lights gone from the wrecked station once the storm has hit while the
## goods stay in the ledger.

var _gs: GameState
var _globe: Observatory
var _lights: StringLights


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	_gs.make_station_intact()
	_globe = load("res://entities/structures/sr7/Observatory.tscn").instantiate() as Observatory
	add_child(_globe)
	_lights = StringLights.new()
	add_child(_lights)
	await get_tree().process_frame


func after_test() -> void:
	_globe.free()
	_lights.free()


func test_each_look_is_found_by_its_good() -> void:
	assert_object(Observatory.find(get_tree())).is_same(_globe)
	assert_object(StationGoodLook.find(get_tree(), StationGoods.LIGHTS)).is_same(_lights)


func test_hidden_while_not_owned() -> void:
	assert_bool(_globe.built).override_failure_message("no globe yet").is_false()
	assert_bool((_globe.get_node("Glass") as CanvasItem).visible).override_failure_message("no glass yet").is_false()
	assert_bool(_lights.shown()).override_failure_message("no lights yet").is_false()


func test_shown_at_once_when_bought() -> void:
	StationGoods.record(_gs.progress, StationGoods.OBSERVATORY, 2)
	assert_bool(_globe.built).override_failure_message("the globe up on the purchase").is_true()
	assert_bool((_globe.get_node("Glass") as CanvasItem).visible).override_failure_message("its glass").is_true()
	assert_bool(_lights.shown()).override_failure_message("the lights not bought").is_false()
	StationGoods.record(_gs.progress, StationGoods.LIGHTS, 2)
	assert_bool(_lights.shown()).override_failure_message("the lights up on the purchase").is_true()


func test_shown_when_owned_from_the_start() -> void:
	# owned before the look was built: a station loaded with them bought
	StationGoods.record(_gs.progress, StationGoods.LIGHTS, 2)
	var more := StringLights.new()
	add_child(more)
	assert_bool(more.shown()).is_true()
	more.free()


func test_kept_through_a_resumed_ledger() -> void:
	StationGoods.record(_gs.progress, StationGoods.OBSERVATORY, 2)
	StationGoods.record(_gs.progress, StationGoods.LIGHTS, 2)
	_gs.progress = _gs.progress.resumed()
	EventBus.planets_restored.emit()
	assert_bool(_globe.built).override_failure_message("the globe after a load").is_true()
	assert_bool(_lights.shown()).override_failure_message("the lights after a load").is_true()


func test_gone_from_the_wreck_once_the_storm_has_hit() -> void:
	StationGoods.record(_gs.progress, StationGoods.OBSERVATORY, 2)
	StationGoods.record(_gs.progress, StationGoods.LIGHTS, 2)
	_gs.progress.flag(Progress.STORM_HIT)
	SpaceStation.refresh_all(get_tree())
	assert_bool((_globe.get_node("Glass") as CanvasItem).visible).override_failure_message("no glass on the wreck").is_false()
	assert_bool(_lights.shown()).override_failure_message("no lights on the wreck").is_false()
	for id in [StationGoods.OBSERVATORY, StationGoods.LIGHTS]:
		assert_bool(StationGoods.owns(_gs.progress, id)).override_failure_message("%s still in the ledger" % id).is_true()
	EventBus.planets_restored.emit()
	assert_bool(_lights.shown()).override_failure_message("a load doesn't bring them back").is_false()


func test_the_lights_twinkle_off_their_own_rng() -> void:
	StationGoods.record(_gs.progress, StationGoods.LIGHTS, 2)
	assert_int(_lights.bulbs.size()).is_greater(20)
	var shared := RNG.rng.state
	for i in 10:
		_lights._process(StringLights.TWINKLE_EVERY)
	assert_int(RNG.rng.state).override_failure_message("the shared RNG untouched").is_equal(shared)
