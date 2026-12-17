extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## Day 3 of the prologue (#264): Sweep's unknown signal is the big derelict, heard, pinned and
## open on HEADING with no cold start. Day 3 ends into OPEN once its job is done (#290): the
## artifact container delivered (#295), not coming back out.
## With the storm set to come (Progress.STORM_ARMED, no longer plain day 3's), inside it the
## crew channel fades with depth while the storm plays over it, a line at a time; waking the
## robot at the console is the storm hitting: Progress.STORM_HIT, UNIT-7 awake, the crew
## channel cut for good, the crew gone. The post-storm derelict flow is as it was.

const SAVE_FILE := "user://odd_return_test_save.cfg"
const LAYOUT := [
	"##########",
	"#B.S....C#",
	"##########",
]

var _gs: GameState
var _odd: OddReturn
var _hits := [0]
var _crew_heard: Array = []


func before_test() -> void:
	RobotRadio.reset()
	RobotRadio.guide_awake = false
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_odd = auto_free(OddReturn.new()) as OddReturn
	_odd.set_process(false)
	add_child(_odd)
	_hits[0] = 0
	_crew_heard.clear()
	EventBus.storm_hit.connect(_on_storm_hit)
	RobotRadio.crew_line_started.connect(_on_crew_line)


func after_test() -> void:
	EventBus.storm_hit.disconnect(_on_storm_hit)
	RobotRadio.crew_line_started.disconnect(_on_crew_line)
	RobotRadio.reset()
	RobotRadio.guide_awake = false
	get_tree().paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


func _on_storm_hit() -> void:
	_hits[0] += 1


func _on_crew_line(line: RadioLine, _vars: Dictionary) -> void:
	_crew_heard.append([line.callsign, line.display_text()])


func _derelict() -> BigDerelict:
	var veld := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	veld.name = "Veld"
	veld.radius = 2400.0
	veld.enable_orbiting = false
	add_child(veld)
	var d: BigDerelict = auto_free(load("res://entities/structures/BigDerelict.tscn").instantiate())
	veld.add_child(d)
	return d


func _interior() -> Interior:
	var i := Interior.new()
	i.layout = PackedStringArray(LAYOUT)
	i.derelict_key = "test"
	add_child(auto_free(i))
	return i


## Day 3 with the storm set to come (the dev panel's STORY: HEADING + STORM): plain HEADING has
## no storm now (#290).
func _storm_day() -> void:
	_gs.progress.set_stage(Progress.Stage.HEADING)
	_gs.progress.flag(Progress.STORM_ARMED)


## Day 3: the signal comes up once the pilot sets out (OddReturn.find_signal), on any cell.
func _day_3() -> void:
	_gs.progress.set_stage(Progress.Stage.HEADING)


## A new game's day 3 (Gear.start: only what was bought counts) on a stock cell.
func _new_game_day_3() -> void:
	_gs.progress = Progress.new()
	_gs.progress.set_stage(Progress.Stage.HEADING)
	Gear.start(_gs.progress)


## The job's day with the waypoint on the signal: Dalla is out there with the pilot.
func _with_dalla() -> void:
	_gs.progress.set_stage(Progress.Stage.HEADING)
	_gs.progress.flag(Progress.SIGNAL_FOUND)
	_gs.progress.flag(Progress.SIGNAL_PINNED)


## Every crew line on air, moved on at once.
func _drain() -> void:
	while RobotRadio.crew_channel.is_active():
		RobotRadio.crew_advance()


func _until(done: Callable, frames := 900) -> void:
	for i in frames:
		if done.call():
			return
		await get_tree().process_frame

# --- The unknown signal ---------------------------------------------------------------

func test_day_3_hears_and_pins_the_derelict_without_a_cold_start() -> void:
	var d := _derelict()
	_gs.progress.set_stage(Progress.Stage.ORDINARY)
	_gs.make_station_intact()  # the prologue's running SRV-7: no cold start
	assert_bool(d.heard).override_failure_message("day 2: nothing has heard it").is_false()
	_day_3()
	await await_idle_frame()
	assert_bool(d.heard).override_failure_message("not until the pilot sets out").is_false()
	_odd.find_signal()
	await await_idle_frame()
	assert_bool(d.heard).is_true()
	assert_bool(BigDerelictMinimapTarget.new(d).is_minimap_visible()).override_failure_message("pinned").is_true()
	assert_bool(RobotRadio.guide_awake).override_failure_message("the robot still sleeps").is_false()


func test_a_load_on_day_3_has_it_heard() -> void:
	var d := _derelict()
	_day_3()
	_odd.find_signal()
	d.heard = false
	await await_idle_frame()
	EventBus.planets_restored.emit()
	await await_idle_frame()
	assert_bool(d.heard).is_true()


func test_days_1_and_2_leave_it_unheard() -> void:
	_gs.make_station_intact()
	for stage in [Progress.Stage.DAY_1, Progress.Stage.ORDINARY]:
		_gs.progress.set_stage(stage)
		assert_bool(BigDerelict.heard_on(_gs.progress)).is_false()
	_day_3()
	assert_bool(BigDerelict.heard_on(_gs.progress)).override_failure_message("not until the pilot sets out").is_false()
	_odd.find_signal()
	assert_bool(BigDerelict.heard_on(_gs.progress)).is_true()


