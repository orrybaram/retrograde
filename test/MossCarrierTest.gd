extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## MOSS's carrier (#351): its schedule (calendar day 2, then every 3rd, in the prologue and
## before the storm), being in on its days and gone on the rest, parked high over
## SRV-7, its berth (a Dockable that takes ships only while it is parked), the trader's dock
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
	_was_file = Pilots.save_file
	Playtest.active = true
	Pilots.save_file = SAVE_FILE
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
	Pilots.save_file = _was_file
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

func test_the_minimap_charts_it_as_its_own_shape_in_green_only_while_it_is_in() -> void:
	var t := MossCarrierMinimapTarget.new(_carrier, MossCarrier.chart_parts())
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
	# Everything the ship is recognised by, not just its hulls
	var k := MossCarrier.SCALE
	for part: Rect2 in [MossCarrier.ENGINE, MossCarrier.GLASS, MossCarrier.CREW, MossCarrier.PANEL_OLD,
			MossCarrier.PANEL_NEW, MossCarrier.RAD_OLD, MossCarrier.RAD_NEW]:
		var at := _carrier.global_transform * (part.get_center() * k)
		assert_bool(Geometry2D.is_point_in_polygon(at, outline[0])).override_failure_message("covers %s" % part).is_true()
	var drawn := _carrier.global_transform * MossCarrier.BOUNDS
	assert_bool(drawn.grow(1.0).encloses(hull)).override_failure_message("no bigger than the ship").is_true()
	assert_float(hull.size.x).is_greater(drawn.size.x * 0.9)
	assert_float(hull.size.y).is_greater(drawn.size.y * 0.8)


func test_its_charted_parts_all_join() -> void:
	var shape := MossCarrierMinimapTarget.silhouette(MossCarrier.chart_parts())
	assert_bool(shape.is_empty()).is_false()


# --- On the system map -------------------------------------------------------------------

func test_the_system_map_holds_it_only_while_it_is_in() -> void:
	var map: SystemMap = auto_free(load("res://ui/system_map/SystemMap.tscn").instantiate())
	add_child(map)
	_restored_on(3)
	assert_array(map._snap_candidates()).not_contains([_carrier])
	_restored_on(2)
	assert_array(map._snap_candidates()).contains([_carrier])
	assert_str(map._body_label(_carrier)).is_equal("MOSS")
	assert_str(map.mark_type({"body": _carrier})).is_equal("TRADER")


## Zoomed out SRV-7 is drawn bigger than it is, so MOSS is stood off it by as much.
func test_the_system_map_never_draws_it_over_srv7() -> void:
	var map: SystemMap = auto_free(load("res://ui/system_map/SystemMap.tscn").instantiate())
	add_child(map)
	_restored_on(2)
	for scale: float in [0.001, 0.01, 0.1, 1.0]:
		map.scale_factor = scale
		var apart := map._map_pos(map._plot_position(_carrier)).distance_to(map._map_pos(_station.global_position))
		assert_float(apart).override_failure_message("at %f" % scale).is_greater(SystemMap.CURSOR_SNAP_PX)
	# At true size it is exactly where it is
	assert_vector(map._plot_position(_carrier)).is_equal_approx(_carrier.global_position, Vector2(0.5, 0.5))


func test_a_waypoint_on_it_goes_when_it_does() -> void:
	_restored_on(2)
	NavSystem.track(NodeTrackingTarget.new(_carrier, "MOSS"))
	_restored_on(3)
	assert_object(NavSystem.get_target()).is_null()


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
		assert_bool(_carrier.visible).is_true()


func test_it_is_there_as_its_day_starts_and_gone_as_the_next_one_does() -> void:
	# The pilot near it
	_ship.global_position = _carrier.global_position + Vector2(0, 50.0 - MossCarrier.GREET_DISTANCE)
	Calendar.set_day(2)
	assert_bool(_carrier.present).is_true()
	assert_bool(_carrier.visible).is_true()
	assert_bool(Dockable.accepts(_carrier.berth())).is_true()
	Calendar.set_day(3)
	assert_bool(_carrier.present).is_false()
	assert_bool(_carrier.visible).is_false()
	assert_bool(Dockable.accepts(_carrier.berth())).is_false()
	Calendar.set_day(5)
	assert_bool(_carrier.present).is_true()


func test_it_stays_away_after_the_storm() -> void:
	_gs.progress.flag(Progress.STORM_HIT)
	_restored_on(5)
	assert_bool(_carrier.present).is_false()
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	_restored_on(8)
	assert_bool(_carrier.present).is_false()


## High over SRV-7: above the station, both cargo bays' reach, the arm's drop point and the
## lane the crew tow home along, its berth straight up from the pilot's pad.
func test_it_parks_over_srv7_clear_of_the_hauling() -> void:
	var rect := Rect2(_carrier.position + MossCarrier.BOUNDS.position, MossCarrier.BOUNDS.size)
	var pad := _station.get_node("PilotPad") as Node2D
	assert_float(_carrier.position.x + MossCarrier.BERTH_AT.x).is_equal_approx(pad.position.x, 1.0)
	assert_float(rect.end.y).is_less(CrewShip.BAY_APPROACH.y - 100.0)
	for node in get_tree().get_nodes_in_group("scrap_intakes"):
		var catch := _station.to_local((node as ScrapIntake).catch_point())
		assert_bool(rect.grow(ScrapIntake.OPEN_RANGE).has_point(catch)).is_false()
	# Straight in from the far edges of Rook's scrap, to the bay or the arm, passes under it
	var claw := _station.get_node("DorsalClaw") as DorsalClaw
	for field in [Vector2(3100, -2000), Vector2(3100, 0), Vector2(5100, 0), Vector2(3100, 2000)]:
		for to: Vector2 in [Vector2(-457, -154), claw.drop_point]:
			for i in 101:
				assert_bool(rect.has_point(field.lerp(to, i / 100.0))).is_false()
	# And near enough that he hails a pilot coming off the pad
	assert_float(pad.position.distance_to(_carrier.position)).is_less(MossCarrier.GREET_DISTANCE - 100.0)


