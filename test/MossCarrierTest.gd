extends GdUnitTestSuite

## MOSS's carrier (#351): its schedule (calendar day 2, then every 3rd, in the prologue and
## before the storm), being in on its days and gone on the rest, parked off SRV-7's container
## strip, its berth (a Dockable that takes ships only while it is parked), the trader's dock
## menu, MOSS on the crew channel, and the night-before announcement (RollCall).

const SAVE_FILE := "user://moss_carrier_test_save.cfg"

var _gs: GameState
var _ship: Ship
var _station: SpaceStation
var _carrier: MossCarrier
var _was_active: bool
var _was_file: String
var _heard: Array = []


func before_test() -> void:
	_was_active = Playtest.active
	_was_file = Playtest._save_file
	Playtest.active = true
	Playtest._save_file = SAVE_FILE
	RobotRadio.reset()
	RobotRadio.silence()
	MossCarrier.force = MossCarrier.Force.AUTO
	_heard.clear()
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	_gs.make_station_intact()
	Calendar.restore(Calendar.FIRST_DAY)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	add_child(_ship)
	_ship.global_position = Vector2(50000, 50000)  # well away, so MOSS doesn't hail it
	_station = load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	add_child(_station)
	await get_tree().process_frame
	_carrier = MossCarrier.find(get_tree())


func after_test() -> void:
	MossCarrier.force = MossCarrier.Force.AUTO
	_station.free()
	_ship.free()
	RobotRadio.reset()
	Calendar.restore(Calendar.FIRST_DAY)
	Playtest.active = _was_active
	Playtest._save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


func _progress_at(stage: Progress.Stage) -> Progress:
	var p := Progress.new()
	p.set_stage(stage)
	return p


## The carrier as a load on calendar `day` puts it.
func _restored_on(day: int) -> void:
	Calendar.restore(day)
	_carrier.refresh()


# --- The schedule ---------------------------------------------------------------------

func test_it_comes_on_day_two_then_every_third_day() -> void:
	var p := _progress_at(Progress.Stage.ORDINARY)
	for day in [2, 5, 8, 11]:
		assert_bool(MossCarrier.in_on(day, p)).override_failure_message("in on day %d" % day).is_true()
	for day in [1, 3, 4, 6, 7, 9]:
		assert_bool(MossCarrier.in_on(day, p)).override_failure_message("out on day %d" % day).is_false()
	assert_int(MossCarrier.visit(2)).is_equal(0)
	assert_int(MossCarrier.visit(5)).is_equal(1)
	assert_int(MossCarrier.visit(8)).is_equal(2)


func test_it_never_comes_once_the_storm_has_hit_or_after_the_prologue() -> void:
	var hit := _progress_at(Progress.Stage.OPEN)
	hit.flag(Progress.STORM_HIT)
	assert_bool(MossCarrier.in_on(5, hit)).is_false()
	assert_bool(MossCarrier.in_on(8, hit)).is_false()
	var after := _progress_at(Progress.Stage.POST_STORM)
	for day in [2, 5, 8]:
		assert_bool(MossCarrier.in_on(day, after)).is_false()
	assert_bool(MossCarrier.in_on(2, null)).is_false()


func test_the_dev_override_forces_it_in_or_out_whatever_the_day() -> void:
	var p := _progress_at(Progress.Stage.DAY_1)
	MossCarrier.force = MossCarrier.Force.IN
	assert_bool(MossCarrier.is_in(3, p)).is_true()
	MossCarrier.force = MossCarrier.Force.OUT
	assert_bool(MossCarrier.is_in(2, p)).is_false()
	MossCarrier.force = MossCarrier.Force.AUTO
	assert_bool(MossCarrier.is_in(2, p)).is_true()


# --- On the minimap ---------------------------------------------------------------------

func test_the_minimap_charts_it_as_its_green_hull_only_while_it_is_in() -> void:
	var t := MossCarrierMinimapTarget.new(_carrier, MossCarrier.hull_boxes(), MossCarrier.spine_box())
	assert_bool(t.is_charted()).is_true()
	assert_object(t.echo_color()).is_equal(Colors.FRIENDLY)
	_restored_on(3)
	assert_bool(t.is_minimap_visible()).override_failure_message("out: not on the scope").is_false()
	assert_bool(t.chart_outline().is_empty()).is_true()
	_restored_on(2)
	assert_bool(t.is_minimap_visible()).is_true()
	assert_vector(t.get_minimap_position()).is_equal(_carrier.global_position)
	var outline := t.chart_outline()
	assert_int(outline.size()).override_failure_message("one joined hull").is_equal(1)
	var hull := Rect2(outline[0][0], Vector2.ZERO)
	for p in outline[0]:
		hull = hull.expand(p)
	for box in MossCarrier.hull_boxes():
		var at := _carrier.global_transform * box.get_center()
		assert_bool(hull.grow(1.0).has_point(at)).override_failure_message("covers every hull").is_true()


