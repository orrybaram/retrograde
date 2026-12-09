extends RefCounted
class_name RollCall

## Roll call at rest in the prologue's first three days, on the crew channel. The pilot asks to
## REST at SRV-7; before the dark comes down (Rest.run) the Foreman calls the crew home
## (CrewFleet.recall_all), and the chatter log plays:
##
##   the Foreman's call -> (the crew fly in, up to RECALL_WAIT) -> each crew member checks in
##   -> the Foreman's own check-in and the tally -> his verdict
##   -> EventBus.tally_read(stage, topped), and any hold -> MOSS due tomorrow? -> the forecast
##
## The rest waits for it to finish, so the pilot sees it all in the berth. DAY_3 ends like the
## others (its job, Progress.end_day_3). DAY_4, a routine day with nothing scripted yet, has
## none. After the storm, the first rest plays it once more, empty (run_empty):
## the crew slots go by with nobody in them. Nothing after that.
##
## The tally reads the Stores the pilot delivered that day (Progress.delivered) against
## scripted crew numbers derived from it (standings), so it reads as a race: on DAY_1 the
## pilot comes in last; on DAY_2 a pilot who delivered good scrap (Progress.outcome_met) tops it,
## narrowly, and one who didn't does not. Topping DAY_2 marks Progress.TOPPED_TALLY.
##
## Only those who fly are on the tally: Dalla, Ollo and the pilot (CrewDays).
##
## The forecast is the Almanac's METEOR_SHOWER (Almanac.days_until_shower), read only when
## the day's job is done and the story is about to move on.
##
## When MOSS's carrier comes in tomorrow (MossCarrier.in_on), the Foreman says so before the
## forecast (CrewLines.CARRIER_DUE). A rest with no roll call (DAY_4, or the days after a
## stage's job is done on a later calendar day) still hears that line on its own, before the
## dark (carrier_due).
##
## Lines are data (CrewLines). Nothing here rolls a random number.

## Longest the roll call waits for the crew to fly home before the check-ins (s). Anyone still
## out then is put in their berth: nobody checks in from anywhere else.
const RECALL_WAIT := 15.0
## Roll call's lines stay up this share of a line's usual read time (RadioLine.read_scale):
## short call-and-answer lines, read at a glance.
const READ_PACE := 0.65
## The crew's check-ins go quicker still: one short line each, and the last one stays up
## (faded) under the next, so each crew member answers right after the one before.
const CHECK_IN_PACE := 0.4
## The tally and the Foreman's verdict go at this pace: the numbers and his word on them,
## one after another without a pause between.
const TALLY_PACE := 0.4
## Slack on top of the lines' own time before a wait for the channel gives up (s): a channel
## nothing plays out (no chatter log) must never hold the rest forever.
const QUIET_SLACK := 6.0

## The crew's day-1 numbers when the pilot brings in little: [callsign, floor, scale, add].
## Each reads max(floor, ceil(pilot * scale) + add), so everyone stays ahead of the pilot.
const DAY_1_CREW := [
	["DALLA", 64, 1.5, 6],
	["OLLO", 42, 1.08, 2],
]
## Day 2 when the pilot delivered: each crew member trails the pilot by
## max(min_gap, ceil(pilot * share)) - [callsign, min_gap, share]. Dalla runs them closest.
const DAY_2_CHASE := [
	["DALLA", 1, 0.04],
	["OLLO", 4, 0.3],
]
## Day 2 without good scrap: the crew's own numbers, at least this far ahead of the pilot.
const DAY_2_LEAD := 3
const DAY_2_CREW := [["DALLA", 58], ["OLLO", 44]]

## The empty roll call after the storm (run_empty): [callsign, text] in the order the slots
## go by. The crew's slots come and go with nothing in them, the pilot checks in as always,
## the Foreman's slot (his check-in and the tally) is empty too, and the channel ends on no
## carrier.
const EMPTY := [
	["DALLA", ""],
	["BEX", ""],
	["OLLO", ""],
	["FOREMAN", ""],
	["", CrewChannel.NO_CARRIER],
]
## What UNIT-7 says after the empty roll call.
const MSG_EMPTY := preload("res://entities/Robot/radio/messages/empty_roll_call.tres")
## Slack on top of UNIT-7's lines' read time before the rest stops waiting for it (s).
const ROBOT_SLACK := 4.0

## Reasons something is holding the roll call before its forecast (hold / release).
static var _holds := {}


## Whether a rest on prologue `stage` (Progress.Stage) plays a roll call: DAY_1 to DAY_3.
static func plays_on(stage: int) -> bool:
	return stage == Progress.Stage.DAY_1 or stage == Progress.Stage.DAY_2 or stage == Progress.Stage.DAY_3


## Holds the roll call after the tally (EventBus.tally_read) until release(`reason`), for
## anything that wants the pilot's attention before the forecast. Every hold is let go when a roll call
## starts.
static func hold(reason: StringName) -> void:
	_holds[reason] = true


static func release(reason: StringName) -> void:
	_holds.erase(reason)


static func is_held() -> bool:
	return not _holds.is_empty()


