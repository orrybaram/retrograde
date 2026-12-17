extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## The prologue's days and roll call (#262): every rest in it plays roll call on the
## crew channel (crew check-ins, the pilot, the Foreman's tally from what the pilot
## delivered, the shower forecast), and the morning it wakes on is picked from what the pilot has (Mornings).
## The tally is persisted with the ledger; nothing of it plays after the storm.

const SAVE_FILE := "user://roll_call_test_save.cfg"

var _gs: GameState
var _was_active: bool
var _was_file: String
## [stage, beat_dalla] for each EventBus.tally_read.
var _read: Array = []
## How many lines had played when each tally_read came.
var _read_at: Array[int] = []
var _heard: Array = []
var _hold_on_read := false


func before_test() -> void:
	_was_active = Playtest.active
	_was_file = Pilots.save_file
	Playtest.active = true
	Pilots.save_file = SAVE_FILE
	RobotRadio.silence()
	Calendar.restore(Calendar.FIRST_DAY)
	Rest.clear()
	_read.clear()
	_read_at.clear()
	_heard.clear()
	_hold_on_read = false
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	Almanac.prologue_probe = func() -> bool: return _gs.progress.in_prologue()
	EventBus.tally_read.connect(_on_tally_read)


func after_test() -> void:
	if EventBus.tally_read.is_connected(_on_tally_read):
		EventBus.tally_read.disconnect(_on_tally_read)
	Almanac.prologue_probe = Callable()
	RollCall.release(&"test")
	RobotRadio.reset()
	RobotRadio.guide_awake = false
	Rest.clear()
	Calendar.restore(Calendar.FIRST_DAY)
	Playtest.active = _was_active
	Pilots.save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


func _on_tally_read(stage: int, beat_dalla: bool) -> void:
	_read.append([stage, beat_dalla])
	_read_at.append(_heard.size())
	if _hold_on_read:
		RollCall.hold(&"test")


## The story on prologue day `stage`, the calendar on its day.
func _on_day(stage: Progress.Stage) -> void:
	_gs.progress.set_stage(stage)
	Calendar.restore(Mornings.day_for(stage))


## Plays `body` (a coroutine) while standing in for the chatter log: each crew line on air is
## noted ([callsign, text]) and moved on. Returns once `body` has finished.
func _pump(body: Callable, max_frames := 2000) -> void:
	var state := {"done": false}
	var runner := func() -> void:
		await body.call()
		state.done = true
	runner.call()
	var frames := 0
	while not state.done and frames < max_frames:
		while RobotRadio.crew_channel.is_active():
			var line := RobotRadio.crew_channel.current_line()
			_heard.append([line.callsign, line.display_text()])
			RobotRadio.crew_advance()
		await get_tree().process_frame
		frames += 1
	assert_bool(state.done).override_failure_message("roll call never finished").is_true()


func _callsigns() -> Array:
	return _heard.map(func(l: Array) -> String: return l[0])


func _roll_call() -> void:
	await _pump(func() -> void: await RollCall.run(get_tree()))


# --- The sequence ------------------------------------------------------------------------

func test_day_one_roll_call_checks_in_the_crew_then_the_pilot_then_reads_tally_and_forecast() -> void:
	_on_day(Progress.Stage.DAY_1)
	for value in [14, 60]:
		_gs.progress.record_delivery(value)
	await _roll_call()
	assert_array(_callsigns()).is_equal([
		"FOREMAN",  # roll call
		"DALLA", "BEX", "OLLO",  # the crew check in
		"FOREMAN", "FOREMAN",  # the Foreman's own check-in, the tally
		"FOREMAN", "DALLA",  # the verdict
		"FOREMAN", "BEX",  # MOSS's carrier is due tomorrow, day 2 (MossCarrier)
		"FOREMAN",  # the forecast
	])
	assert_str(_heard[1][1]).contains("Galley pad").contains("Home")
	for line in _heard:
		assert_str(line[0]).override_failure_message("the pilot never speaks").is_not_equal(CrewLines.PILOT)
	# The tally: the pilot's two blocks, not the 74 credits they paid, last
	assert_str(_heard[5][1]).ends_with("New hand 2.")
	assert_str(_heard[5][1]).starts_with("Ollo 18. Dalla 7.")
	# The forecast: a shower coming, no word of when, nothing to fret
	assert_str(_heard[-1][1]).contains("heading our way").contains("Nothing to fret")
	# The carrier's word before it: who MOSS is, on the night before his first visit
	assert_array(_heard.slice(-3, -1)).is_equal(Said.t(CrewLines.CARRIER_DUE_FIRST))
	# Read once, after the verdict and before the carrier and the forecast; Dalla not beaten
	assert_array(_read).is_equal([[Progress.Stage.DAY_1, false]])
	assert_array(_read_at).is_equal([_heard.size() - 3])
	assert_bool(_gs.progress.flagged(Progress.BEAT_DALLA)).is_false()