func test_its_hull_boxes_all_join_on_the_spine() -> void:
	var shape := MossCarrierMinimapTarget.silhouette(MossCarrier.hull_boxes(), MossCarrier.spine_box())
	assert_bool(shape.is_empty()).is_false()


# --- In and out by the day ---------------------------------------------------------------

func test_it_is_part_of_srv7_and_in_only_on_its_days() -> void:
	assert_object(_carrier).is_not_null()
	assert_bool(_station.is_ancestor_of(_carrier)).is_true()
	for day in [1, 3, 4, 6]:
		_restored_on(day)
		assert_bool(_carrier.present).override_failure_message("out on day %d" % day).is_false()
		assert_bool(_carrier.visible).is_false()
	for day in [2, 5, 8]:
		_restored_on(day)
		assert_bool(_carrier.present).override_failure_message("in on day %d" % day).is_true()
		assert_bool(_carrier.is_parked()).override_failure_message("a load finds it parked").is_true()
		assert_bool(_carrier.visible).is_true()


func test_a_day_of_its_starting_pulls_it_in_and_the_next_one_takes_it_away() -> void:
	Calendar.set_day(2)
	assert_bool(_carrier.present).is_true()
	assert_bool(_carrier.is_parked()).override_failure_message("still pulling in").is_false()
	assert_bool(Dockable.accepts(_carrier.berth())).override_failure_message("no docking while it pulls in").is_false()
	_carrier._process(MossCarrier.ARRIVE_TIME + 0.1)
	assert_bool(_carrier.is_parked()).is_true()
	assert_bool(Dockable.accepts(_carrier.berth())).is_true()
	Calendar.set_day(3)
	assert_bool(_carrier.present).is_false()
	assert_bool(Dockable.accepts(_carrier.berth())).is_false()
	Calendar.set_day(5)
	assert_bool(_carrier.present).is_true()


func test_on_its_day_it_holds_off_until_the_pilot_has_left_srv7() -> void:
	_ship.global_position = _carrier.global_position + Vector2(0, MossCarrier.LEAVE_DISTANCE * 0.5)
	Calendar.set_day(2)
	assert_bool(_carrier.due).is_true()
	assert_bool(_carrier.present).override_failure_message("not in while the pilot is home").is_false()
	assert_bool(_carrier.visible).is_false()
	_carrier._process(1.0)
	assert_bool(_carrier.present).override_failure_message("still home").is_false()
	_ship.global_position = _carrier.global_position + Vector2(0, MossCarrier.LEAVE_DISTANCE + 50.0)
	_carrier._process(0.1)
	assert_bool(_carrier.due).is_false()
	assert_bool(_carrier.present).override_failure_message("in once the pilot is out").is_true()
	assert_bool(_carrier.is_parked()).override_failure_message("pulls in behind them").is_false()
	Calendar.set_day(3)
	assert_bool(_carrier.due).is_false()
	assert_bool(_carrier.present).is_false()


func test_it_stays_away_after_the_storm() -> void:
	_gs.progress.flag(Progress.STORM_HIT)
	_restored_on(5)
	assert_bool(_carrier.present).is_false()
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	_restored_on(8)
	assert_bool(_carrier.present).is_false()


## Off the container strip, below it: clear of the cargo bay's hatch, which is on the strip's
## other side, and of the tower and the solar array's lower wing at either end.
func test_it_parks_alongside_the_container_strip_on_the_side_away_from_the_hatch() -> void:
	var strip_left := -523.0
	var strip_right := -86.0
	var strip_bottom := 74.0
	var at := _carrier.position
	var left := at.x + MossCarrier.BOUNDS.position.x
	var right := at.x + MossCarrier.BOUNDS.end.x
	assert_float(right - left).is_greater(strip_right - strip_left)  # a little longer than the strip
	assert_float(right - left).is_less((strip_right - strip_left) * 1.25)
	assert_float(left).is_greater(-591.0)  # clear of the tower's foot
	assert_float(right).is_less(-25.0)  # clear of the array's lower wing
	var top := at.y + MossCarrier.BOUNDS.position.y  # the masts' tops
	assert_float(top).is_greater(strip_bottom + 30.0)
	var intake := ScrapIntake.find(get_tree())
	assert_float(intake.position.y).is_less(0.0)  # the hatch is on the far side


# --- The berth --------------------------------------------------------------------------

