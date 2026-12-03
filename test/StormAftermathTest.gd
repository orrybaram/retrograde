extends GdUnitTestSuite

## The storm's aftermath (#265): flying out of the derelict after the wake leaves SRV-7 the
## wreck a POST_STORM new game opens on (Sections floating, the wing hanging, the core dead),
## the berth's gift adrift as debris, the stage POST_STORM, a shower's tail passing on its own
## RNG with nothing to hit, and the robot on the radio. It runs once, also for a save made
## aboard after the wake, and never for an old save. The derelict stays open after it, the
## post-storm cold start doesn't wake the robot again, and lessons already taught stay
## taught.

var _world: Node2D
var _station: SpaceStation
var _gs: GameState
var _host: InteriorHost
var _aftermath: StormAftermath


func before_test() -> void:
	RobotRadio.reset()
	RobotRadio.guide_awake = false
	NavSystem.clear()
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_station = load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	_world.add_child(_station)
	_host = auto_free(InteriorHost.new()) as InteriorHost
	add_child(_host)
	_aftermath = auto_free(StormAftermath.new()) as StormAftermath
	add_child(_aftermath)
	# The prologue's day 3, the gift on the berth, SRV-7 whole and running
	_gs.progress.set_stage(Progress.Stage.DAY_3)
	_gs.make_station_intact()
	_gs.progress.mark(Progress.BERTH_GIFT, BerthDecoration.FERN)
	await get_tree().process_frame
	SpaceStation.refresh_all(get_tree())
	await get_tree().process_frame


func after_test() -> void:
	for node in get_tree().get_nodes_in_group(MeteorShower.GROUP):
		node.free()
	for node in get_tree().get_nodes_in_group(BerthDecoration.DEBRIS_GROUP):
		node.free()
	if is_instance_valid(_station):
		_station.free()
	Freight.clear_all(get_tree())
	Session._launching = false
	RobotRadio.reset()
	RobotRadio.guide_awake = false
	get_tree().paused = false
	NavSystem.track_home()


## The wake at the console, as OddReturn.storm_hits leaves it (without the derelict).
func _wake() -> void:
	_gs.progress.flag(Progress.STORM_HIT)
	RobotRadio.cut_crew()
	RobotRadio.mark_storm_seen()
	RobotRadio.guide_awake = true


func _sections_out() -> Array:
	return get_tree().get_nodes_in_group("freight").filter(
		func(n: Node) -> bool: return not n.is_queued_for_deletion() and (n as Freight).section != "")


func _debris() -> Array:
	return get_tree().get_nodes_in_group(BerthDecoration.DEBRIS_GROUP).filter(
		func(n: Node) -> bool: return n is BerthDecoration and not n.is_queued_for_deletion())


func _deco() -> BerthDecoration:
	return _station.get_node("BerthDecoration") as BerthDecoration


func _core() -> CoreHousing:
	return get_tree().get_first_node_in_group("core_housing") as CoreHousing


func test_the_storm_sheds_everything_on_the_berth() -> void:
	_gs.progress.mark(Progress.BERTH_GIFT, BerthDecoration.SIGN)
	_wake()
	_host.left.emit()
	assert_int(_debris().size()).is_equal(2)
	assert_bool(_deco().is_showing()).is_false()


# --- Leaving the derelict --------------------------------------------------------------

func test_the_station_is_whole_until_the_pilot_leaves() -> void:
	assert_int(_sections_out().size()).is_equal(0)
	for m in get_tree().get_nodes_in_group("mounts"):
		assert_bool((m as Mount).seated).is_true()
	assert_bool(_deco().is_showing()).is_true()