## After day 1 it is a race: more blocks than Dalla brought in beats her, behind Ollo. An ordinary night has no forecast.
func test_an_ordinary_night_with_a_good_haul_beats_dalla() -> void:
	_on_day(Progress.Stage.ORDINARY)
	for i in 5:
		_gs.progress.record_delivery(1)  # five blocks, whatever they pay
	await _roll_call()
	var calls := _callsigns()
	assert_array(calls.slice(0, 5)).is_equal(["FOREMAN", "DALLA", "BEX", "OLLO", "FOREMAN"])
	assert_str(_heard[5][1]).is_equal("Ollo 12. New hand 5. Dalla 4.")
	assert_str(_heard[6][1]).contains("takes second")
	assert_str(_heard[-1][1]).is_equal(Said.t(CrewLines.VERDICT["second"][0][-1][1]))
	assert_array(_read).is_equal([[Progress.Stage.ORDINARY, true]])
	assert_bool(_gs.progress.flagged(Progress.BEAT_DALLA)).is_true()


func test_an_ordinary_night_with_nothing_in_does_not_beat_her() -> void:
	_on_day(Progress.Stage.DAY_1)
	_gs.progress.record_delivery(25)  # a good day 1...
	_gs.progress.start_day(Progress.Stage.ORDINARY)  # ...and nothing since
	Calendar.restore(2)
	await _roll_call()
	assert_str(_heard[5][1]).ends_with("New hand 0.")
	assert_str(_heard[6][1]).contains("Nothing from you today")
	assert_array(_read).is_equal([[Progress.Stage.ORDINARY, false]])
	assert_bool(_gs.progress.flagged(Progress.BEAT_DALLA)).is_false()


## A hold after the tally keeps roll call back until it is let go.
func test_a_hold_after_the_tally_keeps_the_forecast_back_until_released() -> void:
	_on_day(Progress.Stage.DAY_1)
	Calendar.restore(2)  # the night before a day MOSS doesn't come
	_gs.progress.record_delivery(20)
	_hold_on_read = true
	var state := {"done": false}
	var runner := func() -> void:
		await RollCall.run(get_tree())
		state.done = true
	runner.call()
	for i in 600:
		while RobotRadio.crew_channel.is_active():
			_heard.append([RobotRadio.crew_channel.current_line().callsign, ""])
			RobotRadio.crew_advance()
		if not _read.is_empty():
			break
		await get_tree().process_frame
	assert_array(_read).is_equal([[Progress.Stage.DAY_1, false]])
	var before := _heard.size()
	for i in 20:
		await get_tree().process_frame
	assert_bool(RobotRadio.crew_channel.is_active()).override_failure_message("no forecast while held").is_false()
	assert_bool(state.done).is_false()
	RollCall.release(&"test")
	await _pump(func() -> void:
		while not state.done:
			await get_tree().process_frame)
	assert_int(_heard.size()).is_equal(before + 1)
	assert_str(_heard[-1][0]).is_equal("FOREMAN")


func test_no_roll_call_after_the_storm() -> void:
	_on_day(Progress.Stage.POST_STORM)
	await _roll_call()
	assert_array(_heard).is_empty()
	assert_array(_read).is_empty()
	assert_dict(RollCall.script(_gs.progress, 1, 6)).is_empty()