func test_its_berth_is_a_port_like_dockable_facing_away_from_srv7() -> void:
	var berth := _carrier.berth()
	assert_bool(Dockable.is_dockable(berth)).is_true()
	assert_bool(berth.is_in_group(MossCarrier.BERTH_GROUP)).is_true()
	assert_str(Dockable.docked_state_for(berth)).is_equal("LandedState")
	assert_array(Dockable.all(get_tree())).contains([berth])
	# A docked ship lies nose out, away from the station: +y in SRV-7's space
	var nose := Vector2.from_angle(Dockable.ship_rotation(berth) - _station.global_rotation)
	assert_float(nose.y).is_greater(0.9)
	_restored_on(2)
	assert_object(Dockable.nearest(get_tree(), berth.get_dock_position())).is_same(berth)
	_restored_on(3)
	assert_object(Dockable.nearest(get_tree(), berth.get_dock_position())).is_not_same(berth)


func test_the_ship_docks_at_the_carrier_and_undocks_from_it() -> void:
	_restored_on(2)
	var berth := _carrier.berth()
	_ship.global_position = berth.get_dock_position() + Vector2(0, 30).rotated(_station.global_rotation)
	assert_bool(_ship.dock_at(berth)).is_true()
	await get_tree().process_frame
	assert_object(_ship.docked_port()).is_same(berth)
	# What a save names it by, under SRV-7 (under Rook in the game: Save._get_dockable_key)
	assert_object(Save._find_dockable_in_node(_station, ["MossCarrier", "Berth"])).is_same(berth)
	_ship.state_machine.change_state("FlyingState")
	assert_object(_ship.docked_port()).is_null()


## Its pad is SRV-7's, so a docked ship's hull sits on it just as it does there: touching, not
## hanging off in space.
func test_a_docked_ship_sits_on_the_pad_as_it_does_on_srv7s() -> void:
	_restored_on(2)
	var home := _station.get_node("PilotPad/SpacePort") as SpacePort
	var home_gap := await _docked_gap(home, home.to_global(Vector2(0, -7)))
	var gap := await _docked_gap(_carrier.berth(), _carrier.to_global(MossCarrier.BERTH_AT))
	assert_float(gap).is_equal_approx(home_gap, 0.2)
	assert_float(gap).override_failure_message("tail %.1f px off the pad" % gap).is_between(-0.5, 1.0)


## Wherever along the pad the ship came in, docking slides it to the middle, at his ship and at home.
func test_docking_off_to_one_side_slides_to_the_middle_of_the_pad() -> void:
	_restored_on(2)
	for dock: Node2D in [_carrier.berth(), _station.get_node("PilotPad/SpacePort")]:
		for side in [-45.0, 45.0]:
			var along := Vector2.from_angle(dock.get_dock_rotation())
			_ship.global_position = dock.get_dock_position() + along * side
			_ship.dock_at(dock)
			await get_tree().create_timer(0.8).timeout
			assert_object(_ship.docked_port()).is_same(dock)
			var off: float = (_ship.global_position - dock.get_dock_position()).dot(along)
			assert_float(off).override_failure_message("%.1f px off the middle" % off).is_equal_approx(0.0, 0.5)
			_ship.state_machine.change_state("FlyingState")


## How far the docked ship's hull stands off the pad's outer face, which passes through `face`.
func _docked_gap(dock: Node2D, face: Vector2) -> float:
	_ship.global_position = dock.get_dock_position()
	_ship.dock_at(dock, true)
	for i in 4:
		await get_tree().physics_frame
	assert_object(_ship.docked_port()).is_same(dock)
	var out := Vector2.from_angle(Dockable.ship_rotation(dock))
	var hull := _ship.get_node("CollisionPolygon2D") as CollisionPolygon2D
	var tail := INF
	for p in hull.polygon:
		tail = minf(tail, (hull.to_global(p) - face).dot(out))
	_ship.state_machine.change_state("FlyingState")
	return tail - _ship.aft_overhang


func test_the_pad_is_solid_while_it_is_in() -> void:
	_restored_on(2)
	assert_bool(await _hits_pad()).override_failure_message("flies through the pad").is_true()
	_restored_on(3)
	assert_bool(await _hits_pad()).override_failure_message("gone, pad and all").is_false()


## Whether something solid of the carrier's is inside the drawn pad, at either end of it.
func _hits_pad() -> bool:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := _carrier.get_world_2d().direct_space_state
	for x in [-28.0, 0.0, 28.0]:
		var q := PhysicsPointQueryParameters2D.new()
		q.position = _carrier.to_global(MossCarrier.BERTH_AT + Vector2(x, -4.2))
		var hit := space.intersect_point(q).any(func(h: Dictionary) -> bool: return h["collider"] == _carrier)
		if not hit:
			return false
	return true


func test_leaving_with_the_ship_still_docked_lets_it_go() -> void:
	_restored_on(2)
	_ship.global_position = _carrier.berth().get_dock_position()
	_ship.dock_at(_carrier.berth(), true)
	await get_tree().process_frame
	assert_object(_ship.docked_port()).is_same(_carrier.berth())
	Calendar.set_day(3)
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("FlyingState")