# --- The berth --------------------------------------------------------------------------

func test_its_berth_is_a_port_like_dockable_facing_down_at_srv7() -> void:
	var berth := _carrier.berth()
	assert_bool(Dockable.is_dockable(berth)).is_true()
	assert_bool(berth.is_in_group(MossCarrier.BERTH_GROUP)).is_true()
	assert_str(Dockable.docked_state_for(berth)).is_equal("LandedState")
	assert_array(Dockable.all(get_tree())).contains([berth])
	# A docked ship lies nose out, down at the station: +y in SRV-7's space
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
	assert_str(dialogue._frame.place()).is_equal(MossTalk.PLACE)
	var esc := InputEventAction.new()
	esc.action = &"menu_back"
	esc.pressed = true
	dialogue._input(esc)
	assert_bool(dialogue.visible).is_false()
	# Back at a port it is the port's page again, turning in and all
	dialogue.open_dialogue(get_tree().get_first_node_in_group("space_ports") as SpacePort)
	dialogue.station_page().talk().skip()
	assert_array(Array(dialogue.station_page().talk().replies())).contains([Said.t(CrewTalk.OUT), Said.t(CrewTalk.REST)])
	assert_bool(dialogue.is_trader()).is_false()
	assert_str(dialogue._page).is_equal("station")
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
	_ship.global_position = _carrier.global_position + Vector2(0, 50.0 - MossCarrier.GREET_DISTANCE)
	_carrier._process(0.1)
	assert_bool(RobotRadio.crew_channel.is_active()).is_true()
	var line := RobotRadio.crew_channel.current_line()
	assert_str(line.callsign).is_equal(MossCarrier.CALLSIGN)
	assert_str(line.display_text()).is_equal(Said.t(CrewLines.MOSS_HELLO[0]))
	RobotRadio.crew_advance()
	_carrier._process(0.1)
	assert_bool(RobotRadio.crew_channel.is_active()).override_failure_message("once a visit").is_false()
	# Never aboard on day 2: still the new hand
	_restored_on(5)
	_carrier._process(0.1)
	assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal(Said.t(CrewLines.MOSS_HELLO[0]))
	RobotRadio.crew_advance()
	# Aboard on day 5: the next visit, the next line
	_gs.progress.mark(Progress.MOSS_MET, "5")
	_restored_on(8)
	_carrier._process(0.1)
	assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal(Said.t(CrewLines.MOSS_HELLO[1]))


func test_a_continue_the_same_day_does_not_hail_again() -> void:
	_restored_on(2)
	_ship.global_position = _carrier.global_position + Vector2(0, 50.0 - MossCarrier.GREET_DISTANCE)
	_carrier._process(0.1)
	RobotRadio.crew_advance()
	_gs.progress = _gs.progress.resumed()
	var again: MossCarrier = auto_free(MossCarrier.new())
	add_child(again)
	again.global_position = _carrier.global_position
	again.refresh()
	again._process(0.1)
	assert_bool(again.present).is_true()
	assert_bool(RobotRadio.crew_channel.is_active()).is_false()


## SRV-7's pad is within hailing distance, and he is there at wake-up: he waits for them to undock.
func test_moss_does_not_hail_a_pilot_still_docked_at_srv7() -> void:
	var port := get_tree().get_first_node_in_group("space_ports") as SpacePort
	_ship.global_position = port.get_dock_position()
	_ship.dock_at(port, true)
	await get_tree().process_frame
	assert_float(_ship.global_position.distance_to(_carrier.global_position)).is_less(MossCarrier.GREET_DISTANCE)
	Calendar.set_day(2)
	_carrier._process(0.1)
	assert_object(_ship.docked_port()).is_same(port)
	assert_bool(RobotRadio.crew_channel.is_active()).override_failure_message("asleep on the pad").is_false()
	_ship.state_machine.change_state("FlyingState")
	_carrier._process(0.1)
	assert_bool(RobotRadio.crew_channel.is_active()).is_true()
	assert_str(RobotRadio.crew_channel.current_line().callsign).is_equal(MossCarrier.CALLSIGN)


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
	assert_array(Said.t(RollCall.carrier_due(2, p))).is_equal(Said.t(CrewLines.CARRIER_DUE_FIRST))
	assert_str(RollCall.carrier_due(2, p)[0][0]).is_equal("FOREMAN")
	for day in [3, 4, 6, 7]:
		assert_array(RollCall.carrier_due(day, p)).is_empty()
	assert_array(Said.t(RollCall.carrier_due(5, p))).is_equal(Said.t(CrewLines.CARRIER_DUE))
	assert_array(Said.t(RollCall.carrier_due(8, p))).is_equal(Said.t(CrewLines.CARRIER_DUE))
	p.flag(Progress.STORM_HIT)
	assert_array(RollCall.carrier_due(5, p)).is_empty()