## An open shift ends like any other, with MOSS's word the night before he comes (day 5) only.
func test_an_open_shift_has_a_roll_call_and_hears_the_carrier_is_due() -> void:
	_on_day(Progress.Stage.OPEN)  # calendar day 4
	await _roll_call()
	assert_array(_callsigns().slice(0, 4)).is_equal(["FOREMAN", "DALLA", "BEX", "OLLO"])
	assert_array(_heard.slice(-1)).is_equal(Said.t(CrewLines.CARRIER_DUE))
	_heard.clear()
	Calendar.restore(5)
	await _roll_call()
	assert_array(_heard).is_not_empty()
	for line in _heard:
		assert_str(line[1]).not_contains("Moss")
	# After the storm he never comes, so nobody says he will
	_gs.progress.flag(Progress.STORM_HIT)
	assert_array(RollCall.carrier_due(5, _gs.progress)).is_empty()


func test_roll_calls_the_night_before_a_day_without_him_say_nothing_of_the_carrier() -> void:
	_on_day(Progress.Stage.ORDINARY)  # calendar day 2: tomorrow is day 3
	_gs.progress.record_delivery(20)
	await _roll_call()
	for line in _heard:
		assert_str(line[1]).not_contains("Moss")


# --- The tally -----------------------------------------------------------------------

func test_on_day_one_the_pilot_comes_in_last_however_much_they_bring() -> void:
	for pilot in [0, 1, 2, 5, 8, 14, 45]:
		var rows := RollCall.standings(Progress.Stage.DAY_1, pilot, 1)
		assert_int(rows.size()).is_equal(3)
		assert_str(rows[-1][0]).override_failure_message("pilot %d" % pilot).is_equal(CrewLines.PILOT)
		assert_bool(RollCall.beat_dalla(rows)).is_false()


## Ollo knows all the tricks: first every night, with 12 blocks or more, whatever the pilot brings.
func test_ollo_always_tops_the_board_with_12_or_more() -> void:
	for stage in [Progress.Stage.DAY_1, Progress.Stage.ORDINARY]:
		for day in range(1, 12):
			for pilot in [0, 4, 11, 12, 19, 60]:
				var rows := RollCall.standings(stage, pilot, day)
				var why := "stage %d, day %d, pilot %d" % [stage, day, pilot]
				assert_str(rows[0][0]).override_failure_message(why).is_equal("OLLO")
				assert_int(rows[0][1]).override_failure_message(why).is_greater_equal(12)
				assert_int(rows[0][1]).override_failure_message(why).is_greater(rows[1][1])
				assert_int(rows[1][1]).override_failure_message(why).is_greater_equal(rows[2][1])


func test_after_day_one_more_than_dalla_beats_her_narrowly_and_less_does_not() -> void:
	for day in range(2, 12):
		var none := RollCall.standings(Progress.Stage.ORDINARY, 0, day)
		assert_str(none[1][0]).is_equal("DALLA")
		assert_str(none[-1][0]).is_equal(CrewLines.PILOT)
		var dalla: int = none[1][1]
		assert_bool(RollCall.beat_dalla(RollCall.standings(Progress.Stage.ORDINARY, dalla, day))).override_failure_message("a tie is hers").is_false()
		for pilot in [dalla + 1, dalla + 10, 60]:
			var rows := RollCall.standings(Progress.Stage.ORDINARY, pilot, day)
			assert_str(rows[1][0]).override_failure_message("day %d, pilot %d" % [day, pilot]).is_equal(CrewLines.PILOT)
			var lead: int = pilot - rows[2][1]
			assert_int(lead).is_between(1, maxi(1, ceili(pilot * 0.05)))
			assert_str(rows[2][0]).is_equal("DALLA")


func test_deliveries_count_toward_the_day_they_were_made_on() -> void:
	_on_day(Progress.Stage.DAY_1)
	_deliver(12)
	_deliver(8)
	assert_int(_gs.progress.delivered_today()).is_equal(20)
	assert_int(_gs.progress.blocks_today()).is_equal(2)
	Calendar.end_day()
	_deliver(30)
	assert_int(_gs.progress.delivered_today()).is_equal(30)
	assert_int(_gs.progress.blocks_today()).is_equal(1)
	assert_int(_gs.progress.delivered_total()).is_equal(50)


func test_nothing_is_counted_after_the_storm() -> void:
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	_deliver(40)
	assert_int(_gs.progress.delivered_total()).is_equal(0)
	assert_array(Array(_gs.progress.tally_keys())).is_empty()