func test_the_tracker_goes_on_the_derelict() -> void:
	var d := _derelict()
	NavSystem.clear()
	assert_bool(_odd.track_odd_return()).is_true()
	var t := NavSystem.get_target() as NodeTrackingTarget
	assert_object(t).is_not_null()
	assert_object(t.node).is_same(d)
	assert_str(t.get_label()).is_equal(Loc.t(OddReturn.TRACK_LABEL))
	NavSystem.clear()


func test_the_foreman_sends_the_pilot_on_day_3() -> void:
	var said := ""
	for line in Said.t(CrewLines.SIGNAL):
		said += "%s: %s\n" % line
	assert_str(said).contains("Sweep's got an unknown signal out toward Veld, past the Horseshoe")

# --- No cell gate (#350) -----------------------------------------------------------

## A new game's day 3 on a stock cell: nothing is heard until the pilot sets out, then the
## signal comes up (no big cell needed), once.
func test_a_stock_cell_hears_the_signal() -> void:
	var d := _derelict()
	_new_game_day_3()
	await await_idle_frame()
	assert_bool(Gear.owns(_gs.progress, Gear.CELL)).override_failure_message("a stock cell").is_false()
	assert_bool(d.heard).override_failure_message("not until the pilot sets out").is_false()
	assert_bool(_odd.find_signal()).is_true()
	await await_idle_frame()
	assert_bool(_gs.progress.flagged(Progress.SIGNAL_FOUND)).is_true()
	assert_bool(d.heard).is_true()
	assert_bool(_odd.find_signal()).override_failure_message("once").is_false()


## Before the signal, the TALLOW is a dead hull as on any other day: Dalla doesn't
## name it, nor does it hold the channel.
func test_before_the_signal_the_derelict_says_nothing() -> void:
	var d := _derelict()
	await await_idle_frame()
	_new_game_day_3()
	var ship := _odd_node()
	ship.add_to_group("ship")
	ship.global_position = d.global_position + Vector2(OddReturn.QUIET_RANGE * 0.5, 0.0)
	assert_bool(_odd.holds_channel()).is_false()
	_gs.progress.mark(Progress.SEEN_DERELICTS, d.key)
	assert_bool(_odd.arrive_tick(d.breach_position(), d)).is_false()


## A save resumed on day 3 with the signal already up keeps it.
func test_a_day_3_save_with_the_signal_up_keeps_it() -> void:
	var d := _derelict()
	_new_game_day_3()
	_gs.progress.flag(Progress.SIGNAL_FOUND)
	EventBus.planets_restored.emit()
	await await_idle_frame()
	assert_bool(d.heard).is_true()


## Before the signal Dalla flies an ordinary shift off her flank route (CrewShip.shift), out
## of her berth like any crew ship; once it is up she waits for the waypoint again.
func test_before_the_signal_dalla_flies_a_shift() -> void:
	var r := CrewDays._dalla_flank()
	var dalla := CrewShip.make(r, Vector2.ZERO, PI / 2.0, Transform2D.IDENTITY)
	add_child(auto_free(dalla))
	dalla.advance(1.0)
	assert_int(dalla.phase).override_failure_message("a flank route waits docked").is_equal(CrewShip.Phase.DOCKED)
	dalla.shift = true
	for i in 120:
		dalla.advance(0.1)
	assert_int(dalla.phase).override_failure_message("on shift: out on a run").is_not_equal(CrewShip.Phase.DOCKED)


# --- The flight out ---------------------------------------------------------------

func test_the_shower_builds_on_the_way_out() -> void:
	var home := Vector2.ZERO
	var to := Vector2(1000, 0)
	assert_float(OddReturn.way_out(home, home, to)).is_equal(0.0)
	assert_float(OddReturn.way_out(Vector2(500, 0), home, to)).is_equal_approx(0.5, 0.001)
	assert_float(OddReturn.way_out(to, home, to)).is_equal(1.0)
	assert_int(OddReturn.due(CrewLines.SHOWER_BUILDUP, 0.0)).is_equal(0)
	assert_int(OddReturn.due(CrewLines.SHOWER_BUILDUP, 1.0)).is_equal(CrewLines.SHOWER_BUILDUP.size())
	assert_int(CrewLines.SHOWER_BUILDUP.size()).is_greater_equal(2)

# --- Inside ---------------------------------------------------------------------------

func test_the_signal_falls_with_depth() -> void:
	var i := _interior()
	assert_float(i.depth_at(i.spawn_position())).is_equal(0.0)
	assert_float(i.depth_at(i.console_position())).is_equal(1.0)
	var mid := i.spawn_position().lerp(i.console_position(), 0.5)
	assert_float(i.depth_at(mid)).is_equal_approx(0.5, 0.001)
	var last := 2.0
	for step in 11:
		var s := OddReturn.signal_at(step / 10.0)
		assert_float(s).is_less(last)
		last = s
	assert_float(OddReturn.signal_at(0.0)).is_equal(1.0)
	assert_float(OddReturn.signal_at(1.0)).override_failure_message("NO CARRIER at the console").is_less(CrewChannel.NO_CARRIER_BELOW)
	_gs.progress.set_stage(Progress.Stage.HEADING)
	_odd.inside_tick(0.5)
	assert_float(RobotRadio.crew_signal).is_equal_approx(OddReturn.signal_at(0.5), 0.0001)
	_odd.inside_tick(0.95)
	assert_float(RobotRadio.crew_signal).is_less(0.1)


