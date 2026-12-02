extends Node
class_name OddReturn

## Day 3 of the prologue: Sweep's odd return, and the storm. One in Main, in GROUP.
##
## - The odd return is the big derelict past Rook (BigDerelict): on DAY_3 it is heard,
##   pinned and its breach open with no core cold start (BigDerelict.heard_on). The
##   morning's Foreman line sends the pilot (CrewLines.MORNING), a SHIP prompt points the
##   way (CrewLines.MORNING_SHIP) and stays up until the pilot is within PROMPT_DONE_DISTANCE
##   of the derelict or aboard (prompt_tick), and once the pilot is up the tracker is put on
##   the derelict (track_odd_return), once a day.
## - The flight out: the shower comes early, over the crew channel, at fractions of the way
##   from SR-7 to the derelict (CrewLines.SHOWER_BUILDUP, way_out).
## - Inside the derelict (InteriorHost): the crew channel weakens with depth
##   (RobotRadio.crew_signal = signal_at(Interior.depth())), down to NO CARRIER at the
##   console, and the storm turns deadly in the crew's lines (CrewLines.STORM), one at a
##   time, each once the pilot is that deep. Back outside before the wake, it clears.
## - The wake (storm_hits): the pilot wakes the robot at the console (DerelictTerminal's
##   WAKE UNIT). That is the moment the storm hits: Progress.STORM_HIT is marked, the crew
##   channel is cut for good (RobotRadio.cut_crew), the crew fleet is gone (CrewFleet), the
##   robot is awake and says so (RobotRadio.wake_guide, MSG_WAKE; its first_wake at SR-7
##   is marked seen, RobotRadio.mark_storm_seen), and EventBus.storm_hit fires. The stage
##   stays DAY_3: leaving the derelict is the aftermath's (StormAftermath).
##
## Crew talk here obeys CrewChatter.enabled (the playtest driver runs without it unless a
## scenario asks). Nothing here rolls anything: no RNG at all.

const GROUP := &"odd_return"
## What the robot says waking in the derelict.
const MSG_WAKE := preload("res://entities/Robot/radio/messages/derelict_wake.tres")
## The tracker on the derelict: its label and arrival radius (px).
const TRACK_LABEL := "ODD RETURN"
const TRACK_ARRIVAL := 400.0
## How near the derelict's centre (px) the pilot has got when the morning's SHIP prompt
## ("ODD RETURN MARKED") has done its job and comes down. The hull runs about 620 px either
## side of the centre.
const PROMPT_DONE_DISTANCE := 1200.0
## The fewest seconds between two storm lines inside (each also waits for the one before
## it to finish).
const STORM_GAP := 2.5
## The crew channel at the console's depth: just under CrewChannel.NO_CARRIER_BELOW.
const SIGNAL_AT_CONSOLE := 0.03

## How many SHOWER_BUILDUP and STORM lines have been said this day.
var buildup_said := 0
## The shower building over the flight out, from the first build-up line until the storm
## (MeteorShower.start_building): what the crew are looking at.
var shower: MeteorShower = null
var storm_said := 0
## The deepest the pilot has been inside, this day (Interior.depth).
var deepest := 0.0
var _since_storm_line := INF
var _tracked := false
var _was_inside := false


static func find(tree: SceneTree) -> OddReturn:
	return tree.get_first_node_in_group(GROUP) as OddReturn


func _ready() -> void:
	add_to_group(GROUP)
	EventBus.prologue_stage_changed.connect(func(_s: int) -> void: restart())
	EventBus.planets_restored.connect(restart)


## The day starts over (a new game, a load, a warp, the stage moving on): nothing said yet,
## the tracker owed, and the channel as clear as the story leaves it.
func restart() -> void:
	_end_shower()
	buildup_said = 0
	storm_said = 0
	deepest = 0.0
	_since_storm_line = INF
	_tracked = false
	_was_inside = false
	var gs := _gs()
	RobotRadio.crew_signal = 0.0 if gs and gs.progress.flagged(Progress.STORM_HIT) else 1.0
	RobotRadio.clear_prompt(CrewLines.MORNING_SHIP_ID)


## Whether day 3's story is running: DAY_3 and the storm not yet hit.
static func running_on(progress: Progress) -> bool:
	return progress.stage() == Progress.Stage.DAY_3 and not progress.flagged(Progress.STORM_HIT)


## Whether waking the robot at the derelict's console is still to come (DerelictTerminal
## offers WAKE UNIT): the same as running_on.
static func wake_pending(progress: Progress) -> bool:
	return running_on(progress)


## The crew channel's signal at `depth` inside the derelict (0 at the breach, 1 at the
## console): clear at the breach, down to SIGNAL_AT_CONSOLE (NO CARRIER) at the console.
static func signal_at(depth: float) -> float:
	return lerpf(1.0, SIGNAL_AT_CONSOLE, clampf(depth, 0.0, 1.0))


## How far along the way from SR-7 (`home`) to the derelict (`to`) a ship at `at` is: 0 at
## SR-7 or further off, 1 at the derelict.
static func way_out(at: Vector2, home: Vector2, to: Vector2) -> float:
	var span := home.distance_to(to)
	if span <= 0.0:
		return 1.0
	return clampf(1.0 - at.distance_to(to) / span, 0.0, 1.0)


## How many of `lines` ([threshold, callsign, text]) are due at `reached`.
static func due(lines: Array, reached: float) -> int:
	var n := 0
	for line in lines:
		if reached >= float(line[0]):
			n += 1
	return n