func test_the_tally_survives_a_save_and_a_load() -> void:
	_gs.progress = Progress.new(Progress.FileStore.new(SAVE_FILE))
	_on_day(Progress.Stage.DAY_1)
	_gs.progress.record_delivery(17)
	_gs.progress.start_day(Progress.Stage.ORDINARY)
	_gs.progress.record_delivery(9)
	_gs.progress.flag(Progress.BEAT_DALLA)
	Save.save(_gs, null, SAVE_FILE)
	# Written through as it is counted, too, once there is a save
	_gs.progress.record_delivery(5)
	var loaded := Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	assert_int(loaded.stage()).is_equal(Progress.Stage.ORDINARY)
	assert_int(loaded.delivered_total()).is_equal(31)
	assert_int(loaded.delivered_today()).is_equal(14)
	assert_int(loaded.blocks_today()).is_equal(2)
	assert_bool(loaded.flagged(Progress.BEAT_DALLA)).is_true()
	# A new game's ledger starts the tally over
	assert_int(loaded.fresh().delivered_total()).is_equal(0)


# --- The days ------------------------------------------------------------------------

func test_day_one_goes_on_until_a_block_is_in_then_the_next_morning_moves_on() -> void:
	_on_day(Progress.Stage.DAY_1)
	for i in 4:
		Calendar.end_day()
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.DAY_1)
	_gs.progress.record_delivery(6)
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.DAY_1)
	Calendar.end_day()
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.JOB)


func test_after_the_storm_a_day_leaves_the_stage_alone() -> void:
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	Calendar.restore(1)
	Calendar.end_day()
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.POST_STORM)


func test_a_rest_on_day_one_plays_roll_call_and_wakes_on_day_two() -> void:
	_on_day(Progress.Stage.DAY_1)
	_gs.progress.record_delivery(6)
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(ship)
	var stages: Array = []
	var on_stage := func(s: int) -> void: stages.append([s, _heard.size()])
	EventBus.prologue_stage_changed.connect(on_stage)
	await _pump(func() -> void: await Rest.run(ship, null, func(_g, _s) -> void: pass))
	EventBus.prologue_stage_changed.disconnect(on_stage)
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.JOB)
	assert_int(Calendar.day).is_equal(2)
	# The day turned after the whole roll call had been read
	assert_array(stages).is_equal([[Progress.Stage.JOB, 11]])  # the carrier's word included
	assert_str(_heard[-1][1]).contains("heading our way")


## The heading's night: a plain verdict until the signal is up, then it is about the TALLOW, as
## far as the pilot has got; with her stone fitted the story wakes on an open shift.
func test_a_tallow_night_is_about_her_as_far_as_the_pilot_has_got() -> void:
	_on_day(Progress.Stage.HEADING)
	var p := _gs.progress
	assert_str(RollCall.verdict(p, false)).is_equal("none")
	p.flag(Progress.SIGNAL_FOUND)
	assert_str(RollCall.verdict(p, true)).is_equal("signal_waiting")
	p.mark(Progress.ARTIFACT_OUT, "TALLOW")
	assert_str(RollCall.verdict(p, true)).is_equal("stone_out")
	p.finish_tallow()
	assert_str(RollCall.verdict(p, true)).is_equal("tallow_done")
	await _roll_call()
	assert_str(_heard[0][1]).is_equal(Said.t(CrewLines.ROLL_CALL_OPEN[Progress.Stage.HEADING][0][1]))
	assert_array(_heard.slice(-1)).is_equal([Said.t(CrewLines.FORECAST)])
	Calendar.end_day()
	assert_int(p.stage()).is_equal(Progress.Stage.OPEN)


# --- The forecast --------------------------------------------------------------------

## It has no place in the story yet: it stays as far off all through the prologue.
func test_the_shower_stays_ahead_only_in_the_prologue() -> void:
	for stage in [Progress.Stage.DAY_1, Progress.Stage.ORDINARY, Progress.Stage.OPEN]:
		_on_day(stage)
		assert_int(Almanac.days_until_shower()).is_equal(Almanac.SHOWER_AHEAD)
	var began: Array = []
	var on_began := func(event: int, _day: int) -> void: began.append(event)
	EventBus.sky_event_began.connect(on_began)
	for i in 10:
		Calendar.end_day()
	EventBus.sky_event_began.disconnect(on_began)
	assert_array(began).not_contains([Almanac.Event.METEOR_SHOWER])
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	assert_int(Almanac.next_day(Almanac.Event.METEOR_SHOWER, 1)).is_equal(-1)
	assert_int(Almanac.days_until_shower()).is_equal(-1)