func test_storm_lines_play_in_turn_as_the_pilot_goes_deeper() -> void:
	_storm_day()
	_odd.inside_tick(0.0)
	assert_int(_crew_heard.size()).override_failure_message("the first line at the breach").is_equal(1)
	_odd.inside_tick(0.0)
	assert_int(_crew_heard.size()).override_failure_message("one at a time").is_equal(1)
	_drain()
	_odd.inside_tick(0.0)
	assert_int(_crew_heard.size()).override_failure_message("nothing more due at the breach").is_equal(1)
	# Deeper: the next comes once the last is done and the gap has passed
	_odd.inside_tick(0.3)
	assert_int(_crew_heard.size()).override_failure_message("the gap").is_equal(1)
	_odd._since_storm_line = OddReturn.STORM_GAP
	_odd.inside_tick(0.3)
	assert_int(_crew_heard.size()).is_equal(2)
	# All the way in: every line comes, one after another
	for n in 40:
		_drain()
		_odd._since_storm_line = OddReturn.STORM_GAP
		_odd.inside_tick(0.9)
	assert_int(_crew_heard.size()).is_equal(CrewLines.STORM.size())
	var callsigns := _crew_heard.map(func(l: Array) -> String: return l[0])
	assert_array(callsigns).contains(["FOREMAN", "DALLA"])


func test_storm_lines_garble_deep_in() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var text: String = Said.t(CrewLines.STORM[5][2])
	assert_str(CrewChannel.garble(text, OddReturn.signal_at(0.05), rng)).is_equal(text)
	var deep := CrewChannel.garble(text, OddReturn.signal_at(0.7), rng)
	assert_str(deep).is_not_equal(text)
	assert_int(deep.length()).is_equal(text.length())
	assert_str(CrewChannel.garble(text, OddReturn.signal_at(1.0), rng)).is_equal(Said.t(CrewChannel.NO_CARRIER))

# --- The wake ---------------------------------------------------------------------------

func test_the_wake_is_the_storm_hitting() -> void:
	_storm_day()
	RobotRadio.crew("DALLA", "New hand? New hand, where are you.")
	assert_bool(RobotRadio.crew_channel.is_active()).is_true()
	assert_bool(_odd.storm_hits()).is_true()
	assert_bool(_gs.progress.flagged(Progress.STORM_HIT)).is_true()
	assert_int(_hits[0]).is_equal(1)
	assert_bool(RobotRadio.guide_awake).is_true()
	assert_bool(RobotRadio.is_active()).override_failure_message("the robot's wake lines").is_true()
	assert_str(String(RobotRadio.queue.current.id)).is_equal("derelict_wake")
	assert_bool(RobotRadio.crew_channel.is_active()).override_failure_message("the channel cut").is_false()
	assert_array(RobotRadio.crew_channel.history).is_empty()
	assert_float(RobotRadio.crew_signal).is_equal(0.0)
	assert_int(_gs.progress.stage()).override_failure_message("still HEADING until the pilot leaves").is_equal(Progress.Stage.HEADING)
	# Once only
	assert_bool(_odd.storm_hits()).is_false()
	assert_int(_hits[0]).is_equal(1)


func test_after_the_wake_the_crew_stay_silent() -> void:
	_storm_day()
	var chatter: CrewChatter = auto_free(CrewChatter.new())
	chatter.set_process(false)
	add_child(chatter)
	var station: Node2D = auto_free(Node2D.new())
	station.add_to_group("space_stations")
	add_child(station)
	var fleet: CrewFleet = auto_free(CrewFleet.new())
	fleet.station = station
	add_child(fleet)
	fleet.build(Progress.Stage.HEADING, [])
	assert_int(fleet.stage()).is_equal(Progress.Stage.HEADING)
	_odd.storm_hits()
	_crew_heard.clear()
	assert_int(fleet.stage()).override_failure_message("the fleet is gone").is_equal(-1)
	fleet.sync()
	assert_int(fleet.stage()).override_failure_message("and is not rebuilt on HEADING").is_equal(-1)
	RobotRadio.crew("DALLA", "Anyone?")
	chatter.morning_owed = Progress.Stage.HEADING
	chatter.play_morning()
	RobotRadio.request(RadioConversation.make(&"late", [RadioLine.crew_line("BEX", "Hello?")] as Array[RadioLine]))
	await RollCall.run(get_tree())
	_odd.inside_tick(0.9)
	assert_array(_crew_heard).is_empty()
	assert_array(RobotRadio.crew_channel.history).is_empty()
	assert_bool(RobotRadio.crew_off).is_true()


