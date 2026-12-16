extends RefCounted
class_name RollCall

## Roll call at rest, every night of the prologue, on the crew channel. The pilot asks to
## REST at SRV-7; before the dark comes down (Rest.run) the Foreman calls the crew home
## (CrewFleet.recall_all), and the chatter log plays:
##
##   the Foreman's call -> (the crew land, up to RECALL_WAIT) -> each crew member checks in
##   -> the Foreman's own check-in and the tally -> his verdict
##   -> EventBus.tally_read(stage, beat_dalla), and any hold -> MOSS due tomorrow? -> the forecast
##
## The rest waits for it to finish, so the pilot sees it all in the berth. After the storm, the first rest plays it once more, empty (run_empty):
## the crew slots go by with nobody in them. Nothing after that.
##
## The tally counts scrap blocks, not what they paid: what the pilot brought in that day
## (Progress.blocks_today) against the crew's (standings). On DAY_1 the crew's numbers are scripted from the pilot's, who comes
## in last. From then on it is a race with Dalla: she has numbers of her own, by the day, and a
## pilot who brings in more comes in ahead of her, narrowly. That marks Progress.BEAT_DALLA.
## Ollo tops the board every night, with OLLO_DAY or better: he hauls them in stacks.
##
## Only those who fly are on the tally: Dalla, Ollo and the pilot (CrewDays).
##
## The forecast is the Almanac's METEOR_SHOWER (Almanac.days_until_shower), read only when
## the day asked something of the pilot and it is done (Progress.outcome_met): an ordinary night
## has none, however many go by.
##
## When MOSS's carrier comes in tomorrow (MossCarrier.in_on), the Foreman says so before the
## forecast (CrewLines.CARRIER_DUE).
##
## Lines are data (CrewLines), taken by the calendar day. Nothing here rolls a random number.

## Longest the roll call waits for the crew to land before the check-ins (s): they are put in
## their berths or on the last of the approach (CrewFleet.recall_all). Anyone still
## out then is put in their berth: nobody checks in from anywhere else.
const RECALL_WAIT := 5.0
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

## Dalla's day-1 blocks: max(floor, ceil(pilot * scale) + add), so she stays ahead of the pilot.
const DALLA_DAY_1 := {"floor": 7, "scale": 1.2, "add": 1}
## After day 1, the blocks Dalla brings in on her own, by the day in turn: the one to beat.
const DALLA_DAY: Array[int] = [4, 6, 5, 7]
## A pilot who beats Dalla has her right behind them, by no more than
## max(min_gap, ceil(pilot * share)).
const DALLA_CHASE := {"min_gap": 1, "share": 0.04}
## The blocks Ollo brings in, by the day in turn, day 1 included: whole stacks of three
## (CrewDays.OLLO_HAUL), never under 12.
const OLLO_DAY: Array[int] = [12, 15, 12, 18]
## On a night someone else nears or passes that, Ollo still leads the next best by at least
## max(min_gap, ceil(next best * share)).
const OLLO_LEAD := {"min_gap": 3, "share": 0.05}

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


## Whether a rest on `stage` (Progress.Stage) plays a roll call: any of the prologue.
static func plays_on(stage: int) -> bool:
	return stage != Progress.Stage.POST_STORM


## Holds the roll call after the tally (EventBus.tally_read) until release(`reason`), for
## anything that wants the pilot's attention before the forecast. Every hold is let go when a roll call
## starts.
static func hold(reason: StringName) -> void:
	_holds[reason] = true


static func release(reason: StringName) -> void:
	_holds.erase(reason)


static func is_held() -> bool:
	return not _holds.is_empty()


## The tally on `stage`, calendar day `day`, when the pilot delivered `pilot` blocks: every
## name (crew callsigns and CrewLines.PILOT) with its blocks, highest first. Ties keep the
## crew ahead of the pilot.
static func standings(stage: int, pilot: int, day: int) -> Array:
	var dalla: int
	if stage == Progress.Stage.DAY_1:
		dalla = maxi(DALLA_DAY_1["floor"], ceili(pilot * DALLA_DAY_1["scale"]) + DALLA_DAY_1["add"])
	else:
		dalla = CrewLines.turn(DALLA_DAY, day)
		if pilot > dalla:
			dalla = maxi(dalla, pilot - maxi(DALLA_CHASE["min_gap"], ceili(pilot * DALLA_CHASE["share"])))
	var next := maxi(dalla, pilot)
	var ollo := maxi(CrewLines.turn(OLLO_DAY, day), next + maxi(OLLO_LEAD["min_gap"], ceili(next * OLLO_LEAD["share"])))
	var race := [["DALLA", dalla], [CrewLines.PILOT, pilot]]
	if pilot > dalla:
		race.reverse()
	return [["OLLO", ollo]] + race


