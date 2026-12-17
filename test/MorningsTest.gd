extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## The prologue's mornings (#400): each one after day 1 is picked from what the pilot has
## (Mornings.pick), in order; saves from the fixed days land where they stood; and ordinary
## shifts go on for as long as the pilot likes.

const S := Progress.Stage

var _gs: GameState
var _heard: Array = []


func before_test() -> void:
	RobotRadio.reset()
	Rest.clear()
	Calendar.restore(Calendar.FIRST_DAY)
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	Almanac.prologue_probe = func() -> bool: return _gs.progress.in_prologue()
	_heard.clear()


func after_test() -> void:
	Almanac.prologue_probe = Callable()
	RobotRadio.reset()
	Rest.clear()
	Calendar.restore(Calendar.FIRST_DAY)


## A new game's ledger past day 1, with `has` of: told, cell, signal, out, fitted.
func _with(has: Array) -> Progress:
	var p := Progress.new()
	p.set_stage(S.DAY_1)
	Gear.start(p)
	p.record_delivery(10)
	p.start_day(S.ORDINARY)
	if "told" in has:
		p.flag(Progress.JOB_TOLD)
	if "cell" in has:
		p.mark(Progress.OWNED_GEAR, Gear.CELL)
	if "signal" in has:
		p.flag(Progress.SIGNAL_FOUND)
	if "out" in has:
		p.mark(Progress.ARTIFACT_OUT, "TALLOW")
	if "fitted" in has:
		p.mark(Progress.FITTED_STONES, str(GateChunks.STONE_1))
	return p


# --- The pick ----------------------------------------------------------------------------

func test_each_row_of_the_list() -> void:
	for row in [
		[[], S.JOB],
		[["told"], S.ORDINARY],
		[["told", "cell"], S.HEADING],
		[["told", "cell", "signal"], S.REMIND],
		[["told", "cell", "signal", "out"], S.STONE_OUT],
		[["told", "cell", "signal", "out", "fitted"], S.OPEN],
	]:
		assert_int(Mornings.pick(_with(row[0]))).override_failure_message(str(row[0])).is_equal(row[1])


## Things done out of order: the first row that fits still wins.
func test_the_order_when_several_fit() -> void:
	for row in [
		[["cell"], S.HEADING],  # the cell before he ever spoke of the job
		[["signal"], S.REMIND],  # an old save: the heading came on the stock cell
		[["out"], S.STONE_OUT],  # her stone out before anybody sent them
		[["cell", "out"], S.STONE_OUT],
		[["signal", "out"], S.STONE_OUT],
		[["fitted"], S.OPEN],
		[["out", "fitted"], S.OPEN],
		[["cell", "fitted"], S.OPEN],
		[["cell", "signal", "fitted"], S.OPEN],
	]:
		assert_int(Mornings.pick(_with(row[0]))).override_failure_message(str(row[0])).is_equal(row[1])


func test_a_stone_taken_in_at_the_bay_in_an_old_save_counts_as_fitted() -> void:
	var p := _with(["signal", "out"])
	p.finish_tallow()
	assert_int(Mornings.pick(p)).is_equal(S.OPEN)


func test_day_one_holds_until_a_block_is_in_and_the_storm_holds_everything() -> void:
	var p := Progress.new()
	p.set_stage(S.DAY_1)
	p.mark(Progress.OWNED_GEAR, Gear.CELL)
	assert_int(Mornings.pick(p)).is_equal(S.DAY_1)
	p.record_delivery(5)
	assert_int(Mornings.pick(p)).is_equal(S.HEADING)
	p.flag(Progress.STORM_HIT)
	assert_int(Mornings.pick(p)).is_equal(S.DAY_1)
	assert_int(Mornings.pick(Progress.new())).is_equal(S.POST_STORM)


## Bought at noon, it changes tomorrow.
func test_what_the_pilot_gets_mid_day_changes_the_next_morning_only() -> void:
	_gs.progress = _with(["told"])
	Gear.grant(_gs.progress, Gear.CELL)
	assert_int(_gs.progress.stage()).is_equal(S.ORDINARY)
	Calendar.end_day()
	assert_int(_gs.progress.stage()).is_equal(S.HEADING)


## Each story warp's ledger picks on from where it starts: nothing it skipped comes back.
func test_a_warp_picks_on_from_where_it_starts() -> void:
	for pair in [[S.JOB, S.JOB], [S.ORDINARY, S.ORDINARY], [S.HEADING, S.HEADING], [S.REMIND, S.REMIND], [S.OPEN, S.OPEN]]:
		var p := Progress.new()
		Mornings.seed_for(p, pair[0])
		p.set_stage(pair[0])
		Gear.start(p)
		assert_int(Mornings.pick(p)).override_failure_message(Progress.Stage.keys()[pair[0]]).is_equal(pair[1])


# --- Old saves ---------------------------------------------------------------------------