## Day 3 no longer has the storm (#290): no shower, no storm lines, no wake at the console,
## and the channel stays clear inside.
func test_plain_day_3_has_no_storm() -> void:
	_gs.progress.set_stage(Progress.Stage.HEADING)
	assert_bool(OddReturn.running_on(_gs.progress)).override_failure_message("the signal still runs").is_true()
	assert_bool(OddReturn.storm_on(_gs.progress)).is_false()
	assert_bool(OddReturn.wake_pending(_gs.progress)).is_false()
	assert_bool(_odd.storm_hits()).is_false()
	assert_bool(_gs.progress.flagged(Progress.STORM_HIT)).is_false()
	assert_int(_hits[0]).is_equal(0)
	# The flight out: no build-up and no shower
	_odd._outbound(false)
	assert_object(_odd.shower).is_null()
	assert_array(get_tree().get_nodes_in_group(MeteorShower.GROUP)).is_empty()
	assert_int(_odd.buildup_said).is_equal(0)
	var t: DerelictTerminal = auto_free(DerelictTerminal.new())
	add_child(t)
	assert_bool(t.wake_pending()).override_failure_message("no WAKE UNIT at the console").is_false()
	# Day 4 has none either
	_gs.progress.set_stage(Progress.Stage.OPEN)
	assert_bool(OddReturn.storm_on(_gs.progress)).is_false()
	assert_bool(_odd.storm_hits()).is_false()
	assert_array(_crew_heard.filter(func(l: Array) -> bool: return CrewLines.STORM.any(func(s: Array) -> bool: return Said.t(s[2]) == l[1]) \
		or CrewLines.SHOWER_BUILDUP.any(func(s: Array) -> bool: return Said.t(s[2]) == l[1]))).is_empty()


## With her stone already out, nobody nags the pilot about the signal or sends Dalla with them.
func test_the_day_after_her_stone_comes_out_sends_nobody_back() -> void:
	var d := _derelict()
	_gs.progress.flag(Progress.SIGNAL_FOUND)
	_gs.progress.mark(Progress.ARTIFACT_OUT, d.key)
	_gs.progress.set_stage(Progress.Stage.STONE_OUT)
	_odd._remind(OddReturn.REMIND_AFTER + 1.0)
	assert_int(_odd.reminders_said).is_equal(0)
	assert_bool(_odd.track_odd_return() and _odd._homeward(d)).is_true()


## A pilot who brought it out before the heading was ever given isn't sent for it after all.
func test_a_stone_out_before_the_signal_means_no_signal() -> void:
	var d := _derelict()
	_gs.progress.mark(Progress.ARTIFACT_OUT, d.key)
	_gs.progress.set_stage(Progress.Stage.STONE_OUT)
	assert_bool(_odd.find_signal()).is_false()
	assert_bool(_gs.progress.flagged(Progress.SIGNAL_FOUND)).is_false()
	assert_array(_crew_heard).is_empty()


func test_not_before_day_3() -> void:
	_gs.progress.set_stage(Progress.Stage.ORDINARY)
	assert_bool(_odd.storm_hits()).is_false()
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	assert_bool(_odd.storm_hits()).is_false()
	assert_bool(_gs.progress.flagged(Progress.STORM_HIT)).is_false()
	assert_int(_hits[0]).is_equal(0)


func test_the_console_wakes_the_unit_on_day_3() -> void:
	_storm_day()
	var t: DerelictTerminal = auto_free(DerelictTerminal.new())
	add_child(t)
	t.open(BigDerelict.FIRST)
	await _until(func() -> bool: return t.phase() == DerelictTerminal.Phase.MENU)
	assert_str(t.shown_text()).contains(Loc.t(DerelictTerminal.WAKE_BOOT_LINE))
	var labels := t._menu_items.map(func(m: Dictionary) -> String: return m["label"])
	assert_array(labels).contains_exactly([Loc.t(DerelictTerminal.WAKE_LABEL), "DISCONNECT"])
	t.choose(Loc.t(DerelictTerminal.WAKE_LABEL))
	await _until(func() -> bool: return _gs.progress.flagged(Progress.STORM_HIT))
	assert_bool(_gs.progress.flagged(Progress.STORM_HIT)).is_true()
	assert_bool(t.is_open()).is_false()
	assert_bool(_gs.progress.holds(Progress.READ_COMPUTERS, BigDerelict.FIRST)).override_failure_message("the logs wait").is_false()
	# Opened again, the usual menu
	get_tree().paused = false
	RobotRadio.silence()
	t.open(BigDerelict.FIRST)
	await _until(func() -> bool: return t.phase() == DerelictTerminal.Phase.MENU)
	labels = t._menu_items.map(func(m: Dictionary) -> String: return m["label"])
	assert_array(labels).contains_exactly(["CREW LOG", "NAV LOG", "DISCONNECT"])
	t.close()
	await get_tree().process_frame  # what the pages cleared goes at the frame's end

# --- After it, and old saves ---------------------------------------------------------

func test_a_load_after_the_wake_keeps_the_robot_awake_and_the_crew_silent() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 0)
	cfg.save(SAVE_FILE)
	_gs.progress.set_stage(Progress.Stage.HEADING)
	_gs.make_station_intact()
	_gs.progress.flag(Progress.STORM_HIT)
	RobotRadio.guide_awake = false
	Save.load_into(_gs, null, SaveSnapshot.read(SAVE_FILE))
	assert_bool(RobotRadio.guide_awake).is_true()
	assert_bool(RobotRadio.crew_off).is_true()
	assert_float(RobotRadio.crew_signal).is_equal(0.0)


func test_an_old_save_loads_as_before() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 0)
	cfg.save(SAVE_FILE)
	_gs.progress.flag(Progress.CORE_STARTED)  # POST_STORM, no stage: an old save
	Save.load_into(_gs, null, SaveSnapshot.read(SAVE_FILE))
	assert_bool(RobotRadio.guide_awake).is_true()
	assert_bool(RobotRadio.crew_off).is_false()
	# A day-3 save before the wake: the robot sleeps
	_gs.progress.set_stage(Progress.Stage.HEADING)
	Save.load_into(_gs, null, SaveSnapshot.read(SAVE_FILE))
	assert_bool(RobotRadio.guide_awake).is_false()


