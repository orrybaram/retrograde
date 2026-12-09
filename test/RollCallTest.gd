extends GdUnitTestSuite

## The prologue's days and roll call (#262): a rest on DAY_1 and DAY_2 plays roll call on the
## crew channel (crew check-ins, the pilot, the Foreman's tally from what the pilot
## delivered, the shower forecast), and the day it wakes on moves the story on a stage.
## The tally is persisted with the ledger; nothing of it plays after the storm.

const SAVE_FILE := "user://roll_call_test_save.cfg"

var _gs: GameState
var _was_active: bool
var _was_file: String
## [stage, topped] for each EventBus.tally_read.
var _read: Array = []
## How many lines had played when each tally_read came.
var _read_at: Array[int] = []
var _heard: Array = []
var _hold_on_read := false


func before_test() -> void:
	_was_active = Playtest.active
	_was_file = Playtest._save_file
	Playtest.active = true
	Playtest._save_file = SAVE_FILE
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
	Playtest._save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


func _on_tally_read(stage: int, topped: bool) -> void:
	_read.append([stage, topped])
	_read_at.append(_heard.size())
	if _hold_on_read:
		RollCall.hold(&"test")


## The story on prologue day `stage`, the calendar on its day.
func _on_day(stage: Progress.Stage) -> void:
	_gs.progress.set_stage(stage)
	Calendar.restore(Calendar.FIRST_DAY + stage)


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
	_gs.progress.record_delivery(14)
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
	# The tally: the pilot's 14, last
	assert_str(_heard[5][1]).ends_with("New hand 14.")
	assert_str(_heard[5][1]).starts_with("Dalla")
	# The forecast: a shower coming, no word of when, nothing to fret
	assert_str(_heard[-1][1]).contains("heading our way").contains("Nothing to fret")
	# The carrier's word before it: who MOSS is, on the night before his first visit
	assert_array(_heard.slice(-3, -1)).is_equal(CrewLines.CARRIER_DUE_FIRST)
	# Read once, after the verdict and before the carrier and the forecast; not topped
	assert_array(_read).is_equal([[Progress.Stage.DAY_1, false]])
	assert_array(_read_at).is_equal([_heard.size() - 3])
	assert_bool(_gs.progress.flagged(Progress.TOPPED_TALLY)).is_false()


## The shower is pushed past day 3 (#291): day 2's forecast no longer says it is close.
func test_day_two_with_a_delivery_tops_the_tally_and_forecasts_the_shower_still_off() -> void:
	_on_day(Progress.Stage.DAY_2)
	_gs.progress.record_block(true)  # a trophy, no artifact: the day's job
	_gs.progress.record_delivery(30)
	_gs.progress.record_delivery(11)
	await _roll_call()
	var calls := _callsigns()
	assert_array(calls.slice(0, 5)).is_equal(["FOREMAN", "DALLA", "BEX", "OLLO", "FOREMAN"])
	assert_str(_heard[5][1]).starts_with("New hand 41.")
	assert_str(_heard[6][1]).contains("tops the board")
	assert_str(_heard[-1][1]).contains("heading our way")
	assert_array(_read).is_equal([[Progress.Stage.DAY_2, true]])
	assert_bool(_gs.progress.flagged(Progress.TOPPED_TALLY)).is_true()


func test_day_two_without_a_delivery_does_not_top_it() -> void:
	_on_day(Progress.Stage.DAY_1)
	_gs.progress.record_delivery(25)  # a good day 1...
	_on_day(Progress.Stage.DAY_2)  # ...and nothing on day 2
	await _roll_call()
	assert_str(_heard[5][1]).ends_with("New hand 0.")
	assert_str(_heard[6][1]).contains("Nothing from you today")
	assert_array(_read).is_equal([[Progress.Stage.DAY_2, false]])
	assert_bool(_gs.progress.flagged(Progress.TOPPED_TALLY)).is_false()


## A hold after the tally keeps roll call back until it is let go.
func test_a_hold_after_the_tally_keeps_the_forecast_back_until_released() -> void:
	_on_day(Progress.Stage.DAY_2)
	_gs.progress.record_delivery(20)
	_gs.progress.record_block(true)
	_gs.progress.record_block(false, true)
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
	assert_array(_read).is_equal([[Progress.Stage.DAY_2, true]])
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


func test_no_roll_call_on_day_four_or_after_the_storm() -> void:
	for stage in [Progress.Stage.DAY_4, Progress.Stage.POST_STORM]:
		_on_day(stage)
		Calendar.restore(6)  # the night before a day MOSS doesn't come
		await _roll_call()
	assert_array(_heard).is_empty()
	assert_array(_read).is_empty()
	assert_dict(RollCall.script(Progress.Stage.POST_STORM, _gs.progress, 1)).is_empty()