func test_leaving_after_the_wake_wrecks_sr7_as_the_post_storm_opening_has_it() -> void:
	_wake()
	var rng_before := RNG.rng.state
	_host.left.emit()
	assert_int(_aftermath.runs).is_equal(1)
	# The ledger: every piece off, nothing found, the core dead; the story past the prologue
	for id in GameState.station_pieces():
		assert_bool(_gs.progress.holds(Progress.SEATED_SECTIONS, id)).is_false()
	assert_int(_gs.progress.count(Progress.FOUND_SECTIONS)).is_equal(0)
	assert_bool(_gs.progress.flagged(Progress.CORE_STARTED)).is_false()
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.POST_STORM)
	# The station's nodes: each Mount empty with its Section floating outside, the wing off
	# true, the core dead, the power off
	for m in get_tree().get_nodes_in_group("mounts"):
		assert_bool((m as Mount).seated).is_false()
	var out := _sections_out().map(func(f: Freight) -> String: return f.section)
	assert_array(out).contains_exactly_in_any_order(GameState.MISSING_SECTIONS)
	var nudge := get_tree().get_first_node_in_group("nudges") as ArrayNudge
	assert_bool(nudge.seated).is_false()
	assert_float(absf(nudge.off_true())).is_greater(0.01)
	assert_bool(_core().started).is_false()
	var power := get_tree().get_first_node_in_group("station_power") as StationPower
	assert_bool(power.powered).is_false()
	# The gift adrift, the berth bare
	assert_int(_debris().size()).is_equal(1)
	var piece := _debris()[0] as BerthDecoration
	assert_str(piece.kind).is_equal(BerthDecoration.FERN)
	assert_bool(piece.velocity.length() > 0.0).is_true()
	assert_object(piece.get_parent()).is_same(_station)
	assert_bool(_deco().is_showing()).is_false()
	# The log, the tracker home, the goal
	var last := _gs.ship_log.entries.map(func(e: Dictionary) -> String: return e["value"])
	assert_array(last).contains(["CRITICAL"])
	assert_bool(NavSystem.is_tracking_home()).is_true()
	assert_str(Objectives.current(_gs.progress, 0, {})["text"]).is_equal(Objectives.RETURN_SECTIONS)
	# The shower passing, and the robot reacting to the wreck
	assert_object(_aftermath.shower).is_not_null()
	assert_bool(RobotRadio.is_active()).is_true()
	assert_object(RobotRadio.queue.current).is_same(StormAftermath.MSG_EXIT)
	assert_bool(StormAftermath.MSG_EXIT.pause_game).override_failure_message("the shower plays on under it").is_false()
	assert_int(RNG.rng.state).is_equal(rng_before)


func test_it_runs_once() -> void:
	_wake()
	_host.left.emit()
	_host.left.emit()
	EventBus.ship_respawned.emit()
	assert_int(_aftermath.runs).is_equal(1)
	assert_int(_debris().size()).is_equal(1)


func test_leaving_before_the_wake_changes_nothing() -> void:
	_host.left.emit()
	assert_int(_aftermath.runs).is_equal(0)
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.DAY_3)
	assert_bool(_gs.progress.flagged(Progress.CORE_STARTED)).is_true()
	assert_int(_sections_out().size()).is_equal(0)


func test_a_launch_leaving_the_derelict_waits_for_the_respawn() -> void:
	_wake()
	Session._launching = true  # Session.run clearing the way: a load, a relaunch, a tow
	_host.left.emit()
	assert_int(_aftermath.runs).is_equal(0)
	Session._launching = false
	EventBus.ship_respawned.emit()
	assert_int(_aftermath.runs).is_equal(1)
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.POST_STORM)


## A save made aboard after the wake loads with the ship outside the breach (Session.resume
## puts it at breach_park): the respawn runs the aftermath.
func test_a_load_after_the_wake_runs_it_on_the_respawn() -> void:
	var path := "user://storm_aftermath_test_save.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 0)
	cfg.save(path)
	_wake()
	RobotRadio.reset()
	RobotRadio.guide_awake = false
	Save.load_into(_gs, null, path)
	assert_bool(RobotRadio.guide_awake).is_true()
	EventBus.ship_respawned.emit()
	assert_int(_aftermath.runs).is_equal(1)
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.POST_STORM)
	assert_bool(RobotRadio.has_seen(RobotRadio.MSG_WAKE.id)).is_true()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_an_old_save_loads_into_post_storm_untouched() -> void:
	# No stage kept, no storm: a save from before the prologue
	_gs.progress = Progress.new()
	_gs.mark_station_whole()
	_gs.progress.flag(Progress.CORE_STARTED)
	EventBus.ship_respawned.emit()
	_host.left.emit()
	assert_int(_aftermath.runs).is_equal(0)
	assert_int(_debris().size()).is_equal(0)
	assert_int(get_tree().get_nodes_in_group(MeteorShower.GROUP).size()).is_equal(0)
	assert_bool(_gs.progress.flagged(Progress.CORE_STARTED)).is_true()
	assert_bool(RollCall.plays_empty(_gs.progress)).is_false()
	# And a POST_STORM new game (the dev warp) has no storm either
	assert_bool(StormAftermath.due(_gs.progress)).is_false()


# --- The derelict stays open ------------------------------------------------------------