## A save as the game wrote it on old day `day`, with `facts` flagged, and a stone out if `out`.
func _old_save(day: String, facts: Array = [], tally: Array = [], out := false) -> Progress:
	var store := Progress.MemoryStore.new()
	store.write(Progress.STAGE, PackedStringArray([day]))
	store.write(Progress.TALLY, PackedStringArray(tally))
	for kind in facts + [Progress.GEAR_KEPT]:
		store.write(kind, PackedStringArray([kind]))
	if out:
		store.write(Progress.ARTIFACT_OUT, PackedStringArray(["TALLOW"]))
	return Progress.new(store).resumed()


func test_old_saves_load_where_they_stood_and_wake_on_the_right_morning() -> void:
	var up := Progress.SIGNAL_FOUND
	for row in [
		[_old_save("DAY_1"), S.DAY_1, S.DAY_1],
		[_old_save("DAY_2"), S.ORDINARY, S.JOB],
		[_old_save("DAY_3"), S.HEADING, S.JOB],  # the signal still comes up today; no cell, so not tomorrow
		[_old_save("DAY_3", [up]), S.REMIND, S.REMIND],
		[_old_save("DAY_3", [up], [], true), S.STONE_OUT, S.STONE_OUT],
		[_old_save("DAY_3", [up, Progress.TALLOW_DONE], [], true), S.STONE_OUT, S.OPEN],
		[_old_save("DAY_4"), S.OPEN, S.OPEN],
		[_old_save("DAY_4", [up, Progress.TALLOW_DONE], [], true), S.OPEN, S.OPEN],
		[_old_save("POST_STORM"), S.POST_STORM, S.POST_STORM],
	]:
		var p: Progress = row[0]
		assert_int(p.stage()).is_equal(row[1])
		assert_int(Mornings.pick(p)).is_equal(row[2])


func test_an_old_saves_tally_is_kept() -> void:
	var p := _old_save("DAY_3", [], ["DAY_1:20:2", "DAY_2:41:3", "DAY_3:9:1"])
	assert_int(p.delivered_today()).is_equal(9)
	assert_int(p.blocks_today()).is_equal(1)
	assert_int(p.delivered_total()).is_equal(70)
	assert_array(Array(p.tally_keys())).is_equal(["TODAY:9:1", "BEFORE:61:5"])
	p.start_day(S.ORDINARY)
	assert_int(p.delivered_today()).is_equal(0)
	assert_int(p.delivered_total()).is_equal(70)


## What an old day took for granted outlasts it: the next morning's stage is written over the
## old day's name, and a load after that still has it all.
func test_what_an_old_day_gave_survives_the_next_morning_and_a_reload() -> void:
	for row in [["DAY_3", [Gear.BOOST], S.JOB], ["DAY_4", Gear.ALL, S.OPEN]]:
		var store := Progress.MemoryStore.new()
		store.write(Progress.STAGE, PackedStringArray([row[0]]))
		var p := Progress.new(store).resumed()
		p.start_day(Mornings.pick(p))
		var again := Progress.new(store).resumed()
		assert_int(again.stage()).override_failure_message(row[0]).is_equal(row[2])
		for id in row[1]:
			assert_bool(Gear.owns(again, id)).override_failure_message("%s %s" % [row[0], id]).is_true()
		assert_bool(again.flagged(Progress.TALLOW_DONE)).is_equal(row[0] == "DAY_4")


## The gear ids Progress keeps for old saves are Gear's.
func test_the_gear_of_old_days_is_real_gear() -> void:
	for day in Progress.OLD_DAY_GEAR:
		for id in Progress.OLD_DAY_GEAR[day]:
			assert_bool(id in Gear.ALL).override_failure_message(id).is_true()


# --- The Foreman's job (#402) ------------------------------------------------------------

func _chatter() -> CrewChatter:
	var chatter := auto_free(CrewChatter.new()) as CrewChatter
	chatter.set_process(false)
	add_child(chatter)
	return chatter


func _new_game_on_day_two() -> void:
	_gs.progress = Progress.new()
	_gs.progress.set_stage(S.DAY_1)
	Gear.start(_gs.progress)
	_gs.progress.record_delivery(12)
	Calendar.end_day()


## What the channel says from here on is only what the test brings on.
func _clear_channel() -> void:
	_drain()
	_heard.clear()