## Day 4 has no roll call, but the night before MOSS's carrier comes (day 5) the Foreman still
## says so before the dark; the nights before days that it doesn't come say nothing of it.
func test_a_night_with_no_roll_call_still_hears_the_carrier_is_due() -> void:
	_on_day(Progress.Stage.DAY_4)  # calendar day 4
	await _roll_call()
	assert_array(_heard).is_equal(CrewLines.CARRIER_DUE)
	assert_array(_read).is_empty()
	_heard.clear()
	Calendar.restore(5)
	await _roll_call()
	assert_array(_heard).is_empty()
	# After the storm he never comes, so nobody says he will
	_gs.progress.flag(Progress.STORM_HIT)
	Calendar.restore(4)
	await _roll_call()
	assert_array(_heard).is_empty()


func test_roll_calls_the_night_before_a_day_without_him_say_nothing_of_the_carrier() -> void:
	_on_day(Progress.Stage.DAY_2)  # calendar day 2: tomorrow is day 3
	_gs.progress.record_delivery(20)
	await _roll_call()
	for line in _heard:
		assert_str(line[1]).not_contains("Moss")


# --- The tally -----------------------------------------------------------------------

func test_on_day_one_the_pilot_comes_in_last_however_much_they_bring() -> void:
	for pilot in [0, 4, 14, 45, 120, 600]:
		var rows := RollCall.standings(Progress.Stage.DAY_1, pilot, pilot > 0)
		assert_int(rows.size()).is_equal(3)
		assert_str(rows[-1][0]).override_failure_message("pilot %d" % pilot).is_equal(CrewLines.PILOT)
		assert_bool(RollCall.topped(rows)).is_false()


func test_on_day_two_one_block_tops_it_narrowly_and_none_does_not() -> void:
	for pilot in [2, 9, 30, 80, 400]:
		var rows := RollCall.standings(Progress.Stage.DAY_2, pilot, true)
		assert_str(rows[0][0]).override_failure_message("pilot %d" % pilot).is_equal(CrewLines.PILOT)
		assert_bool(RollCall.topped(rows)).is_true()
		var lead: int = pilot - rows[1][1]
		assert_int(lead).is_greater(0)
		assert_int(lead).is_less_equal(maxi(1, ceili(pilot * 0.05)))
		assert_str(rows[1][0]).is_equal("DALLA")
	var none := RollCall.standings(Progress.Stage.DAY_2, 0, false)
	assert_str(none[-1][0]).is_equal(CrewLines.PILOT)
	assert_bool(RollCall.topped(none)).is_false()


func test_deliveries_count_toward_the_day_they_were_made_on() -> void:
	_on_day(Progress.Stage.DAY_1)
	_deliver(12)
	_deliver(8)
	_on_day(Progress.Stage.DAY_2)
	_deliver(30)
	assert_int(_gs.progress.delivered(Progress.Stage.DAY_1)).is_equal(20)
	assert_int(_gs.progress.blocks_delivered(Progress.Stage.DAY_1)).is_equal(2)
	assert_int(_gs.progress.delivered(Progress.Stage.DAY_2)).is_equal(30)
	assert_int(_gs.progress.blocks_delivered(Progress.Stage.DAY_2)).is_equal(1)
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
	_on_day(Progress.Stage.DAY_2)
	_gs.progress.record_delivery(9)
	_gs.progress.flag(Progress.TOPPED_TALLY)
	Save.save(_gs, null, SAVE_FILE)
	# Written through as it is counted, too, once there is a save
	_gs.progress.record_delivery(5)
	var loaded := Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	assert_int(loaded.stage()).is_equal(Progress.Stage.DAY_2)
	assert_int(loaded.delivered(Progress.Stage.DAY_1)).is_equal(17)
	assert_int(loaded.delivered(Progress.Stage.DAY_2)).is_equal(14)
	assert_int(loaded.blocks_delivered(Progress.Stage.DAY_2)).is_equal(2)
	assert_bool(loaded.flagged(Progress.TOPPED_TALLY)).is_true()
	# A new game's ledger starts the tally over
	assert_int(loaded.fresh().delivered_total()).is_equal(0)


# --- The days ------------------------------------------------------------------------

func test_days_going_by_never_move_the_prologue_on() -> void:
	for stage in [Progress.Stage.DAY_1, Progress.Stage.DAY_2, Progress.Stage.DAY_3, Progress.Stage.DAY_4]:
		_on_day(stage)
		for i in 4:
			Calendar.end_day()
		assert_int(_gs.progress.stage()).is_equal(stage)