func test_the_post_storm_derelict_flow_is_unchanged_for_old_saves() -> void:
	var d := _derelict()
	_gs.mark_station_whole()
	_gs.progress.flag(Progress.CORE_STARTED)
	EventBus.planets_restored.emit()
	assert_bool(d.heard).is_true()
	assert_str(Objectives.current(_gs.progress, 0, {})["text"]).is_equal(Loc.t(Objectives.FIND_DISH))
	_gs.progress.mark(Progress.BOARDED_DERELICTS, d.key)
	assert_str(Objectives.current(_gs.progress, 0, {})["text"]).is_equal(Loc.t(Objectives.READ_COMPUTER))
	var t: DerelictTerminal = auto_free(DerelictTerminal.new())
	add_child(t)
	assert_bool(t.wake_pending()).is_false()
	t.computer_key = BigDerelict.FIRST
	t.read_nav_log()
	assert_str(Objectives.current(_gs.progress, 0, {})["text"]).is_equal(Loc.t(Objectives.FIND_HAULER))


## The day-3 wake boards the derelict but leaves its NAV LOG unread: after the storm, once
## the core runs again, the ladder skips FIND_DISH and sends the pilot back for the computer.
func test_after_the_day_3_wake_the_ladder_goes_back_for_the_computer() -> void:
	var d := _derelict()
	_storm_day()
	_gs.make_station_intact()
	d.mark_boarded()
	_odd.storm_hits()
	_gs.wreck_station()
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	# The pilot has been inside: the dead core after the storm doesn't shut them out (#265)
	assert_bool(d.heard).override_failure_message("still heard after the storm").is_true()
	assert_bool(BigDerelict.heard_on(_gs.progress)).is_true()
	assert_str(Objectives.current(_gs.progress, 0, {})["text"]).is_equal(Loc.t(Objectives.RETURN_SECTIONS))
	_gs.mark_station_whole()
	_gs.progress.flag(Progress.CORE_STARTED)
	assert_str(Objectives.current(_gs.progress, 0, {})["text"]).is_equal(Loc.t(Objectives.READ_COMPUTER))


func test_the_crew_see_a_shower_building_on_the_way_out() -> void:
	_storm_day()
	var ship := auto_free(Node2D.new()) as Node2D
	add_child(ship)
	var first: float = CrewLines.SHOWER_BUILDUP[0][0]
	# Not yet out far enough for the first line: a clear sky
	_odd._build_shower(ship, first * 0.5)
	assert_object(_odd.shower).is_null()
	# The first line's distance: meteors, sparse
	_odd._build_shower(ship, first)
	assert_object(_odd.shower).is_not_null()
	assert_bool(_odd.shower.building).is_true()
	var low := _odd.shower.level
	# Further out: thicker, and it keeps coming
	_odd._build_shower(ship, 0.9)
	assert_float(_odd.shower.level).is_greater(low)
	for i in 300:
		_odd.shower.step(0.05)
	assert_int(_odd.shower.spawned).is_greater(0)
	assert_bool(_odd.shower.is_done()).is_false()
	# The storm brings its own: this one goes
	var building := _odd.shower
	_odd.storm_hits()
	assert_object(_odd.shower).is_null()
	assert_bool(building.is_queued_for_deletion()).is_true()


## Only an exit through the breach is coming back out (Dalla's word): leaving any other way
## (a load, a warp or a tow taken aboard, InteriorHost.leave) says nothing. Neither ends day 3:
## that waits for the artifact container at the cargo bay (#295).
func test_dalla_hears_only_an_exit_through_the_breach_and_it_does_not_finish_tallow() -> void:
	_with_dalla()
	_odd._was_inside = true
	_odd._process(0.016)
	assert_array(_crew_heard).override_failure_message("left by a load, not the breach").is_empty()
	_odd._was_inside = true
	EventBus.ship_respawned.emit()  # a new game, a load, a tow
	assert_bool(_odd._was_inside).is_false()
	_odd._was_inside = true
	_odd._on_boarded(null)
	_odd._on_left_through_breach()
	_odd._process(0.016)
	_drain()
	assert_array(_crew_heard).contains([[Said.t(CrewLines.DALLA_BACK_OUT[0][0]), Said.t(CrewLines.DALLA_BACK_OUT[0][1])]])
	# Coming out empty again on a later try gets a fresh line, and goes quiet once spent
	for take_idx in range(1, CrewLines.DALLA_BACK_OUT.size() + 1):
		_crew_heard.clear()
		_odd.restart()
		_odd._was_inside = true
		_odd._on_boarded(null)
		_odd._on_left_through_breach()
		_odd._process(0.016)
		_drain()
		if take_idx < CrewLines.DALLA_BACK_OUT.size():
			assert_array(_crew_heard).is_equal([Said.t(CrewLines.DALLA_BACK_OUT[take_idx])])
		else:
			assert_array(_crew_heard).is_empty()
	assert_bool(_gs.progress.flagged(Progress.TALLOW_DONE)).is_false()
	assert_bool(_gs.progress.outcome_met()).is_false()


# --- Day 3's signal lesson (#291) -------------------------------------------------------