## Told once, the cell bought whenever, the heading the next morning with the signal behind it.
func test_the_job_waits_on_the_cell_and_the_heading_comes_the_next_morning() -> void:
	for bought_on in [2, 5]:
		_clear_channel()
		Calendar.restore(Calendar.FIRST_DAY)
		var chatter := _chatter()
		var odd := auto_free(OddReturn.new()) as OddReturn
		odd.set_process(false)
		add_child(odd)
		_new_game_on_day_two()
		assert_int(_gs.progress.stage()).is_equal(S.JOB)
		chatter.play_morning()
		_drain()
		assert_array(_heard).is_equal(Said.t(CrewLines.MORNING[S.JOB][0]))
		assert_bool(_gs.progress.flagged(Progress.JOB_TOLD)).is_true()
		while Calendar.day < bought_on:
			Calendar.end_day()
			assert_int(_gs.progress.stage()).is_equal(S.ORDINARY)
		_clear_channel()
		Gear.grant(_gs.progress, Gear.CELL)
		_drain()
		assert_array(_heard).is_equal(Said.t(CrewLines.CELL_BOUGHT))
		assert_bool(_gs.progress.flagged(Progress.SIGNAL_FOUND)).override_failure_message("not before the morning").is_false()
		_clear_channel()
		Calendar.end_day()
		assert_int(_gs.progress.stage()).is_equal(S.HEADING)
		chatter.play_morning()
		_drain()
		# the greeting, then where it is; Dalla's lines after it have key names filled in
		assert_int(_heard.size()).is_equal(CrewLines.MORNING[S.HEADING][0].size() + CrewLines.SIGNAL.size())
		assert_array(_heard.slice(0, 2)).is_equal([Said.t(CrewLines.MORNING[S.HEADING][0][0]), Said.t(CrewLines.SIGNAL[0])])
		assert_bool(_gs.progress.flagged(Progress.SIGNAL_FOUND)).is_true()
		chatter.free()
		odd.free()


func test_a_cell_bought_before_the_job_gets_the_short_version() -> void:
	var chatter := _chatter()
	_new_game_on_day_two()
	_clear_channel()
	Gear.grant(_gs.progress, Gear.CELL)  # he hasn't brought it up yet
	_drain()
	assert_array(_heard).is_empty()
	Calendar.end_day()
	chatter.play_morning()
	_drain()
	assert_array(_heard).is_equal(Said.t(CrewLines.HEADING_UNTOLD))
	assert_bool(_gs.progress.flagged(Progress.JOB_TOLD)).is_true()


func test_her_stone_out_first_means_no_job_and_no_heading() -> void:
	var chatter := _chatter()
	for told in [false, true]:
		_new_game_on_day_two()
		if told:
			chatter.play_morning()
		_gs.progress.mark(Progress.ARTIFACT_OUT, "derelict_01")
		_clear_channel()
		Gear.grant(_gs.progress, Gear.CELL)
		_drain()
		assert_array(_heard).override_failure_message("told %s" % told).is_empty()
		Calendar.end_day()
		assert_int(_gs.progress.stage()).is_equal(S.STONE_OUT)


# --- Ordinary days, on and on ------------------------------------------------------------

## Says everything on the crew channel, noting it.
func _drain() -> void:
	while RobotRadio.crew_channel.is_active():
		var line := RobotRadio.crew_channel.current_line()
		_heard.append([line.callsign, line.display_text()])
		RobotRadio.crew_advance()


## Ten in a row from a new game's day 1: every one has its morning and a whole roll call, the
## same words never two days running, with no lesson and no forecast.
func test_ten_ordinary_days_in_a_row() -> void:
	var chatter := auto_free(CrewChatter.new()) as CrewChatter
	chatter.set_process(false)
	add_child(chatter)
	_gs.progress = Progress.new()
	_gs.progress.set_stage(S.DAY_1)
	Gear.start(_gs.progress)
	_gs.progress.record_delivery(12)
	chatter.morning_owed = -1
	var was := {"morning": [], "night": []}
	for day in range(2, 12):
		Calendar.end_day()
		var why := "day %d" % day
		assert_int(Calendar.day).is_equal(day)
		assert_int(_gs.progress.stage()).override_failure_message(why).is_equal(S.JOB if day == 2 else S.ORDINARY)
		for r in CrewDays.routes(_gs.progress.stage()):
			assert_str(String(r.lesson)).override_failure_message(why).is_empty()
		assert_int(chatter.morning_owed).override_failure_message(why).is_equal(_gs.progress.stage())
		_heard.clear()
		chatter.play_morning()
		_drain()
		assert_array(_heard).override_failure_message(why).is_not_empty()
		assert_array(_heard).override_failure_message(why).is_not_equal(was["morning"])
		was["morning"] = _heard.duplicate()
		assert_int(chatter.morning_owed).is_equal(-1)
		_gs.progress.record_delivery(10)
		assert_int(_gs.progress.delivered_today()).override_failure_message("the tally starts over").is_equal(10)
		var parts := RollCall.script(_gs.progress, Almanac.days_until_shower(), day)
		for part in ["open", "check_ins", "tally", "verdict"]:
			assert_array(parts[part]).override_failure_message("%s %s" % [why, part]).is_not_empty()
		assert_array(parts["forecast"]).is_empty()
		assert_array(parts["verdict"]).override_failure_message(why).is_not_equal(was["night"])
		was["night"] = parts["verdict"]
	assert_int(_gs.progress.delivered_total()).is_equal(112)


## A lost clone or a tow ends the day too (Calendar.end_day), and wakes on a picked morning.
func test_a_day_lost_after_the_first_block_still_wakes_on_day_two() -> void:
	_gs.progress = Progress.new()
	_gs.progress.set_stage(S.DAY_1)
	Calendar.end_day()
	assert_int(_gs.progress.stage()).is_equal(S.DAY_1)
	_gs.progress.record_delivery(4)
	Calendar.end_day()
	assert_int(_gs.progress.stage()).is_equal(S.JOB)