## The Foreman never says how many days off it is.
func test_the_forecast_names_no_number_of_days() -> void:
	for days in [1, 2, 3, 9]:
		var text: String = Said.t(RollCall.forecast(days)[0][1])
		for word in ["day", "tomorrow", "tonight", str(days)]:
			assert_bool(text.to_lower().contains(word)).override_failure_message(text).is_false()
	assert_array(RollCall.forecast(0)).is_empty()
	assert_array(RollCall.forecast(-1)).is_empty()


# --- Chatter -------------------------------------------------------------------------

func test_each_prologue_day_has_a_morning_and_delivery_lines_from_the_crew() -> void:
	var crew := ["FOREMAN", "DALLA", "BEX", "OLLO"]
	for stage: int in Progress.Stage.values():
		var there := stage != Progress.Stage.POST_STORM
		for table in [CrewLines.MORNING, CrewLines.FIRST_DELIVERY, CrewLines.DELIVERY, CrewLines.IDLE,
				CrewLines.ROLL_CALL_OPEN, CrewLines.CHECK_IN]:
			assert_bool(CrewLines.pool(table, stage).is_empty()).override_failure_message(Progress.Stage.keys()[stage]).is_equal(not there)
		if not there:
			continue
		var lines := CrewLines.pool(CrewLines.DELIVERY, stage) + CrewLines.pool(CrewLines.FIRST_DELIVERY, stage)
		for morning in CrewLines.pool(CrewLines.MORNING, stage):
			lines += morning
		for line in lines:
			assert_bool(line[0] in crew).override_failure_message(str(line)).is_true()
	assert_bool(CrewLines.MORNING.has(Progress.Stage.POST_STORM)).is_false()
	# Day 1 sends the pilot after Dalla; the heading's goes straight on to the signal out toward Veld (SIGNAL)
	assert_str(" ".join(CrewLines.MORNING[Progress.Stage.DAY_1][0].map(func(l): return Said.t(l[1])))).contains("Dalla")
	assert_str(" ".join(CrewLines.SIGNAL.map(func(l): return Said.t(l[1])))).contains("Veld")


func test_the_first_delivery_of_a_day_gets_a_reaction_and_the_next_waits_its_turn() -> void:
	var chatter := auto_free(CrewChatter.new()) as CrewChatter
	add_child(chatter)
	chatter.set_process(false)
	Playtest.active = false  # the chatter only stays quiet under the playtest driver
	_on_day(Progress.Stage.DAY_1)
	_deliver(12)
	await get_tree().process_frame
	var first: Array = CrewLines.FIRST_DELIVERY[Progress.Stage.DAY_1][0]
	assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal(Said.t(first[1]))
	_deliver(9)
	await get_tree().process_frame
	assert_int(RobotRadio.crew_channel.pending_count()).override_failure_message("rate-limited").is_equal(0)
	chatter._since_reaction = CrewChatter.REACTION_GAP
	_deliver(9)
	await get_tree().process_frame
	assert_int(RobotRadio.crew_channel.pending_count()).is_equal(1)
	assert_str(RobotRadio.crew_channel.pending()[0]["line"].display_text()).is_equal(Said.t(CrewLines.DELIVERY[Progress.Stage.DAY_1][0][1]))


func test_the_morning_is_owed_on_a_new_prologue_day_and_not_after_the_storm() -> void:
	var chatter := auto_free(CrewChatter.new()) as CrewChatter
	add_child(chatter)
	chatter.set_process(false)
	_gs.progress.set_stage(Progress.Stage.ORDINARY)
	assert_int(chatter.morning_owed).is_equal(Progress.Stage.ORDINARY)
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	assert_int(chatter.morning_owed).is_equal(-1)
	chatter.play_morning()
	assert_bool(RobotRadio.crew_channel.is_active()).is_false()
	# Nothing reacts to a delivery after the storm either
	_deliver(20)
	await get_tree().process_frame
	assert_bool(RobotRadio.crew_channel.is_active()).is_false()