func test_a_rest_moves_the_story_on_only_once_the_job_is_done() -> void:
	_on_day(Progress.Stage.DAY_1)
	assert_bool(_gs.progress.advance_after_rest()).is_false()
	_gs.progress.record_delivery(6)
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.DAY_1)
	assert_bool(_gs.progress.advance_after_rest()).is_true()
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.DAY_2)
	_gs.progress.record_delivery(9)  # a block, but no good scrap
	_gs.progress.record_block(false)
	assert_bool(_gs.progress.advance_after_rest()).is_false()
	_gs.progress.record_block(true)
	_gs.progress.record_block(false, true)
	assert_bool(_gs.progress.advance_after_rest()).is_true()
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.DAY_3)
	assert_bool(_gs.progress.advance_after_rest()).is_false()
	assert_bool(_gs.progress.end_day_3()).is_true()
	assert_bool(_gs.progress.advance_after_rest()).is_true()
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.DAY_4)
	assert_bool(_gs.progress.advance_after_rest()).is_false()  # nothing scripted past it yet


func test_a_job_done_days_late_still_counts() -> void:
	_on_day(Progress.Stage.DAY_1)
	for i in 5:
		Calendar.end_day()
	_gs.progress.record_delivery(6)
	assert_bool(_gs.progress.advance_after_rest()).is_true()
	assert_int(Almanac.days_until_shower()).is_equal(Almanac.SHOWER_STAGE - Progress.Stage.DAY_2)


func test_a_rest_with_the_job_undone_stays_put_and_reads_no_forecast() -> void:
	_on_day(Progress.Stage.DAY_2)
	_gs.progress.record_delivery(60)
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(ship)
	await _pump(func() -> void: await Rest.run(ship, null, func(_g, _s) -> void: pass))
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.DAY_2)
	assert_bool(_gs.progress.flagged(Progress.TOPPED_TALLY)).is_false()
	assert_str(_heard[-1][1]).contains("no good scrap")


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
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.DAY_2)
	assert_int(Calendar.day).is_equal(2)
	# The day turned after the whole roll call had been read
	assert_array(stages).is_equal([[Progress.Stage.DAY_2, 11]])  # the carrier's word included
	assert_str(_heard[-1][1]).contains("heading our way")


## Day 3 ends like a normal day (#290): roll call at the rest, and with its job done
## (Progress.end_day_3) the story wakes on DAY_4. With it undone, it stays on DAY_3.
func test_a_rest_on_day_three_plays_roll_call_and_moves_on_once_its_job_is_done() -> void:
	_on_day(Progress.Stage.DAY_3)
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(ship)
	await _pump(func() -> void: await Rest.run(ship, null, func(_g, _s) -> void: pass))
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.DAY_3)
	assert_str(_heard[0][1]).is_equal(CrewLines.ROLL_CALL_OPEN[Progress.Stage.DAY_3][1])
	# No signal yet (no big cell, #326): a plain shift, and nobody names it
	assert_str(_heard[-1][1]).is_equal(CrewLines.VERDICT["day3_quiet"][-1][1])
	assert_str(_heard[-1][1].to_lower()).not_contains("signal")
	_heard.clear()
	# The signal up and not looked at
	_gs.progress.flag(Progress.SIGNAL_FOUND)
	await _pump(func() -> void: await Rest.run(ship, null, func(_g, _s) -> void: pass))
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.DAY_3)
	# Calendar day 4's night: MOSS's carrier is due on day 5, said after the verdict
	assert_str(_heard[-2][1]).is_equal(CrewLines.VERDICT["day3_none"][-1][1])
	assert_array(_heard[-1]).is_equal(CrewLines.CARRIER_DUE[0])
	_heard.clear()
	_gs.progress.end_day_3()
	await _pump(func() -> void: await Rest.run(ship, null, func(_g, _s) -> void: pass))
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.DAY_4)
	assert_str(_heard[-2][1]).is_equal(CrewLines.VERDICT["day3_done"][-1][1])
	assert_str(_heard[-1][1]).override_failure_message("the shower is still a way off after day 3") \
		.is_not_equal(CrewLines.FORECAST_NEAR[1])


# --- The forecast --------------------------------------------------------------------

## Pushed past day 3 (#291): two stages past DAY_4, day 6 on a run with each job done in a day.
func test_the_shower_is_due_past_day_three_only_in_the_prologue() -> void:
	_on_day(Progress.Stage.DAY_1)
	assert_bool(Almanac.happens_on(Almanac.Event.METEOR_SHOWER, 6)).is_true()
	assert_bool(Almanac.happens_on(Almanac.Event.METEOR_SHOWER, 3)).is_false()
	assert_int(Almanac.next_day(Almanac.Event.METEOR_SHOWER)).is_equal(6)
	assert_int(Almanac.days_until_shower()).is_equal(5)
	_on_day(Progress.Stage.DAY_2)
	assert_int(Almanac.days_until_shower()).is_equal(4)
	_on_day(Progress.Stage.DAY_3)
	assert_int(Almanac.days_until_shower()).is_equal(3)
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	assert_bool(Almanac.happens_on(Almanac.Event.METEOR_SHOWER, 6)).is_false()
	assert_int(Almanac.next_day(Almanac.Event.METEOR_SHOWER, 1)).is_equal(-1)
	assert_int(Almanac.days_until_shower()).is_equal(-1)