## The tracker is the pilot's to set: the signal coming up sets none, and only a waypoint on
## it pins it (Progress.SIGNAL_PINNED), with Dalla's word.
func test_the_tracker_waits_for_the_pilot_to_set_a_waypoint_on_the_signal() -> void:
	var d := _derelict()
	NavSystem.clear()
	_day_3()
	_odd.find_signal()
	assert_object(NavSystem.get_target()).override_failure_message("not set for them").is_null()
	assert_bool(_gs.progress.flagged(Progress.SIGNAL_PINNED)).is_false()
	assert_str(Loc.t(CrewLines.SIGNAL[2][1])).contains("{key:open_map}")
	_drain()
	_crew_heard.clear()
	# A waypoint somewhere else pins nothing
	NavSystem.track_point(d.global_position + Vector2(OddReturn.PIN_REACH * 3.0, 0.0))
	assert_bool(_gs.progress.flagged(Progress.SIGNAL_PINNED)).is_false()
	# A `???` waypoint on its search area does
	NavSystem.track(SearchAreaTrackingTarget.new(d, Vector2(1800, -400)))
	assert_bool(_gs.progress.flagged(Progress.SIGNAL_PINNED)).is_true()
	assert_array(_crew_heard).contains([[Said.t(CrewLines.SIGNAL_PINNED[0][0]), Said.t(CrewLines.SIGNAL_PINNED[0][1])]])
	# Their own waypoint stands: the resumed-day re-track (track_odd_return) doesn't replace it
	assert_bool(_odd._tracked).override_failure_message("pinning counts as tracked").is_true()
	NavSystem.clear()


func test_a_waypoint_is_on_the_signal_on_it_or_near_it() -> void:
	var d := _derelict()
	assert_bool(OddReturn.on_signal(null, d)).is_false()
	assert_bool(OddReturn.on_signal(NodeTrackingTarget.new(d, "X"), d)).is_true()
	assert_bool(OddReturn.on_signal(NodeTrackingTarget.new(_odd_node(), "X"), d)).is_false()
	assert_bool(OddReturn.on_signal(SearchAreaTrackingTarget.new(d, Vector2(2200, 0)), d)).is_true()
	assert_bool(OddReturn.on_signal(PointTrackingTarget.new(d.global_position + Vector2(500, 0)), d)).is_true()
	assert_bool(OddReturn.on_signal(PointTrackingTarget.new(d.global_position + Vector2(9000, 0)), d)).is_false()


func _odd_node() -> Node2D:
	var n := auto_free(Node2D.new()) as Node2D
	add_child(n)
	return n


## Dalla's day, from where things stand: on her pad until the waypoint is set, then at the
## pilot's side; holding at the breach near it and while they are aboard; home with them after.
func test_the_waypoint_sends_dalla_out_and_she_holds_at_the_breach() -> void:
	var T := OddReturn.DallaTask
	# (pinned, flying, aboard, near_breach, homeward, near_home)
	assert_int(OddReturn.dalla_task(false, true, false, false, false, false)).is_equal(T.BERTH)
	assert_int(OddReturn.dalla_task(true, true, false, false, false, false)).is_equal(T.FLANK_OUT)
	assert_int(OddReturn.dalla_task(true, false, false, false, false, true)).override_failure_message("docked: home").is_equal(T.BERTH)
	assert_int(OddReturn.dalla_task(true, true, false, true, false, false)).is_equal(T.HOLD)
	assert_int(OddReturn.dalla_task(true, false, true, true, false, false)).override_failure_message("aboard: hold").is_equal(T.HOLD)
	assert_int(OddReturn.dalla_task(true, true, false, true, true, false)).is_equal(T.FLANK_HOME)
	assert_int(OddReturn.dalla_task(true, true, false, false, true, true)).is_equal(T.BERTH)
	assert_int(OddReturn.dalla_task(true, true, false, false, true, false, true)).override_failure_message("stopped at the ring on the way home").is_equal(T.HOLD)
	assert_int(OddReturn.dalla_task(true, true, false, false, false, false, true)).override_failure_message("and on the way out").is_equal(T.HOLD)
	assert_int(OddReturn.dalla_task(false, true, false, false, false, false, true)).override_failure_message("not her trip yet").is_equal(T.BERTH)


## Flying past the ring doesn't stop her; slowing there does, till the pilot is well clear.
func test_dalla_waits_at_the_ring_only_for_a_pilot_who_stops() -> void:
	assert_bool(OddReturn.stopped_at_ring(300.0, 400.0, false)).is_false()
	assert_bool(OddReturn.stopped_at_ring(OddReturn.RING_RANGE + 50.0, 0.0, false)).is_false()
	assert_bool(OddReturn.stopped_at_ring(300.0, 20.0, false)).is_true()
	assert_bool(OddReturn.stopped_at_ring(OddReturn.RING_RANGE + 50.0, 300.0, true)).is_true()
	assert_bool(OddReturn.stopped_at_ring(OddReturn.RING_LEAVE + 1.0, 0.0, true)).is_false()
	var spot := OddReturn.ring_spot(Vector2(1000, 0), Vector2(1000, -90))
	assert_vector(spot).is_equal_approx(Vector2(1000, -OddReturn.RING_OUT), Vector2(0.1, 0.1))
	assert_float(OddReturn.RING_OUT).is_greater(Gate.RADIUS + 100.0)


