extends GdUnitTestSuite

## The current goal (Objectives.current) climbs one rung of the ladder per thing done, read
## off the Progress ledger alone, so a continue always lands on the right one.

const VELD_GATE := {"name": "Veld", "cost": 600}
const UNNAMED_GATE := {"name": "", "cost": 600}


func _seat_sections(p: Progress, n: int) -> void:
	var ids := Sections.DATA.keys()
	for i in n:
		p.mark(Progress.SEATED_SECTIONS, ids[i])


func _station_whole(p: Progress) -> void:
	_seat_sections(p, Sections.DATA.size())
	p.mark(Progress.SEATED_SECTIONS, Sections.SOLAR_ARRAY_2)


func _core_started(p: Progress) -> void:
	_station_whole(p)
	p.flag(Progress.CORE_STARTED)


func _hauler_named(p: Progress) -> void:
	_core_started(p)
	p.mark(Progress.IDENTIFIED_WRECKS, "hauler")


func _goal(p: Progress, stores := 0, gate := VELD_GATE) -> Dictionary:
	return Objectives.current(p, stores, gate)


func test_a_new_game_returns_the_sections() -> void:
	var g := _goal(Progress.new())
	assert_str(g["text"]).is_equal(Loc.t(Objectives.RETURN_SECTIONS))
	assert_str(g["detail"]).is_equal("0/3")


func test_the_count_climbs_as_sections_are_seated() -> void:
	var p := Progress.new()
	_seat_sections(p, 2)
	assert_str(_goal(p)["detail"]).is_equal("2/3")


func test_the_wing_pushed_home_first_still_waits_on_the_sections() -> void:
	var p := Progress.new()
	p.mark(Progress.SEATED_SECTIONS, Sections.SOLAR_ARRAY_2)
	assert_str(_goal(p)["text"]).is_equal(Loc.t(Objectives.RETURN_SECTIONS))


func test_all_three_seated_asks_for_the_wing() -> void:
	var p := Progress.new()
	_seat_sections(p, 3)
	assert_str(_goal(p)["text"]).is_equal(Loc.t(Objectives.PUSH_WING))
	assert_str(_goal(p)["detail"]).is_empty()


func test_a_whole_station_asks_for_the_core() -> void:
	var p := Progress.new()
	_station_whole(p)
	assert_str(_goal(p)["text"]).is_equal(Loc.t(Objectives.WAKE_CORE))


func test_a_running_core_sends_the_pilot_after_what_answers_the_dish() -> void:
	var p := Progress.new()
	_core_started(p)
	var g := _goal(p)
	assert_str(g["text"]).is_equal(Loc.t(Objectives.FIND_DISH))
	assert_str(g["detail"]).is_equal("TOWARD VELD")


func test_boarding_the_derelict_asks_for_its_computer() -> void:
	var p := Progress.new()
	_core_started(p)
	p.mark(Progress.BOARDED_DERELICTS, BigDerelict.FIRST)
	var g := _goal(p)
	assert_str(g["text"]).is_equal(Loc.t(Objectives.READ_COMPUTER))
	assert_str(g["detail"]).is_empty()


func test_reading_the_computer_sends_the_pilot_to_veld() -> void:
	var p := Progress.new()
	_core_started(p)
	p.mark(Progress.BOARDED_DERELICTS, BigDerelict.FIRST)
	p.mark(Progress.READ_COMPUTERS, BigDerelict.FIRST)
	var g := _goal(p)
	assert_str(g["text"]).is_equal(Loc.t(Objectives.FIND_HAULER))
	assert_str(g["detail"]).is_equal("VELD")


func test_another_derelict_boarded_is_not_this_one() -> void:
	var p := Progress.new()
	_core_started(p)
	p.mark(Progress.BOARDED_DERELICTS, "derelict_99")
	assert_str(_goal(p)["text"]).is_equal(Loc.t(Objectives.FIND_DISH))


func test_an_old_save_with_the_hauler_named_skips_the_derelict() -> void:
	var p := Progress.new()
	_hauler_named(p)
	assert_str(_goal(p)["text"]).is_equal("POWER VELD'S GATE")


func test_the_hauler_named_by_flying_near_skips_the_computer() -> void:
	var p := Progress.new()
	_core_started(p)
	p.mark(Progress.BOARDED_DERELICTS, BigDerelict.FIRST)
	p.mark(Progress.IDENTIFIED_WRECKS, "hauler")
	assert_str(_goal(p)["text"]).is_equal("POWER VELD'S GATE")


func test_an_old_save_that_fitted_the_cargo_bay_is_not_sent_back_to_the_derelict() -> void:
	var p := Progress.new()
	_core_started(p)
	p.mark(Progress.FITTED_COMPONENTS, Objectives.OLD_SAVE_BAY)
	assert_str(_goal(p)["text"]).is_equal("POWER VELD'S GATE")


func test_a_named_hauler_works_toward_the_named_gate() -> void:
	var p := Progress.new()
	_hauler_named(p)
	var g := _goal(p, 320)
	assert_str(g["text"]).is_equal("POWER VELD'S GATE")
	assert_str(g["detail"]).is_equal("320/600 CR")


func test_an_unidentified_gate_is_just_a_gate() -> void:
	var p := Progress.new()
	_hauler_named(p)
	assert_str(_goal(p, 0, UNNAMED_GATE)["text"]).is_equal(Loc.t(Objectives.POWER_A_GATE))


func test_stores_past_the_cost_read_as_enough() -> void:
	var p := Progress.new()
	_hauler_named(p)
	assert_str(_goal(p, 900)["detail"]).is_equal("600/600 CR")


func test_every_module_online_says_the_core_is_waiting() -> void:
	var p := Progress.new()
	_hauler_named(p)
	for key in ["a", "b", "c", "d", "e"]:
		p.mark(Progress.POWERED_GATES, key)
	assert_str(_goal(p, 0, {})["text"]).is_equal(Loc.t(Objectives.MODULES_ONLINE))


func test_no_gates_left_short_of_five_is_no_goal() -> void:
	var p := Progress.new()
	_hauler_named(p)
	assert_str(_goal(p, 0, {})["text"]).is_empty()


func test_the_prologue_shows_no_goal_on_a_whole_running_station() -> void:
	var p := Progress.new()
	_core_started(p)
	p.set_stage(Progress.Stage.DAY_1)
	assert_str(_goal(p)["text"]).is_equal("")
	p.set_stage(Progress.Stage.POST_STORM)
	assert_str(_goal(p)["text"]).is_equal(Loc.t(Objectives.FIND_DISH))
