extends GdUnitTestSuite

## SR-7's dish coming back on the air (CommDish.ping) puts the hauler down on Veld on the
## minimap as a ping (and a search area on the chart from far off), until the ship flies close enough to
## name it.

var _gs: GameState

func before_test() -> void:
	_gs = auto_free(GameState.new())
	add_child(_gs)

func _wreck() -> HaulerWreck:
	var veld := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	veld.name = "Veld"
	veld.radius = 2400.0
	veld.enable_orbiting = false
	add_child(veld)
	var wreck: HaulerWreck = auto_free(HaulerWreck.new())
	veld.add_child(wreck)
	wreck.set_process(false)  # driven by hand
	return wreck


func test_nothing_on_the_scope_before_the_dish_pings() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var t := HaulerWreckMinimapTarget.new(_wreck())
	assert_bool(t.is_minimap_visible()).is_false()


func test_the_dish_ping_puts_it_on_the_scope() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var wreck := _wreck()
	var t := HaulerWreckMinimapTarget.new(wreck)
	wreck.on_dish_ping()
	assert_bool(t.is_minimap_visible()).is_true()
	assert_bool(t.is_ping()).is_true()
	assert_vector(t.get_minimap_position()).is_equal(wreck.global_position)


func test_it_hears_the_dish_from_across_the_system() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var wreck := _wreck()
	var dish: CommDish = auto_free(CommDish.new())
	dish.add_child(Polygon2D.new())  # a part to glow
	add_child(dish)
	dish.global_position = wreck.global_position + Vector2(22000, 0)  # SR-7 to Veld's ground
	dish.ping()
	assert_bool(wreck.heard).override_failure_message("an answer, not instant").is_false()
	assert_float(CommDish.DISH_ANSWER_DELAY).is_less(StationPower.PING_WATCH)
	await await_millis(int(CommDish.DISH_ANSWER_DELAY * 1000.0) + 200)
	assert_bool(wreck.heard).is_true()


func test_it_goes_quiet_once_identified() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var wreck := _wreck()
	var t := HaulerWreckMinimapTarget.new(wreck)
	wreck.on_dish_ping()
	wreck.identify_if_near(wreck.global_position)
	assert_bool(t.is_minimap_visible()).is_false()


func test_a_load_after_the_cold_start_has_it_pinging() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var wreck := _wreck()
	EventBus.planets_restored.emit()
	assert_bool(HaulerWreckMinimapTarget.new(wreck).is_minimap_visible()).is_true()


func test_a_new_game_takes_it_off_the_scope() -> void:
	var wreck := _wreck()
	wreck.on_dish_ping()
	EventBus.planets_restored.emit()
	assert_bool(wreck.heard).is_false()


## Heard from across the system, the wreck is a search area on the chart, not a bearing:
## it holds the wreck off centre, and closes once the ship has the wreck in scope range.
func test_once_heard_it_is_a_search_area() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var wreck := _wreck()
	var t := HaulerWreckMinimapTarget.new(wreck)
	var list: Array[MinimapTarget] = [t]
	assert_array(Minimap.search_areas_of(list, _gs.progress)).override_failure_message("unheard, no area").is_empty()
	wreck.on_dish_ping()
	var areas := Minimap.search_areas_of(list, _gs.progress)
	assert_int(areas.size()).is_equal(1)
	assert_float(areas[0]["radius"]).is_equal(3000.0)
	var off: float = (areas[0]["center"] as Vector2).distance_to(wreck.global_position)
	assert_bool(off > 0.0 and off <= 0.7 * 3000.0 + 0.01).override_failure_message("inside, off centre: %f" % off).is_true()
	_gs.progress.mark(Progress.PINPOINTED, t.search_key())
	assert_array(Minimap.search_areas_of(list, _gs.progress)).is_empty()