func test_the_derelict_stays_heard_and_open_after_the_storm() -> void:
	var veld := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	veld.name = "Veld"
	veld.radius = 2400.0
	veld.enable_orbiting = false
	_world.add_child(veld)
	var d: BigDerelict = auto_free(load("res://entities/structures/BigDerelict.tscn").instantiate())
	veld.add_child(d)
	d.mark_boarded()
	_wake()
	_host.left.emit()
	await get_tree().physics_frame
	await get_tree().process_frame
	assert_bool(_gs.progress.flagged(Progress.CORE_STARTED)).is_false()
	assert_bool(d.heard).is_true()
	assert_bool(d.is_breach_armed()).is_true()
	# A load at this point too
	d.heard = false
	EventBus.planets_restored.emit()
	await get_tree().physics_frame
	assert_bool(d.heard).is_true()
	# The goal ladder after the storm: restore SRV-7, then back for the computer (boarded, so
	# FIND_DISH is skipped), then the hauler
	var p := _gs.progress
	assert_str(Objectives.current(p, 0, {})["text"]).is_equal(Objectives.RETURN_SECTIONS)
	for id in Sections.DATA:
		p.mark(Progress.SEATED_SECTIONS, id)
	assert_str(Objectives.current(p, 0, {})["text"]).is_equal(Objectives.PUSH_WING)
	p.mark(Progress.SEATED_SECTIONS, Sections.SOLAR_ARRAY_2)
	assert_str(Objectives.current(p, 0, {})["text"]).is_equal(Objectives.WAKE_CORE)
	p.flag(Progress.CORE_STARTED)
	assert_str(Objectives.current(p, 0, {})["text"]).is_equal(Objectives.READ_COMPUTER)
	p.mark(Progress.READ_COMPUTERS, BigDerelict.FIRST)
	assert_str(Objectives.current(p, 0, {})["text"]).is_equal(Objectives.FIND_HAULER)


# --- The robot ----------------------------------------------------------------------------

func test_the_cold_start_after_the_storm_restores_sr7_without_waking_the_robot_again() -> void:
	_wake()
	_host.left.emit()
	RobotRadio.silence()  # the exit lines heard
	_gs.mark_station_whole()
	SpaceStation.refresh_all(get_tree())
	var core := _core()
	assert_bool(core.listens()).is_true()
	assert_bool(CoreHousing.wakes_guide(_gs)).is_false()
	var heard: Array = []
	var on_line := func(_l: RadioLine, conv: RadioConversation) -> void: heard.append(conv.id)
	RobotRadio.line_started.connect(on_line)
	assert_bool(core.reboot()).is_true()
	for i in 300:  # 15 s at most: the clunk, the catch, the lights coming up
		if core.started and not heard.is_empty():
			break
		await get_tree().create_timer(0.05).timeout
	RobotRadio.line_started.disconnect(on_line)
	assert_bool(core.started).is_true()
	assert_bool(_gs.progress.flagged(Progress.CORE_STARTED)).is_true()
	assert_bool(RobotRadio.guide_awake).is_true()
	assert_array(heard).not_contains([&"first_wake"])
	assert_array(heard).contains([RobotRadio.MSG_CORE_RESTORED.id])


func test_a_cold_start_with_no_storm_still_wakes_the_robot() -> void:
	# The POST_STORM new game (old opening): the core's cold start is the robot's wake
	_gs.progress = Progress.new()
	RobotRadio.guide_awake = false
	assert_bool(CoreHousing.wakes_guide(_gs)).is_true()


func test_the_storm_marks_first_wake_and_a_taught_scrap_lesson_seen() -> void:
	RobotRadio.mark_seen(RobotRadio.SCRAP_LEARNED)
	RobotRadio.mark_storm_seen()
	assert_bool(RobotRadio.has_seen(&"first_wake")).is_true()
	assert_bool(RobotRadio.has_seen(&"first_scrap")).is_true()


func test_an_untaught_scrap_lesson_is_left_for_the_robot() -> void:
	RobotRadio.mark_storm_seen()
	assert_bool(RobotRadio.has_seen(&"first_wake")).is_true()
	assert_bool(RobotRadio.has_seen(&"first_scrap")).is_false()


# --- The shower ---------------------------------------------------------------------------

func test_the_shower_rolls_its_own_rng_and_has_nothing_to_hit() -> void:
	var before := RNG.rng.state
	var shower := MeteorShower.start(_world, 1234)
	for i in int(MeteorShower.DURATION * 10) + 40:  # its whole run and the last ones out
		shower.step(0.1)
	assert_int(RNG.rng.state).is_equal(before)
	assert_int(shower.spawned).is_greater(20)
	var bodies := shower.find_children("*", "CollisionObject2D", true, false)
	assert_int(bodies.size()).is_equal(0)
	assert_bool((shower as Node) is CollisionObject2D).is_false()
	# Run its course: thinning to nothing, then gone
	assert_bool(shower.is_done()).is_true()
	shower.free()


func test_the_shower_thins_out() -> void:
	assert_float(MeteorShower.rate_at(0.0)).is_equal(MeteorShower.PEAK_RATE)
	assert_float(MeteorShower.rate_at(MeteorShower.DURATION * 0.5)).is_less(MeteorShower.PEAK_RATE * 0.5)
	assert_float(MeteorShower.rate_at(MeteorShower.DURATION * 0.9)).is_greater(0.0)
	assert_float(MeteorShower.rate_at(MeteorShower.DURATION)).is_equal(0.0)
	var shower := MeteorShower.start(_world, 99)
	var early := 0
	for i in 50:
		shower.step(0.1)
	early = shower.spawned
	for i in 50:
		shower.step(0.1)
	var mid := shower.spawned - early
	assert_int(mid).is_less(early)
	shower.free()
