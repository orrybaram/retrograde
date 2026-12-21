extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")


const SAVE_FILE := "user://station_page_test_save.cfg"

var _gs: GameState
var _ship: Ship
var _station: SpaceStation
var _fleet: CrewFleet
var _dialogue: SpacePortDialogue
var _was_active: bool
var _was_file: String


func before_test() -> void:
	_was_active = Playtest.active
	_was_file = Pilots.save_file
	Playtest.active = true
	Pilots.save_file = SAVE_FILE
	RobotRadio.reset()
	_gs = GameState.new()
	_gs.set_process(false)
	add_child(_gs)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	add_child(_ship)
	_ship.global_position = Vector2(50000, 50000)
	_station = load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	add_child(_station)
	_gs.progress.set_stage(Progress.Stage.ORDINARY)
	Gear.start(_gs.progress)
	_gs.make_station_intact()
	Calendar.restore(2)
	_fleet = CrewFleet.new()
	_fleet.set_process(false)
	add_child(_fleet)
	await get_tree().process_frame
	_fleet.build(Progress.Stage.ORDINARY)
	for s in _fleet.ships():
		s.set_process(false)
	_dialogue = load("res://ui/SpacePortDialogue.tscn").instantiate() as SpacePortDialogue
	add_child(_dialogue)


func after_test() -> void:
	_dialogue.free()
	await get_tree().process_frame
	_fleet.free()
	_gs.free()
	_station.free()
	_ship.free()
	RobotRadio.reset()
	Calendar.restore(Calendar.FIRST_DAY)
	Playtest.active = _was_active
	Pilots.save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


func _port() -> SpacePort:
	for node in get_tree().get_nodes_in_group("space_ports"):
		if _station.is_ancestor_of(node):
			return node as SpacePort
	return null


func _open() -> void:
	_dialogue.open_dialogue(_port())
	_talk().skip()


func _talk() -> TalkLog:
	return _dialogue.station_page().talk()


func _press(action: StringName, skip := true) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	_dialogue._input(ev)
	if skip:
		_talk().skip()


func _take(text: String, skip := true) -> void:
	var at := Array(_talk().replies()).find(text)
	assert_int(at).override_failure_message("no reply '%s' in %s" % [text, _talk().replies()]).is_greater_equal(0)
	while _talk().selected() != at:
		_press(&"menu_down")
	_press(&"menu_accept", skip)


func test_it_opens_in_the_corridor_on_the_crew_then_turning_in() -> void:
	_open()
	assert_str(_dialogue._frame.place()).is_equal("CORRIDOR")
	assert_str(_dialogue._frame.message()).is_equal("READY")
	assert_array(Array(_talk().replies())).contains_exactly([
		"See what Ollo's cooking", "Climb up to Kit in the tower", Said.t(CrewTalk.REST)])
	assert_str(_dialogue.selected_label()).is_equal("See what Ollo's cooking")


func test_a_moment_opens_on_the_room_then_is_gone() -> void:
	_open()
	_take("See what Ollo's cooking", false)
	assert_str(_dialogue.station_page().place()).is_equal("GALLEY")
	_talk().skip()
	assert_str(_dialogue.station_page().place()).is_equal("CORRIDOR")
	assert_str(_talk().last_said("OLLO")).is_equal("It's mostly stew.")
	assert_array(Array(_talk().replies())).contains_exactly(["Climb up to Kit in the tower", Said.t(CrewTalk.REST)])
	_dialogue.close_dialogue()
	_open()
	assert_array(Array(_talk().replies())).not_contains(["See what Ollo's cooking"])


func test_leaving_mid_moment_counts_as_read() -> void:
	_open()
	_take("See what Ollo's cooking", false)
	_press(&"menu_back", false)
	assert_bool(_dialogue.visible).is_false()
	assert_bool(CrewTalk.was_heard(_gs.progress, "pot")).is_true()


func test_ollo_is_not_in_while_his_ship_is_out() -> void:
	_fleet.ship("OLLO").phase = CrewShip.Phase.CUTTING
	_open()
	assert_array(Array(_talk().replies())).contains_exactly([
		"Climb up to Kit in the tower", "Sit down with Dalla in the galley", Said.t(CrewTalk.REST)])