func _process(delta: float) -> void:
	_since_storm_line += delta
	var gs := _gs()
	if gs == null or not running_on(gs.progress):
		return
	var host := _host()
	var inside := host != null and host.is_inside() and host.interior != null
	if is_instance_valid(shower):
		shower.visible = not inside  # the sky is outside; the hull is all there is in here
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	var d := BigDerelict.find(get_tree())
	prompt_tick(inside, ship.global_position if ship else Vector2.INF, d.global_position if d else Vector2.INF)
	if inside:
		_was_inside = true
		inside_tick(host.interior.depth())
	elif _was_inside:
		# Back out before the wake: the channel clears
		_was_inside = false
		RobotRadio.crew_signal = 1.0
	if not inside:
		_outbound()


## The morning's SHIP prompt pointing the way comes down once the pilot is aboard
## (`inside`) or within PROMPT_DONE_DISTANCE of the derelict (pilot at `at`, derelict at
## `derelict`). Returns whether the pilot is there.
static func prompt_tick(inside: bool, at: Vector2, derelict: Vector2) -> bool:
	var there := inside
	if not there and at.is_finite() and derelict.is_finite():
		there = at.distance_to(derelict) <= PROMPT_DONE_DISTANCE
	if there:
		RobotRadio.clear_prompt(CrewLines.MORNING_SHIP_ID)
	return there


## One frame inside the derelict at `depth`: the channel fades with it, and the next storm
## line due plays once the last is done.
func inside_tick(depth: float) -> void:
	deepest = maxf(deepest, depth)
	RobotRadio.crew_signal = signal_at(depth)
	if storm_said >= due(CrewLines.STORM, deepest) or not _chatter_on():
		return
	if RobotRadio.crew_channel.is_active() or _since_storm_line < STORM_GAP:
		return
	var line: Array = CrewLines.STORM[storm_said]
	storm_said += 1
	_since_storm_line = 0.0
	RobotRadio.crew(line[1], line[2])


## Out in the world: the tracker on the derelict once the pilot is up, and the shower's
## build-up as the pilot gets further out.
func _outbound() -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	var d := BigDerelict.find(get_tree())
	if ship == null or d == null or not _pilot_flying():
		return
	if not _tracked:
		track_odd_return()
	var home := get_tree().get_first_node_in_group("space_stations") as Node2D
	if home == null:
		return
	var reached := way_out(ship.global_position, home.global_position, d.global_position)
	if buildup_said < due(CrewLines.SHOWER_BUILDUP, reached) and _chatter_on() \
			and not RobotRadio.crew_channel.is_active():
		var line: Array = CrewLines.SHOWER_BUILDUP[buildup_said]
		buildup_said += 1
		RobotRadio.crew(line[1], line[2])
	_build_shower(ship, reached)


## The sky the crew are talking about: from where the first build-up line is due, a shower
## starts round the ship and thickens the further out the pilot gets.
func _build_shower(ship: Node2D, reached: float) -> void:
	var first: float = CrewLines.SHOWER_BUILDUP[0][0]
	if reached < first:
		return
	var lvl := remap(clampf(reached, first, 1.0), first, 1.0, 0.35, 1.0)
	if not is_instance_valid(shower):
		shower = MeteorShower.start_building(ship.get_parent() if ship.get_parent() else self, lvl)
	shower.level = maxf(shower.level, lvl)


## The building shower goes (the storm brings its own, StormAftermath; a new day has none).
func _end_shower() -> void:
	if is_instance_valid(shower):
		shower.queue_free()
	shower = null


## The tracker on the derelict (the odd return), if there is one. Returns whether it did.
func track_odd_return() -> bool:
	var d := BigDerelict.find(get_tree())
	if d == null:
		return false
	_tracked = true
	NavSystem.track(NodeTrackingTarget.new(d, TRACK_LABEL, TRACK_ARRIVAL))
	return true


## The pilot wakes the robot at the derelict's console (DerelictTerminal): the storm hits.
## Marks Progress.STORM_HIT, cuts the crew channel for good, clears the crew fleet and the
## day's chatter, takes the tracker off the derelict, wakes the robot with its derelict
## lines, and fires EventBus.storm_hit. Only on DAY_3 before the storm; returns whether
## this call is what hit it.
func storm_hits() -> bool:
	var gs := _gs()
	if gs == null or not wake_pending(gs.progress):
		return false
	gs.progress.flag(Progress.STORM_HIT)
	_end_shower()
	RobotRadio.clear_prompt(CrewLines.MORNING_SHIP_ID)
	RobotRadio.cut_crew()
	var fleet := CrewFleet.find(get_tree())
	if fleet:
		fleet.clear()
	var chatter := CrewChatter.find(get_tree())
	if chatter:
		chatter.morning_owed = -1
	var target := NavSystem.get_target()
	if target is NodeTrackingTarget and (target as NodeTrackingTarget).node is BigDerelict:
		NavSystem.clear()
	RobotRadio.mark_storm_seen()  # it never wakes at SR-7's core now
	RobotRadio.wake_guide(MSG_WAKE)
	EventBus.storm_hit.emit()
	return true


## The pilot is out flying (not docked, the game running, not resting).
func _pilot_flying() -> bool:
	if get_tree().paused or Rest.is_resting():
		return false
	var main := get_tree().get_first_node_in_group("main")
	if main == null or main.get("current_game_state") != 1:
		return false
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return ship != null and ship.state_machine != null and ship.state_machine.current_state is FlyingState


func _chatter_on() -> bool:
	var chatter := CrewChatter.find(get_tree())
	return chatter == null or chatter.enabled()


func _host() -> InteriorHost:
	return get_tree().get_first_node_in_group(InteriorHost.GROUP) as InteriorHost


func _gs() -> GameState:
	return get_tree().get_first_node_in_group("game_state") as GameState if is_inside_tree() else null
