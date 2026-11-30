extends GdUnitTestSuite

## The hauler down on Veld goes on the minimap as a ping, held on the rim for its bearing,
## once the big derelict's computer has been read (Progress.READ_COMPUTERS), until the ship
## flies close enough to name it. SR-7's dish no longer reaches it: the derelict answers.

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


func test_nothing_on_the_scope_after_the_cold_start() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var wreck := _wreck()
	EventBus.planets_restored.emit()
	assert_bool(HaulerWreckMinimapTarget.new(wreck).is_minimap_visible()).is_false()


func test_it_does_not_listen_to_the_dish() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var wreck := _wreck()
	assert_bool(wreck.is_in_group("dish_listeners")).is_false()
	assert_bool(wreck.has_method("on_dish_ping")).is_false()


func test_reading_the_computer_puts_it_on_the_scope() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var wreck := _wreck()
	var t := HaulerWreckMinimapTarget.new(wreck)
	_gs.progress.mark(Progress.READ_COMPUTERS, BigDerelict.FIRST)
	assert_bool(wreck.heard).is_true()
	assert_bool(t.is_minimap_visible()).is_true()
	assert_bool(t.is_ping()).is_true()
	assert_bool(t.pins_to_edge()).override_failure_message("gives the bearing from anywhere").is_true()
	assert_vector(t.get_minimap_position()).is_equal(wreck.global_position)


func test_another_computer_says_nothing_of_it() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var wreck := _wreck()
	_gs.progress.mark(Progress.READ_COMPUTERS, "derelict_99")
	assert_bool(wreck.heard).is_false()


func test_it_goes_quiet_once_identified() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var wreck := _wreck()
	var t := HaulerWreckMinimapTarget.new(wreck)
	_gs.progress.mark(Progress.READ_COMPUTERS, BigDerelict.FIRST)
	wreck.identify_if_near(wreck.global_position)
	assert_bool(t.is_minimap_visible()).is_false()


## An old save: the core running, the hauler never named and no computer read. It is not
## on the scope, but flying near still names it.
func test_an_old_save_can_still_name_it_by_flying_near() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var wreck := _wreck()
	EventBus.planets_restored.emit()
	assert_bool(wreck.heard).is_false()
	assert_bool(wreck.identify_if_near(wreck.global_position)).is_true()
	assert_bool(wreck.is_identified()).is_true()



## That old save named it by flying near, then reads the derelict's computer anyway: the
## hauler is heard, but there is nothing left to pin.
func test_an_old_save_named_by_flying_near_pins_nothing_on_a_later_read() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var wreck := _wreck()
	EventBus.planets_restored.emit()
	wreck.identify_if_near(wreck.global_position)
	_gs.progress.mark(Progress.READ_COMPUTERS, BigDerelict.FIRST)
	assert_bool(wreck.heard).is_true()
	assert_bool(HaulerWreckMinimapTarget.new(wreck).is_minimap_visible()).is_false()

func test_a_load_after_the_read_has_it_pinging() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	_gs.progress.mark(Progress.READ_COMPUTERS, BigDerelict.FIRST)
	var wreck := _wreck()
	wreck.heard = false
	EventBus.planets_restored.emit()
	assert_bool(HaulerWreckMinimapTarget.new(wreck).is_minimap_visible()).is_true()


func test_a_new_game_takes_it_off_the_scope() -> void:
	var wreck := _wreck()
	wreck.heard = true
	EventBus.planets_restored.emit()
	assert_bool(wreck.heard).is_false()