# --- After the storm: the empty roll call (#265) ---------------------------------------

## The story just past the storm: POST_STORM with the storm hit, UNIT-7 awake.
func _after_storm() -> void:
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	_gs.progress.flag(Progress.STORM_HIT)
	RobotRadio.crew_off = true
	RobotRadio.crew_signal = 0.0
	RobotRadio.guide_awake = true


## Pumps the crew channel as _pump does, and dismisses UNIT-7's lines as they come.
func _pump_all(body: Callable) -> Array:
	var robot: Array = []
	var state := {"done": false}
	var runner := func() -> void:
		await body.call()
		state.done = true
	runner.call()
	var frames := 0
	while not state.done and frames < 2000:
		while RobotRadio.crew_channel.is_active():
			var line := RobotRadio.crew_channel.current_line()
			_heard.append([line.callsign, line.display_text(), RobotRadio.crew_signal])
			RobotRadio.crew_advance()
		while RobotRadio.is_active():
			robot.append(RobotRadio.current_line().display_text())
			RobotRadio.advance()
		await get_tree().process_frame
		frames += 1
	assert_bool(state.done).override_failure_message("the empty roll call never finished").is_true()
	return robot


func test_the_first_rest_after_the_storm_plays_the_empty_roll_call_once() -> void:
	_after_storm()
	var robot := await _pump_all(func() -> void: await RollCall.run(get_tree()))
	assert_array(_callsigns()).is_equal(["DALLA", "BEX", "OLLO", "FOREMAN", ""])
	# Nobody answers: every crew slot is empty, the pilot checks in, the channel ends dead
	for i in [0, 1, 2, 3]:
		assert_str(_heard[i][1]).is_empty()
	assert_str(_heard[4][1]).is_equal(Said.t(CrewChannel.NO_CARRIER))
	# It plays clear (the pilot's own set) through the cut channel, which is dead again after
	assert_float(_heard[3][2]).is_equal(1.0)
	assert_float(RobotRadio.crew_signal).is_equal(0.0)
	assert_bool(RobotRadio.crew_off).is_true()
	assert_bool(_gs.progress.flagged(Progress.EMPTY_ROLL_CALL)).is_true()
	# UNIT-7 says something small after it
	assert_str(robot[0]).contains("Nobody")
	assert_array(_read).is_empty()
	# Once only
	_heard.clear()
	await _pump_all(func() -> void: await RollCall.run(get_tree()))
	assert_array(_heard).is_empty()


func test_the_empty_roll_call_never_holds_the_rest() -> void:
	_after_storm()
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(ship)
	var scale := Engine.time_scale
	Engine.time_scale = 60.0  # the waits count game time: nothing plays the log or the robot out
	var state := {"done": false}
	var runner := func() -> void:
		await Rest.run(ship, null, func(_g, _s) -> void: pass)
		state.done = true
	runner.call()
	for i in 200:  # 10 s of real time at most
		if state.done:
			break
		await get_tree().create_timer(0.05, true, false, true).timeout
	Engine.time_scale = scale
	assert_bool(state.done).override_failure_message("the rest hung on the empty roll call").is_true()
	assert_bool(_gs.progress.flagged(Progress.EMPTY_ROLL_CALL)).is_true()
	assert_int(Calendar.day).is_equal(Calendar.FIRST_DAY + 1)
	assert_float(RobotRadio.crew_signal).is_equal(0.0)


func test_no_empty_roll_call_without_a_storm() -> void:
	# An old save, and a POST_STORM new game: the storm never hit in them
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	RobotRadio.guide_awake = true
	await _pump_all(func() -> void: await RollCall.run(get_tree()))
	assert_array(_heard).is_empty()
	assert_bool(RollCall.plays_empty(_gs.progress)).is_false()
	# Nor in the prologue's day 3, the storm hit but not yet left
	_gs.progress.set_stage(Progress.Stage.HEADING)
	_gs.progress.flag(Progress.STORM_HIT)
	assert_bool(RollCall.plays_empty(_gs.progress)).is_false()


## A block let go of into the bay and gone below, as ScrapIntake does it.
func _deliver(value: int) -> void:
	_gs.progress_delivery(value)
	EventBus.scrap_delivered.emit(value)