## Her hold spot is outside the hull, off the breach's mouth and clear of the way in.
func test_dalla_holds_outside_the_breach() -> void:
	var d := _derelict()
	await await_idle_frame()
	var spot := OddReturn.hold_spot(d.breach_position(), d.breach_outward())
	var mouth := d.breach_position()
	assert_float(spot.distance_to(mouth)).is_between(OddReturn.HOLD_OUT, OddReturn.HOLD_OUT + OddReturn.HOLD_ASIDE)
	assert_float((spot - mouth).dot(d.breach_outward())).is_greater(OddReturn.HOLD_OUT - 1.0)
	assert_bool(Geometry2D.is_point_in_polygon(d.to_local(spot), PackedVector2Array(BigDerelict.HULL))).is_false()
	# A flank ship told to hold there flies there and stays
	var r := CrewDays.routes(Progress.Stage.HEADING)[0]
	assert_str(r.callsign).is_equal("DALLA")
	assert_bool(r.flank).is_true()
	var s := CrewShip.make(r, spot + Vector2(-600, 300), 0.0, Transform2D.IDENTITY)
	add_child(auto_free(s))
	s.set_process(false)
	s.hold_at(spot, (mouth - spot).angle())
	for i in 1200:
		s.advance(1.0 / 30.0)
	assert_int(s.phase).is_equal(CrewShip.Phase.HOLDING)
	assert_float(s.global_position.distance_to(spot)).is_less(CrewShip.HOLD_SETTLE + 1.0)


## Aboard, the radio is clear but for the artifact container (ArtifactJam), and Dalla chats
## now and then by time aboard; back out it clears.
func test_aboard_dalla_is_clear_but_cut_beside_the_container() -> void:
	_with_dalla()
	var ship := _odd_node()
	ship.global_position = Vector2(2000, 0)
	_odd.aboard_tick(0.1, ship)
	assert_float(RobotRadio.crew_signal).is_equal(1.0)
	var box := _odd_node()
	box.add_to_group(ArtifactJam.GROUP)
	ship.global_position = Vector2(60, 0)
	_odd.aboard_tick(0.1, ship)
	assert_float(RobotRadio.crew_signal).is_equal(0.0)
	ship.global_position = Vector2(2000, 0)
	_odd.aboard_tick(OddReturn.ABOARD_FIRST, ship)
	assert_float(RobotRadio.crew_signal).is_equal(1.0)
	assert_int(_odd.aboard_said).is_equal(1)
	assert_array(_crew_heard).contains([[Said.t(CrewLines.DALLA_ABOARD[0][0]), Said.t(CrewLines.DALLA_ABOARD[0][1])]])
	assert_bool(_odd.left_door_opened()).is_true()
	assert_bool(_odd.left_door_opened()).override_failure_message("once").is_false()
	_drain()
	# Re-boarding or reloading never repeats her aboard chat or the door line
	_odd.restart()
	assert_bool(_odd.left_door_opened()).override_failure_message("once a save").is_false()
	_crew_heard.clear()
	_odd.aboard_tick(OddReturn.ABOARD_FIRST, ship)
	_drain()
	assert_array(_crew_heard).is_equal([Said.t(CrewLines.DALLA_ABOARD[1])])


## The pilot's ping reaching the gate stone in its hold has Dalla tell them to bring the
## whole thing out, once a save; not before it has been pinged.
func test_dalla_says_bring_the_stone_out_once_it_is_pinged() -> void:
	_with_dalla()
	var stone := HoldCrate.make(HoldCrate.Kind.ARTIFACT, 45.0)
	add_child(auto_free(stone))
	await await_idle_frame()
	assert_bool(_odd.stone_tick()).override_failure_message("not pinged yet").is_false()
	stone.on_sonar_touched(1.0, 1.0)
	assert_bool(_odd.stone_tick()).is_true()
	_drain()
	assert_array(_crew_heard).contains([[Said.t(CrewLines.DALLA_STONE[1][0]), Said.t(CrewLines.DALLA_STONE[1][1])]])
	assert_str(Said.t(CrewLines.DALLA_STONE[1][1])).contains("whole thing")
	assert_bool(_odd.stone_tick()).override_failure_message("once").is_false()
	_odd.restart()
	assert_bool(_odd.stone_tick()).override_failure_message("once a save, not repeated next day").is_false()


## Coming up on the TALLOW the first time, Dalla says what it is: on the approach shot
## (SEEN_DERELICTS newly marked) or near the breach, once a save, and not after a load that
## finds it already seen, nor once it has been boarded.
func test_dalla_names_the_derelict_on_first_sight() -> void:
	var d := _derelict()
	await await_idle_frame()
	_with_dalla()
	var far := d.global_position + Vector2(OddReturn.QUIET_RANGE * 2.0, 0.0)
	assert_bool(_odd.arrive_tick(far, d)).override_failure_message("far off, unseen").is_false()
	_gs.progress.mark(Progress.SEEN_DERELICTS, d.key)  # the approach shot starts
	assert_bool(_odd.arrive_tick(far, d)).is_true()
	_drain()
	assert_array(_crew_heard).contains([[Said.t(CrewLines.DALLA_ARRIVED[0][0]), Said.t(CrewLines.DALLA_ARRIVED[0][1])]])
	assert_str(Said.t(CrewLines.DALLA_ARRIVED[0][0])).is_equal("DALLA")
	assert_bool(_odd.arrive_tick(d.breach_position(), d)).override_failure_message("once").is_false()
	# Once she has named it, a reload or next day never says it again, even at the breach
	_odd.restart()
	assert_bool(_odd.arrive_tick(d.breach_position(), d)).override_failure_message("once a save").is_false()
	# A save that had SEEN_DERELICTS marked before she ever spoke waits until the breach, then says it once
	RobotRadio.reset()
	_odd.restart()
	assert_bool(_odd.arrive_tick(far, d)).is_false()
	assert_bool(_odd.arrive_tick(d.breach_position(), d)).is_true()
	# Boarded already: never
	RobotRadio.reset()
	_odd.restart()
	d.mark_boarded()
	assert_bool(_odd.arrive_tick(d.breach_position(), d)).is_false()