func test_resting_into_day_three_announces_no_shower() -> void:
	var began: Array = []
	var on_began := func(event: int, day: int) -> void: began.append([event, day])
	EventBus.sky_event_began.connect(on_began)
	_on_day(Progress.Stage.DAY_2)
	_gs.progress.record_block(true)
	_gs.progress.record_block(false, true)
	_gs.progress.advance_after_rest()
	Calendar.end_day()
	EventBus.sky_event_began.disconnect(on_began)
	assert_array(began).not_contains([[Almanac.Event.METEOR_SHOWER, 3]])


## The Foreman never says how many days off it is.
func test_the_forecast_names_no_number_of_days() -> void:
	for days in [1, 2, 3, 9]:
		var text: String = RollCall.forecast(days)[0][1]
		for word in ["day", "tomorrow", "tonight", str(days)]:
			assert_bool(text.to_lower().contains(word)).override_failure_message(text).is_false()
	assert_array(RollCall.forecast(0)).is_empty()
	assert_array(RollCall.forecast(-1)).is_empty()


# --- Chatter -------------------------------------------------------------------------

func test_each_prologue_day_has_a_morning_and_delivery_lines_from_the_crew() -> void:
	var crew := ["FOREMAN", "DALLA", "BEX", "OLLO"]
	for stage in [Progress.Stage.DAY_1, Progress.Stage.DAY_2, Progress.Stage.DAY_3, Progress.Stage.DAY_4]:
		assert_bool(CrewLines.MORNING.has(stage)).is_true()
		for line in CrewLines.MORNING[stage] + CrewLines.DELIVERY[stage] + [CrewLines.FIRST_DELIVERY[stage]]:
			assert_bool(line[0] in crew).override_failure_message(str(line)).is_true()
	assert_bool(CrewLines.MORNING.has(Progress.Stage.POST_STORM)).is_false()
	# Day 1 sends the pilot after Dalla; day 3 to Rook, where the signal comes up (SIGNAL)
	assert_str(" ".join(CrewLines.MORNING[Progress.Stage.DAY_1].map(func(l): return l[1]))).contains("Dalla")
	assert_str(" ".join(CrewLines.MORNING[Progress.Stage.DAY_3].map(func(l): return l[1]))).contains("Rook")


func test_the_first_delivery_of_a_day_gets_a_reaction_and_the_next_waits_its_turn() -> void:
	var chatter := auto_free(CrewChatter.new()) as CrewChatter
	add_child(chatter)
	chatter.set_process(false)
	Playtest.active = false  # the chatter only stays quiet under the playtest driver
	_on_day(Progress.Stage.DAY_1)
	_deliver(12)
	await get_tree().process_frame
	var first: Array = CrewLines.FIRST_DELIVERY[Progress.Stage.DAY_1]
	assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal(first[1])
	_deliver(9)
	await get_tree().process_frame
	assert_int(RobotRadio.crew_channel.pending_count()).override_failure_message("rate-limited").is_equal(0)
	chatter._since_reaction = CrewChatter.REACTION_GAP
	_deliver(9)
	await get_tree().process_frame
	assert_int(RobotRadio.crew_channel.pending_count()).is_equal(1)
	assert_str(RobotRadio.crew_channel.pending()[0]["line"].display_text()).is_equal(CrewLines.DELIVERY[Progress.Stage.DAY_1][0][1])


func test_the_morning_is_owed_on_a_new_prologue_day_and_not_after_the_storm() -> void:
	var chatter := auto_free(CrewChatter.new()) as CrewChatter
	add_child(chatter)
	chatter.set_process(false)
	_gs.progress.set_stage(Progress.Stage.DAY_2)
	assert_int(chatter.morning_owed).is_equal(Progress.Stage.DAY_2)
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
			robot.append(RobotRadio.current_line().text)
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
	assert_str(_heard[4][1]).is_equal(CrewChannel.NO_CARRIER)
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
	_gs.progress.set_stage(Progress.Stage.DAY_3)
	_gs.progress.flag(Progress.STORM_HIT)
	assert_bool(RollCall.plays_empty(_gs.progress)).is_false()


## A block let go of into the bay and gone below, as ScrapIntake does it.
func _deliver(value: int) -> void:
	_gs.progress_delivery(value)
	EventBus.scrap_delivered.emit(value)