## The tally on `stage` when the pilot delivered `pilot` Stores, `done` with the stage's job or not: every
## name (crew callsigns and CrewLines.PILOT) with its Stores, highest first. Ties keep the
## crew ahead of the pilot.
static func standings(stage: int, pilot: int, done: bool) -> Array:
	var rows := []
	if stage == Progress.Stage.DAY_2 and done:
		for c in DAY_2_CHASE:
			rows.append([c[0], maxi(0, pilot - maxi(c[1], ceili(pilot * c[2])))])
	elif stage == Progress.Stage.DAY_2:
		for c in DAY_2_CREW:
			rows.append([c[0], maxi(c[1], pilot + DAY_2_LEAD)])
	else:
		for c in DAY_1_CREW:
			rows.append([c[0], maxi(c[1], ceili(pilot * c[2]) + c[3])])
	rows.append([CrewLines.PILOT, pilot])
	# Stable: insertion sort, highest first, the pilot after anyone they only tie
	var out := []
	for row in rows:
		var at := out.size()
		while at > 0 and out[at - 1][1] < row[1]:
			at -= 1
		out.insert(at, row)
	return out


## Whether the pilot leads `standings`.
static func topped(rows: Array) -> bool:
	return not rows.is_empty() and rows[0][0] == CrewLines.PILOT


## The Foreman reading `standings` out: "Dalla 64. Me 57. ... New hand 12."
static func tally_text(rows: Array) -> String:
	var parts := PackedStringArray()
	for row in rows:
		parts.append("%s %d" % [CrewLines.TALLY_NAMES.get(row[0], str(row[0]).capitalize()), row[1]])
	return ". ".join(parts) + "."


## Which verdict (CrewLines.VERDICT) follows the tally. On DAY_3 `done` is the day's job
## (Progress.DAY_3_DONE), and `heard` whether the signal has come up (Progress.SIGNAL_FOUND):
## a day 3 before it is a plain shift that names no signal.
static func verdict(stage: int, blocks: int, is_top: bool, done := false, heard := true) -> String:
	if stage == Progress.Stage.DAY_3:
		if done:
			return "day3_done"
		return "day3_none" if heard else "day3_quiet"
	if stage == Progress.Stage.DAY_2:
		if is_top:
			return "day2_top"
		return "day2_short" if blocks > 0 else "day2_none"
	return "day1_last" if blocks > 0 else "day1_none"


## The forecast for a shower `days` away (Almanac.days_until_shower); none when it is not due.
static func forecast(days: int) -> Array:
	if days <= 0:
		return []
	return [CrewLines.FORECAST_NEAR if days == 1 else CrewLines.FORECAST]


## The Foreman's word that MOSS's carrier is in on `tomorrow` (a calendar day), or none
## when it isn't (MossCarrier.in_on). The night before his first visit says who he is.
static func carrier_due(tomorrow: int, progress: Progress) -> Array:
	if not MossCarrier.in_on(tomorrow, progress):
		return []
	return (CrewLines.CARRIER_DUE_FIRST if MossCarrier.visit(tomorrow) == 0 else CrewLines.CARRIER_DUE).duplicate()


## Roll call's lines on `stage` for what `progress` holds, with the shower `shower_days` off,
## in parts: {open, check_ins, tally, verdict, carrier, forecast} (each [[callsign, text], ...])
## and `topped`. `carrier` is carrier_due for `tomorrow` (no word with -1). Empty when
## `stage` has no roll call.
static func script(stage: int, progress: Progress, shower_days: int, tomorrow := -1) -> Dictionary:
	if not plays_on(stage):
		return {}
	var pilot := progress.delivered(stage)
	var blocks := progress.blocks_delivered(stage)
	var done := progress.stage() == stage and progress.outcome_met()
	var rows := standings(stage, pilot, done)
	var is_top := topped(rows)
	var check_ins := []
	var lines: Dictionary = CrewLines.CHECK_IN[stage]
	for who in CrewLines.CHECK_IN_ORDER:
		check_ins.append([who, lines[who]])
	return {
		"open": [CrewLines.ROLL_CALL_OPEN[stage]],
		"check_ins": check_ins,
		"tally": [["FOREMAN", CrewLines.TALLY_INTRO], ["FOREMAN", tally_text(rows)]],
		"verdict": CrewLines.VERDICT[verdict(stage, blocks, is_top, done, progress.flagged(Progress.SIGNAL_FOUND))].duplicate(),
		"carrier": carrier_due(tomorrow, progress) if tomorrow >= 0 else [],
		"forecast": forecast(shower_days) if done else [],
		"topped": is_top,
		"standings": rows,
	}


## Every line of `script` in the order it plays.
static func sequence(parts: Dictionary) -> Array:
	var out := []
	for key in ["open", "check_ins", "tally", "verdict", "carrier", "forecast"]:
		out.append_array(parts.get(key, []))
	return out