# --- The trader's dock menu -------------------------------------------------------------

## Aboard the carrier the dialogue opens straight on MOSS's page (TraderPage, TraderStockTest):
## no hub, no REST. ESC closes it.
func test_aboard_the_carrier_it_opens_on_his_page_with_no_rest() -> void:
	var dialogue := load("res://ui/SpacePortDialogue.tscn").instantiate() as SpacePortDialogue
	add_child(dialogue)
	dialogue.open_at_trader()
	assert_bool(dialogue.is_trader()).is_true()
	assert_str(dialogue._page).is_equal("trader")
	assert_array(dialogue._menu_items).is_empty()
	assert_str(dialogue._frame.title()).contains("M O S S")
	var esc := InputEventAction.new()
	esc.action = &"menu_back"
	esc.pressed = true
	dialogue._input(esc)
	assert_bool(dialogue.visible).is_false()
	# Back at a port it is the port's menu again, REST and all
	dialogue.open_dialogue(get_tree().get_first_node_in_group("space_ports") as SpacePort)
	var labels := dialogue._menu_items.map(func(i: Dictionary) -> String: return i["label"])
	assert_array(labels).contains(["REST", "DEPART"]).not_contains(["TRADER"])
	assert_bool(dialogue.is_trader()).is_false()
	assert_str(dialogue._page).is_equal("hub")
	dialogue.free()
	await get_tree().process_frame  # the rows it replaced go at the frame's end


# --- MOSS on the channel ----------------------------------------------------------------

func test_moss_has_his_own_green_on_the_channel() -> void:
	assert_array(CrewChannel.REGULARS).contains([MossCarrier.CALLSIGN])
	var green := CrewChannel.callsign_color(MossCarrier.CALLSIGN)
	assert_object(green).is_equal(Colors.SIGNAL_GREEN)
	for who in ["FOREMAN", "DALLA", "BEX", "OLLO", CrewLines.PILOT]:
		assert_object(CrewChannel.callsign_color(who)).is_not_equal(green)
	assert_bool(CrewLog.VOICE_EVERY.has(MossCarrier.CALLSIGN)).is_true()


func test_moss_hails_the_pilot_once_a_visit_when_they_come_near() -> void:
	_restored_on(2)
	_carrier._process(0.1)
	assert_bool(RobotRadio.crew_channel.is_active()).override_failure_message("not near yet").is_false()
	_ship.global_position = _carrier.global_position + Vector2(0, MossCarrier.GREET_DISTANCE - 50.0)
	_carrier._process(0.1)
	assert_bool(RobotRadio.crew_channel.is_active()).is_true()
	var line := RobotRadio.crew_channel.current_line()
	assert_str(line.callsign).is_equal(MossCarrier.CALLSIGN)
	assert_str(line.text).is_equal(CrewLines.MOSS_HELLO[0])
	RobotRadio.crew_advance()
	_carrier._process(0.1)
	assert_bool(RobotRadio.crew_channel.is_active()).override_failure_message("once a visit").is_false()
	# The next visit, the next line
	_restored_on(5)
	_carrier._process(0.1)
	assert_str(RobotRadio.crew_channel.current_line().text).is_equal(CrewLines.MOSS_HELLO[1])


func test_his_record_is_earned_by_hearing_him_and_not_by_the_storm() -> void:
	var keys := func() -> Array: return Records.earned(_gs).map(func(r: Dictionary) -> String: return r["key"])
	_gs.progress.flag(Progress.STORM_HIT)
	assert_array(keys.call()).not_contains([MossCarrier.CALLSIGN])
	RobotRadio.crew_line_started.emit(RadioLine.crew_line(MossCarrier.CALLSIGN, CrewLines.MOSS_HELLO[0]), {})
	assert_bool(_gs.progress.holds(Progress.MET_CREW, MossCarrier.CALLSIGN)).is_true()
	assert_array(keys.call()).contains([MossCarrier.CALLSIGN])


# --- The announcement -------------------------------------------------------------------

func test_the_foreman_announces_him_the_night_before_each_visit() -> void:
	var p := _progress_at(Progress.Stage.DAY_1)
	assert_array(RollCall.carrier_due(2, p)).is_equal(CrewLines.CARRIER_DUE_FIRST)
	assert_str(RollCall.carrier_due(2, p)[0][0]).is_equal("FOREMAN")
	for day in [3, 4, 6, 7]:
		assert_array(RollCall.carrier_due(day, p)).is_empty()
	assert_array(RollCall.carrier_due(5, p)).is_equal(CrewLines.CARRIER_DUE)
	assert_array(RollCall.carrier_due(8, p)).is_equal(CrewLines.CARRIER_DUE)
	p.flag(Progress.STORM_HIT)
	assert_array(RollCall.carrier_due(5, p)).is_empty()