## Whether the pilot is ahead of Dalla in `standings`: second, as Ollo always leads.
static func beat_dalla(rows: Array) -> bool:
	return rows.size() > 1 and rows[1][0] == CrewLines.PILOT


## The Foreman reading `standings` out: "Ollo 18. Dalla 7. New hand 2."
static func tally_text(rows: Array) -> String:
	var parts := PackedStringArray()
	for row in rows:
		parts.append("%s %d" % [CrewLines.TALLY_NAMES.get(row[0], str(row[0]).capitalize()), row[1]])
	return ". ".join(parts) + "."


## Which verdict (CrewLines.VERDICT) follows the tally. A TALLOW day speaks of her once the
## signal has come up; before that, and on any other day, it is how the pilot did on the board.
static func verdict(progress: Progress, ahead: bool) -> String:
	var blocks := progress.blocks_today()
	if progress.stage() == Progress.Stage.DAY_1:
		return "day1_last" if blocks > 0 else "day1_none"
	if progress.on_tallow_job() and progress.outcome_met():
		return "tallow_done"
	# Her stone out as the day began is old news: that day is judged on the board
	if progress.stage() in [Progress.Stage.HEADING, Progress.Stage.REMIND] and progress.flagged(Progress.SIGNAL_FOUND):
		return "stone_out" if progress.count(Progress.ARTIFACT_OUT) > 0 else "signal_waiting"
	if ahead:
		return "second"
	return "short" if blocks > 0 else "none"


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


## Roll call's lines on calendar day `day` for what `progress` holds, with the shower
## `shower_days` off, in parts: {open, check_ins, tally, verdict, carrier, forecast} (each
## [[callsign, text], ...]) and `beat_dalla`. Empty when the stage has no roll call.
static func script(progress: Progress, shower_days: int, day: int) -> Dictionary:
	var stage := progress.stage()
	if not plays_on(stage):
		return {}
	var rows := standings(stage, progress.blocks_today(), day)
	var ahead := beat_dalla(rows)
	var check_ins := []
	var lines: Dictionary = CrewLines.turn(CrewLines.pool(CrewLines.CHECK_IN, stage), day)
	for who in CrewLines.CHECK_IN_ORDER:
		check_ins.append([who, lines[who]])
	return {
		"open": [CrewLines.turn(CrewLines.pool(CrewLines.ROLL_CALL_OPEN, stage), day)],
		"check_ins": check_ins,
		"tally": [["FOREMAN", CrewLines.TALLY_INTRO], ["FOREMAN", tally_text(rows)]],
		"verdict": CrewLines.turn(CrewLines.VERDICT[verdict(progress, ahead)], day).duplicate(),
		"carrier": carrier_due(day + 1, progress),
		"forecast": forecast(shower_days) if progress.outcome_met() else [],
		"beat_dalla": ahead,
		"standings": rows,
	}


## Every line of `script` in the order it plays.
static func sequence(parts: Dictionary) -> Array:
	var out := []
	for key in ["open", "check_ins", "tally", "verdict", "carrier", "forecast"]:
		out.append_array(parts.get(key, []))
	return out


## Plays roll call for the stage the story is on, if it has one, and returns once the
## forecast has been read. `alive` (optional, -> bool) false stops it where it is: the rest
## was cut off (a new game, a load).
static func run(tree: SceneTree, alive := Callable()) -> void:
	var gs := tree.get_first_node_in_group("game_state") as GameState
	if gs and plays_empty(gs.progress):
		await run_empty(tree, alive)
		return
	if gs == null or not plays_on(gs.progress.stage()):
		return
	_holds.clear()
	var stage := gs.progress.stage()
	var parts := script(gs.progress, Almanac.days_until_shower(), Calendar.day)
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
	if parts["beat_dalla"]:
		gs.progress.flag(Progress.BEAT_DALLA)
	if not await _quiet(tree, alive):
		return
	EventBus.tally_read.emit(stage, parts["beat_dalla"])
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
		budget += line.display_text().length() / Settings.typing(CrewLog.CHARS_PER_SECOND) + line.read_time()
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
	return line.display_text(vars).length() / Settings.typing(CrewLog.CHARS_PER_SECOND) + line.read_time(vars) * Settings.crew_stay()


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