func test_a_case_of_beer_gets_the_disk_from_ollo() -> void:
	_open()
	assert_array(Array(_talk().replies())).not_contains([Said.t(CrewTalk.DISK["text"])])
	_dialogue.close_dialogue()
	TraderStock.record_supply(_gs.progress, TraderStock.BEER, 2)
	_gs.progress.flag(Progress.SALVAGE_TAUGHT)
	var log_ui := auto_free(load("res://ui/log/LogUI.tscn").instantiate()) as LogUI
	add_child(log_ui)
	_open()
	_take(Said.t(CrewTalk.DISK["text"]))
	assert_array(Array(_talk().transcript())).contains([Said.t(CrewTalk.DISK["lines"][5][1])])
	assert_bool(log_ui.visible).override_failure_message("waits for you to take it").is_false()
	assert_array(Array(_talk().replies())).contains_exactly([Said.t(CrewTalk.TAKE_DISK["text"])])
	_press(&"menu_back")
	assert_bool(_dialogue.visible).override_failure_message("no walking off without it").is_true()
	_take(Said.t(CrewTalk.TAKE_DISK["text"]))
	assert_bool(_gs.progress.flagged(Progress.MANUAL_MARKED)).is_true()
	assert_bool(log_ui.visible).is_true()
	log_ui._shutter._turn.custom_step(1.0)
	var tab := log_ui._tabs[LogUI.SHIP_TAB] as ManualTab
	assert_str(log_ui.active_tab_title()).is_equal("SHIP")
	assert_bool(tab.disk().is_running()).is_true()
	log_ui.close_log()
	get_tree().paused = false
	assert_array(Array(_talk().replies())).contains([Said.t(CrewTalk.REST)])
	assert_array(Array(_talk().replies())).not_contains([Said.t(CrewTalk.DISK["text"])])


func test_replies_never_cover_the_last_line() -> void:
	_open()
	var talk := _talk()
	await get_tree().process_frame
	talk.clear()
	for i in 30:
		talk.write(TalkLog.Kind.PROSE, "Line %d of a long scene that keeps on going across the table." % i)
	talk.skip()
	while talk.is_paused():
		talk._turn()
		talk.skip()
	_dialogue.station_page().resume()
	await get_tree().process_frame
	var last := talk._lines.get_child(-1) as Control
	assert_float(last.get_global_rect().end.y).is_less_equal(talk._choices.get_global_rect().position.y)


func test_reading_a_moment_saves() -> void:
	var saves := [0]
	_dialogue.purchased.connect(func() -> void: saves[0] += 1)
	_open()
	assert_int(saves[0]).is_equal(0)
	_take("See what Ollo's cooking")
	assert_int(saves[0]).is_equal(1)


func test_turning_in_stands_apart_at_the_end() -> void:
	_gs.cell.spend(60.0)
	_open()
	var last: Dictionary = _talk()._shown.back()
	assert_str(last["text"]).is_equal(Said.t(CrewTalk.REST))
	assert_bool(last["apart"]).is_true()
	assert_str(last["right"]).is_equal("END DAY")
	var asked := [0]
	_dialogue.rest_requested.connect(func() -> void: asked[0] += 1)
	_take(Said.t(CrewTalk.REST))
	assert_int(asked[0]).is_equal(1)


func test_a_full_battery_gets_back_up_again() -> void:
	_gs.cell.refill()
	var asked := [0]
	_dialogue.rest_requested.connect(func() -> void: asked[0] += 1)
	_open()
	assert_str(_talk()._shown.back()["right"]).is_equal("BATTERY FULL")
	_take(Said.t(CrewTalk.REST))
	assert_int(asked[0]).is_equal(0)
	assert_bool(_dialogue.visible).is_true()
	assert_str(_talk().transcript()[-1]).is_equal(Said.t(CrewTalk.NOT_TIRED[0][1]))


func test_the_cursor_starts_on_turning_in_only_when_spent() -> void:
	_gs.cell.spend(60.0)
	_open()
	assert_str(_dialogue.selected_label()).is_not_equal(Said.t(CrewTalk.REST))
	_dialogue.close_dialogue()
	_gs.cell.empty()
	_open()
	assert_str(_dialogue.selected_label()).is_equal(Said.t(CrewTalk.REST))