## Plays roll call for the stage the story is on, if it has one, and returns once the
## forecast has been read. A night with no roll call still hears that MOSS is due tomorrow,
## if he is (carrier_due). `alive` (optional, -> bool) false stops it where it is: the rest
## was cut off (a new game, a load).
static func run(tree: SceneTree, alive := Callable()) -> void:
	var gs := tree.get_first_node_in_group("game_state") as GameState
	if gs and plays_empty(gs.progress):
		await run_empty(tree, alive)
		return
	if gs == null:
		return
	if not plays_on(gs.progress.stage()):
		var due := carrier_due(Calendar.day + 1, gs.progress)
		if not due.is_empty():
			_say(due)
			await _quiet(tree, alive)
		return
	_holds.clear()
	var stage := gs.progress.stage()
	var parts := script(stage, gs.progress, Almanac.days_until_shower(), Calendar.day + 1)
	var fleet := CrewFleet.find(tree)
	_say(parts["open"])
	if fleet:
		fleet.recall_all()
	await _wait(tree, alive, func() -> bool: return fleet == null or not is_instance_valid(fleet) or fleet.are_all_home(), RECALL_WAIT)
	if fleet and is_instance_valid(fleet) and not fleet.are_all_home():
		fleet.put_all_home()
	if not await _quiet(tree, alive):
		return
	_say(parts["check_ins"], CHECK_IN_PACE)
	_say(parts["tally"] + parts["verdict"], TALLY_PACE)
	if parts["topped"] and stage == Progress.Stage.DAY_2:
		gs.progress.flag(Progress.TOPPED_TALLY)
	if not await _quiet(tree, alive):
		return
	EventBus.tally_read.emit(stage, parts["topped"])
	if not await _wait(tree, alive, func() -> bool: return not is_held(), INF):
		return
	_say(parts["carrier"] + parts["forecast"])
	await _quiet(tree, alive)


## Whether a rest at `progress` plays the empty roll call: the first one after the storm
## (Progress.STORM_HIT, POST_STORM), once a save (Progress.EMPTY_ROLL_CALL). An old save, or
## a POST_STORM new game, never had a storm hit: none.
static func plays_empty(progress: Progress) -> bool:
	return progress.stage() == Progress.Stage.POST_STORM and progress.flagged(Progress.STORM_HIT) \
		and not progress.flagged(Progress.EMPTY_ROLL_CALL)


## The first night after the storm: the roll call's slots go by on the cut channel with
## nobody in them (EMPTY), then UNIT-7 says something small (MSG_EMPTY). Marked played at the
## start (Progress.EMPTY_ROLL_CALL), so a rest cut off part way never plays it again. The
## channel reads clear while it plays (it is the pilot's own set; nobody else is on it) and is
## dead again after. Every wait is capped like the roll call's, so it never holds the rest.
static func run_empty(tree: SceneTree, alive := Callable()) -> void:
	var gs := tree.get_first_node_in_group("game_state") as GameState
	if gs == null or not plays_empty(gs.progress):
		return
	gs.progress.flag(Progress.EMPTY_ROLL_CALL)
	RobotRadio.crew_signal = 1.0
	for line in EMPTY:
		RobotRadio.crew_dead_air(line[0], line[1])
	var went := await _quiet(tree, alive)
	RobotRadio.crew_signal = 0.0
	if not went:
		return
	if RobotRadio.request(MSG_EMPTY) == RadioQueue.Result.REJECTED:
		return
	var budget := ROBOT_SLACK
	for line in MSG_EMPTY.lines:
		budget += line.display_text().length() / CrewLog.CHARS_PER_SECOND + line.read_time()
	await _wait(tree, alive, func() -> bool: return not RobotRadio.is_active(), budget)


static func _say(lines: Array, pace := READ_PACE) -> void:
	for line in lines:
		RobotRadio.crew(line[0], line[1], {}, pace)


## Waits for the crew channel to go quiet (its lines' read time plus QUIET_SLACK at most).
## False when `alive` says to stop.
static func _quiet(tree: SceneTree, alive: Callable) -> bool:
	var channel := RobotRadio.crew_channel
	var budget := QUIET_SLACK
	if channel.is_active():
		budget += _air_time(channel.current_line(), channel.current_vars())
		for p in channel.pending():
			budget += _air_time(p["line"], p["vars"])
	return await _wait(tree, alive, func() -> bool: return not channel.is_active(), budget)


## How long a line takes in the chatter log: typed out, then read.
static func _air_time(line: RadioLine, vars: Dictionary) -> float:
	return line.display_text(vars).length() / CrewLog.CHARS_PER_SECOND + line.read_time(vars)


## Waits until `done` (-> bool) or `limit` seconds of unpaused time have passed. False when
## `alive` said to stop first.
static func _wait(tree: SceneTree, alive: Callable, done: Callable, limit: float) -> bool:
	var waited := 0.0
	var last := Time.get_ticks_msec()
	while not done.call() and waited < limit:
		if alive.is_valid() and not alive.call():
			return false
		await tree.process_frame
		var now := Time.get_ticks_msec()
		if not tree.paused:
			waited += (now - last) / 1000.0 * Engine.time_scale
		last = now
	return not alive.is_valid() or alive.call()
