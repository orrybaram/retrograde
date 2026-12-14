extends GdUnitTestSuite

## Three pilots, a save file each: what a save says about its pilot, who flew last, which is
## empty, and that erasing one leaves the others alone. And where the ship may be saved.

var _was_active := false
var _was_file := ""


## Files of the test's own, as a playtest has (Pilots.save_file).
func before_test() -> void:
	_was_active = Playtest.active
	_was_file = Pilots.save_file
	Playtest.active = true
	Pilots.save_file = "user://pilots_test.cfg"
	Playtest._erase_pilots()
	Pilots.current = 1


func after_test() -> void:
	Playtest._erase_pilots()
	Playtest.active = _was_active
	Pilots.save_file = _was_file
	Pilots.current = 1


func _write(pilot: int, at: float, stores := 0, day := 1, place := "OPEN FLIGHT") -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", stores)
	cfg.set_value("calendar", "day", day)
	cfg.set_value(SaveSnapshot.PILOT_SECTION, SaveSnapshot.SAVED_AT_KEY, at)
	cfg.set_value(SaveSnapshot.PILOT_SECTION, SaveSnapshot.PLACE_KEY, place)
	cfg.set_value(SaveSnapshot.SHIP_LOG_SECTION, SaveSnapshot.SHIP_LOG_TIME_KEY, 600.0)
	cfg.save(Pilots.save_path(pilot))


func test_pilot_one_keeps_the_save_the_game_always_had() -> void:
	assert_str(Pilots.path("user://save.cfg", 1)).is_equal("user://save.cfg")
	assert_str(Pilots.path("user://save.cfg", 2)).is_equal("user://save_2.cfg")
	assert_str(Pilots.path("user://save.cfg", 3)).is_equal("user://save_3.cfg")


func test_the_current_pilot_s_file_is_the_one_saved_to() -> void:
	var gs := auto_free(GameState.new()) as GameState
	Pilots.current = 2
	gs.stores = 55
	Save.save(gs, null)
	assert_bool(Pilots.exists(1)).is_false()
	assert_int(Pilots.card(2)["credits"]).is_equal(55)
	assert_str(Pilots.ago(Pilots.card(2)["at"])).is_equal("JUST NOW")


func test_a_card_says_what_the_save_holds() -> void:
	_write(3, 1000.0, 240, 4, "DOCKED AT SRV-7")
	assert_dict(Pilots.card(3)).is_equal(
		{"day": 4, "credits": 240, "place": "DOCKED AT SRV-7", "played": 600.0, "at": 1000.0})
	assert_dict(Pilots.card(1)).is_empty()


## A save from before any of this was kept in it.
func test_an_old_save_still_makes_a_card() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 12)
	cfg.set_value("stats", "docked_at", "Veld/Rook/SpaceStation/SpacePort")
	cfg.save(Pilots.save_path(1))
	var card := Pilots.card(1)
	assert_int(card["credits"]).is_equal(12)
	assert_str(card["place"]).is_equal("DOCKED")
	assert_float(card["at"]).is_greater(0.0)
	assert_int(Pilots.last_flown()).is_equal(1)


func test_who_flew_last_and_which_is_empty() -> void:
	assert_int(Pilots.last_flown()).is_equal(0)
	assert_int(Pilots.first_empty()).is_equal(1)
	_write(1, 500.0)
	_write(3, 900.0)
	assert_int(Pilots.last_flown()).is_equal(3)
	assert_int(Pilots.first_empty()).is_equal(2)
	_write(2, 100.0)
	assert_int(Pilots.first_empty()).is_equal(0)


func test_erasing_one_leaves_the_others_byte_for_byte() -> void:
	for pilot in [1, 2, 3]:
		_write(pilot, 100.0 * pilot, pilot)
	var one := FileAccess.get_file_as_bytes(Pilots.save_path(1))
	var three := FileAccess.get_file_as_bytes(Pilots.save_path(3))
	Pilots.erase(2)
	assert_bool(Pilots.exists(2)).is_false()
	assert_array(Array(FileAccess.get_file_as_bytes(Pilots.save_path(1)))).is_equal(Array(one))
	assert_array(Array(FileAccess.get_file_as_bytes(Pilots.save_path(3)))).is_equal(Array(three))