func test_the_ship_is_only_there_with_a_part_to_see_to() -> void:
	_open()
	assert_array(Array(_talk().replies())).not_contains([Said.t(CrewTalk.SHIP)])
	_dialogue.close_dialogue()
	var id := "test_part"
	_gs.cradled = PackedStringArray([id])
	_open()
	_take("%s (1 part waiting)" % Said.t(CrewTalk.SHIP), false)
	assert_str(_dialogue._page).is_equal("ship")
	assert_str(_dialogue._frame.place()).is_equal("SHIP")
	assert_str(_dialogue.selected_label()).is_equal("FIT %s" % Components.label(id))
	_press(&"menu_back")
	assert_str(_dialogue._page).is_equal("station")
	assert_bool(_dialogue.visible).is_true()
	assert_array(Array(_talk().replies())).contains(["%s (1 part waiting)" % Said.t(CrewTalk.SHIP)])


func test_the_mechanical_bay() -> void:
	Calendar.restore(MechBay.FIRST_DAY)
	var saves := [0]
	_dialogue.purchased.connect(func() -> void: saves[0] += 1)
	_open()
	assert_array(Array(_talk().replies())).contains_exactly(["Look in on the mechanical bay", Said.t(CrewTalk.REST)])
	_take("Look in on the mechanical bay")
	assert_str(_dialogue.station_page().place()).is_equal("MECHANICAL BAY")
	assert_array(Array(_talk().replies())).contains_exactly([
		"Look under the tarp", "Go through the drawers", "Check the lockers", "Look under the bench",
		"Go through the coat by the hatch", "Back to the corridor"])
	assert_array(Array(_talk().dimmed())).is_empty()
	_take("Go through the drawers")
	assert_array(Array(_talk().dimmed())).contains_exactly(["Go through the drawers again"])
	assert_int(saves[0]).is_equal(1)
	assert_str(_dialogue.station_page().place()).override_failure_message("still in it").is_equal("MECHANICAL BAY")
	_take("Back to the corridor")
	assert_str(_dialogue.station_page().place()).is_equal("CORRIDOR")
	assert_array(Array(_talk().dimmed())).override_failure_message("more to find in it").not_contains(["Look in on the mechanical bay"])
	_take("Look in on the mechanical bay")
	assert_str(_talk().transcript()[-1]).is_equal(Said.t(MechBay.ENTER_AGAIN[0][1]))
	_take("Look under the tarp")
	_press(&"menu_back")
	assert_bool(_dialogue.visible).is_false()
	_open()
	assert_str(_dialogue.station_page().place()).is_equal("CORRIDOR")
	_take("Look in on the mechanical bay")
	assert_array(Array(_talk().replies())).contains(["Look under the tarp again", "Go through the drawers again", "Check the lockers"])
	for spot in ["Check the lockers", "Look under the bench", "Go through the coat by the hatch"]:
		_take(spot)
	_take("Give the bottom drawer a kick")
	assert_str(_talk().transcript()[-1]).contains("1039")
	assert_str(_dialogue.station_page().place()).is_equal("MECHANICAL BAY")
	_take("Back to the corridor")
	_press(&"menu_back")
	Calendar.restore(MechBay.FIRST_DAY + CrewTalk.DAYS.size())
	_open()
	assert_array(Array(_talk().dimmed())).override_failure_message("all of it found").contains(["Look in on the mechanical bay"])
	_take("Look in on the mechanical bay")
	assert_str(_talk().transcript()[-1]).is_equal(Said.t(MechBay.ENTER_OPEN[0][1]))
	assert_array(Array(_talk().replies())).contains(["Look in the bottom drawer again", "Look under the bench again"])
	_take("Back to the corridor")
	_press(&"menu_back")
	_gs.progress.flag(Progress.SERVICE_KEY)
	_open()
	assert_array(Array(_talk().replies())).override_failure_message("the key is in: the bay is done").contains_exactly([Said.t(CrewTalk.REST)])


func test_esc_closes_it_even_mid_line() -> void:
	_dialogue.open_dialogue(_port())
	assert_bool(_talk().busy()).is_true()
	_press(&"menu_back", false)
	assert_bool(_dialogue.visible).is_false()


func test_after_the_storm_nobody_is_aboard() -> void:
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	_gs.progress.flag(Progress.CORE_STARTED)
	_open()
	assert_array(Array(_talk().replies())).contains_exactly(["Look in the galley", Said.t(CrewTalk.REST)])
	_take("Look in the galley")
	assert_array(Array(_talk().replies())).contains_exactly([Said.t(CrewTalk.REST)])