## Near the derelict or aboard on plain HEADING, idle crew talk keeps off the channel, so the
## first word out there is Dalla's; the Bex line that named Veld no longer does.
func test_idle_talk_keeps_off_the_channel_at_the_derelict() -> void:
	var d := _derelict()
	await await_idle_frame()
	_with_dalla()
	var ship := _odd_node()
	ship.add_to_group("ship")
	ship.global_position = d.global_position + Vector2(OddReturn.QUIET_RANGE * 2.0, 0.0)
	assert_bool(_odd.holds_channel()).is_false()
	ship.global_position = d.global_position + Vector2(OddReturn.QUIET_RANGE * 0.5, 0.0)
	assert_bool(_odd.holds_channel()).is_true()
	_gs.progress.flag(Progress.TALLOW_DONE)
	assert_bool(_odd.holds_channel()).override_failure_message("headed home").is_false()
	assert_str(str(Said.t(CrewLines.IDLE[Progress.Stage.HEADING]))).not_contains("Veld")


# --- Going alone (#401) -------------------------------------------------------------------

## Aboard with no Dalla outside (no job, or no waypoint set on it), nobody says what only she
## could see from out there; the channel still cuts beside the container.
func test_alone_at_the_tallow_dalla_says_nothing() -> void:
	var d := _derelict()
	await await_idle_frame()
	RobotRadio.mark_seen(OddReturn.PINGED_KEY)
	var ship := _odd_node()
	ship.global_position = Vector2(60, 0)
	var stone := HoldCrate.make(HoldCrate.Kind.ARTIFACT, 45.0)
	add_child(auto_free(stone))
	stone.on_sonar_touched(1.0, 1.0)
	for stage: Progress.Stage in [Progress.Stage.DAY_1, Progress.Stage.ORDINARY, Progress.Stage.HEADING, Progress.Stage.STONE_OUT]:
		_gs.progress.set_stage(stage)
		if stage == Progress.Stage.HEADING:
			_gs.progress.flag(Progress.SIGNAL_FOUND)  # up, but no waypoint on it: she is on her pad
		elif stage == Progress.Stage.STONE_OUT:
			_gs.progress.flag(Progress.SIGNAL_PINNED)  # yesterday's: she is on her own runs
		_odd.restart()
		_odd.aboard_tick(OddReturn.ABOARD_FIRST, ship)
		assert_float(RobotRadio.crew_signal).is_equal(0.0)
		RobotRadio.crew_signal = 1.0
		assert_bool(_odd.left_door_opened()).is_false()
		assert_bool(_odd.stone_tick()).is_false()
		assert_bool(_odd.arrive_tick(d.breach_position(), d)).is_false()
		assert_bool(_odd.holds_channel()).is_false()
		_odd._was_inside = true
		_odd._on_left_through_breach()
		_odd._process(0.016)
		assert_bool(_odd._was_inside).override_failure_message("out again, the channel clear").is_false()
	_drain()
	assert_array(_crew_heard).is_empty()


## A pilot who had found the TALLOW before the signal came up isn't told what it is: Dalla sees
## where they have been going, once a save, boarded or not.
func test_dalla_knows_where_an_early_visitor_has_been() -> void:
	var d := _derelict()
	await await_idle_frame()
	d.mark_boarded()
	_gs.progress.set_stage(Progress.Stage.HEADING)
	_odd.find_signal()
	_drain()
	_crew_heard.clear()
	assert_bool(_odd.arrive_tick(d.breach_position(), d)).override_failure_message("not there yet").is_false()
	_gs.progress.flag(Progress.SIGNAL_PINNED)
	assert_bool(_odd.arrive_tick(d.breach_position(), d)).is_true()
	_drain()
	assert_array(_crew_heard).is_equal(Said.t(CrewLines.DALLA_KNEW))
	_odd.restart()
	assert_bool(_odd.arrive_tick(d.breach_position(), d)).override_failure_message("once a save").is_false()


## Never having pinged, the pilot gets one nudge over the radio, on any day; not once they have.
func test_a_pilot_who_never_pinged_gets_one_nudge() -> void:
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	RobotRadio.crew_signal = 0.0
	assert_bool(_odd.nudge_tick()).override_failure_message("cut beside the container").is_false()
	RobotRadio.crew_signal = 1.0
	assert_bool(_odd.nudge_tick()).is_true()
	_drain()
	assert_int(_crew_heard.size()).is_equal(CrewLines.PING_NUDGE.size())
	assert_bool(_odd.nudge_tick()).override_failure_message("once").is_false()
	RobotRadio.reset()
	EventBus.sonar_pulsed.emit(Vector2.ZERO)
	assert_bool(_odd.nudge_tick()).override_failure_message("they know how").is_false()