func test_times_read_plainly() -> void:
	assert_str(Pilots.span(20.0)).is_equal("UNDER A MINUTE")
	assert_str(Pilots.span(380.0)).is_equal("6 MIN")
	assert_str(Pilots.span(8040.0)).is_equal("2 H 14 MIN")
	assert_str(Pilots.ago(0.0, 30.0)).is_equal("JUST NOW")
	assert_str(Pilots.ago(0.0, 720.0)).is_equal("12 MIN AGO")
	assert_str(Pilots.ago(0.0, 10800.0)).is_equal("3 H AGO")
	assert_str(Pilots.ago(0.0, 90000.0)).is_equal("1 DAY AGO")
	assert_str(Pilots.ago(0.0, 200000.0)).is_equal("2 DAYS AGO")


# --- Where it may be saved ---

func _ship() -> Ship:
	var ship := load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	ship.name = "Ship"
	add_child(auto_free(ship))
	return ship


func test_open_flight_is_calm() -> void:
	var ship := _ship()
	assert_str(Whereabouts.refusal(ship)).is_equal("")
	assert_str(Whereabouts.of(ship)).is_equal("OPEN FLIGHT")


func test_nowhere_else_is() -> void:
	var ship := _ship()
	VoidZone._inside = true
	assert_str(Whereabouts.refusal(ship)).is_equal("NO SAVING IN THE VOID.")
	assert_str(Whereabouts.of(ship)).is_equal("IN THE VOID")
	VoidZone._inside = false
	Rest._resting = true
	assert_str(Whereabouts.refusal(ship)).is_not_empty()
	Rest._resting = false
	Session._launching = true
	assert_str(Whereabouts.refusal(ship)).is_not_empty()
	Session._launching = false
	var machine := ship.state_machine
	var flying := machine.current_state
	machine.current_state = machine.states["HarvestingState"]
	assert_str(Whereabouts.refusal(ship)).is_equal("NO SAVING MID-CUT.")
	machine.current_state = machine.states["BoardedState"]
	assert_str(Whereabouts.refusal(ship)).is_equal("NO SAVING ABOARD A WRECK.")
	var landed := machine.states["LandedState"] as LandedState
	landed._clamp_pending = true
	machine.current_state = landed
	assert_str(Whereabouts.refusal(ship)).is_equal("NO SAVING WHILE DOCKING.")
	landed._clamp_pending = false
	assert_str(Whereabouts.refusal(ship)).is_equal("")
	machine.current_state = machine.states["DestroyedState"]
	assert_str(Whereabouts.refusal(ship)).is_equal("THE SHIP IS LOST.")
	machine.current_state = flying
	assert_str(Whereabouts.refusal(null)).is_equal("THE SHIP IS LOST.")


func test_the_storm_is_no_place_to_save_but_its_berth_is() -> void:
	var gs := auto_free(GameState.new()) as GameState
	add_child(gs)
	var ship := _ship()
	gs.progress.flag(Progress.STORM_HIT)
	gs.progress.set_stage(Progress.Stage.DAY_1)
	assert_bool(StormAftermath.due(gs.progress)).is_true()
	assert_str(Whereabouts.refusal(ship)).is_equal("NO SAVING IN THE STORM.")
	ship.state_machine.current_state = ship.state_machine.states["LandedState"]
	assert_str(Whereabouts.refusal(ship)).is_equal("")


func test_between_layers_waits() -> void:
	var ship := _ship()
	var planet := load("res://entities/Planet/Planet.tscn").instantiate() as Planet
	planet.name = "Sonder"
	planet.enable_orbiting = false
	planet.position = Vector2(50000, 0)
	add_child(auto_free(planet))
	var descent := PlanetDescent.new()
	planet.add_child(descent)
	descent.layer = PlanetDescent.Layer.SINKING
	assert_str(Whereabouts.refusal(ship)).is_equal("NO SAVING ON THE WAY DOWN.")
	descent.layer = PlanetDescent.Layer.RISING
	assert_str(Whereabouts.refusal(ship)).is_equal("NO SAVING ON THE WAY UP.")
