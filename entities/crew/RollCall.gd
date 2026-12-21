extends RefCounted
class_name RollCall

const RECALL_WAIT := 5.0
const READ_PACE := 0.65
const CHECK_IN_PACE := 0.4
const TALLY_PACE := 0.4
const QUIET_SLACK := 6.0

const DALLA_DAY_1 := {"floor": 7, "scale": 1.2, "add": 1}
const DALLA_DAY: Array[int] = [4, 6, 5, 7]
const DALLA_CHASE := {"min_gap": 1, "share": 0.04}
const OLLO_DAY: Array[int] = [12, 15, 12, 18]
const OLLO_LEAD := {"min_gap": 3, "share": 0.05}

const EMPTY := [
	["DALLA", ""],
	["KIT", ""],
	["OLLO", ""],
	["FOREMAN", ""],
	["", CrewChannel.NO_CARRIER],
]
const MSG_EMPTY := preload("res://entities/Robot/radio/messages/empty_roll_call.tres")
const ROBOT_SLACK := 4.0

static var _holds := {}


static func plays_on(stage: int) -> bool:
	return stage != Progress.Stage.POST_STORM


static func hold(reason: StringName) -> void:
	_holds[reason] = true


static func release(reason: StringName) -> void:
	_holds.erase(reason)


static func is_held() -> bool:
	return not _holds.is_empty()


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


static func beat_dalla(rows: Array) -> bool:
	return rows.size() > 1 and rows[1][0] == CrewLines.PILOT


static func tally_text(rows: Array) -> String:
	var parts := PackedStringArray()
	for row in rows:
		parts.append("%s %d" % [Loc.t(CrewLines.TALLY_NAMES.get(row[0], str(row[0]).capitalize())), row[1]])
	return ". ".join(parts) + "."


static func verdict(progress: Progress, ahead: bool) -> String:
	var blocks := progress.blocks_today()
	if progress.stage() == Progress.Stage.DAY_1:
		return "day1_last" if blocks > 0 else "day1_none"
	if progress.on_tallow_job() and progress.outcome_met():
		return "tallow_done"
	if progress.stage() in [Progress.Stage.HEADING, Progress.Stage.REMIND] and progress.flagged(Progress.SIGNAL_FOUND):
		return "stone_out" if progress.count(Progress.ARTIFACT_OUT) > 0 else "signal_waiting"
	if ahead:
		return "second"
	return "short" if blocks > 0 else "none"


static func forecast(days: int) -> Array:
	if days <= 0:
		return []
	return [CrewLines.FORECAST_NEAR if days == 1 else CrewLines.FORECAST]


static func carrier_due(tomorrow: int, progress: Progress) -> Array:
	if not MossCarrier.in_on(tomorrow, progress):
		return []
	return (CrewLines.CARRIER_DUE_FIRST if MossCarrier.visit(tomorrow) == 0 else CrewLines.CARRIER_DUE).duplicate()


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


static func sequence(parts: Dictionary) -> Array:
	var out := []
	for key in ["open", "check_ins", "tally", "verdict", "carrier", "forecast"]:
		out.append_array(parts.get(key, []))
	return out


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


static func plays_empty(progress: Progress) -> bool:
	return progress.stage() == Progress.Stage.POST_STORM and progress.flagged(Progress.STORM_HIT) \
		and not progress.flagged(Progress.EMPTY_ROLL_CALL)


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


static func _quiet(tree: SceneTree, alive: Callable) -> bool:
	var channel := RobotRadio.crew_channel
	var budget := QUIET_SLACK
	if channel.is_active():
		budget += _air_time(channel.current_line(), channel.current_vars())
		for p in channel.pending():
			budget += _air_time(p["line"], p["vars"])
	return await _wait(tree, alive, func() -> bool: return not channel.is_active(), budget)


static func _air_time(line: RadioLine, vars: Dictionary) -> float:
	return line.display_text(vars).length() / Settings.typing(CrewLog.CHARS_PER_SECOND) + line.read_time(vars) * Settings.crew_stay()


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
