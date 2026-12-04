extends Node
class_name OddReturn

## Day 3 of the prologue: Sweep's unknown signal, and (only when it is set to come) the
## storm. One in Main, in GROUP.
##
## - The unknown signal is the big derelict past Rook (BigDerelict). It comes up on DAY_3 once
##   the pilot has undocked and set out toward Rook (heading_out): it is heard, pinned and its
##   breach open with no core cold start (BigDerelict.heard_on, Progress.SIGNAL_FOUND), the
##   Foreman sends the pilot (CrewLines.SIGNAL), and the tracker is put on it
##   (track_odd_return), once a day. Coming back out of the derelict on DAY_3 ends the day's
##   job (Progress.end_day_3): the next rest plays roll call and moves on to DAY_4.
##
## The storm no longer comes on day 3 (it moves later in the story). Everything below runs
## only while it is set to come (storm_on: Progress.STORM_ARMED, which only the dev panel's
## STORY: DAY 3 + STORM warp marks for now):
## - The flight out: the shower comes early, over the crew channel, at fractions of the way
##   from SRV-7 to the derelict (CrewLines.SHOWER_BUILDUP, way_out).
## - Inside the derelict (InteriorHost): the crew channel weakens with depth
##   (RobotRadio.crew_signal = signal_at(Interior.depth())), down to NO CARRIER at the
##   console, and the storm turns deadly in the crew's lines (CrewLines.STORM), one at a
##   time, each once the pilot is that deep. Back outside before the wake, it clears.
## - The wake (storm_hits): the pilot wakes the robot at the console (DerelictTerminal's
##   WAKE UNIT). That is the moment the storm hits: Progress.STORM_HIT is marked, the crew
##   channel is cut for good (RobotRadio.cut_crew), the crew fleet is gone (CrewFleet), the
##   robot is awake and says so (RobotRadio.wake_guide, MSG_WAKE; its first_wake at SRV-7
##   is marked seen, RobotRadio.mark_storm_seen), and EventBus.storm_hit fires. The stage
##   stays DAY_3: leaving the derelict is the aftermath's (StormAftermath).
##
## Crew talk here obeys CrewChatter.enabled (the playtest driver runs without it unless a
## scenario asks). Nothing here rolls anything: no RNG at all.

const GROUP := &"odd_return"
## What the robot says waking in the derelict.
const MSG_WAKE := preload("res://entities/Robot/radio/messages/derelict_wake.tres")
## The tracker on the derelict: its label and arrival radius (px).
const TRACK_LABEL := "UNKNOWN SIGNAL"
const TRACK_ARRIVAL := 400.0
## How much nearer Rook than SRV-7 is the pilot has to be to have set out toward it (px).
const HEADING_OUT := 700.0
## How thick the shower is (MeteorShower.level) where it first shows, and at the derelict:
## only glimpses, one every several seconds up to one every two or so.
const GLIMPSE := Vector2(0.02, 0.07)
## The fewest seconds between two storm lines inside (each also waits for the one before
## it to finish).
const STORM_GAP := 2.5
## The crew channel at the console's depth: just under CrewChannel.NO_CARRIER_BELOW.
const SIGNAL_AT_CONSOLE := 0.03

## How many SHOWER_BUILDUP and STORM lines have been said this day.
var buildup_said := 0
## Glimpses of the shower near the derelict, from the first build-up line until the storm
## (MeteorShower.start_building): what the crew are looking at.
var shower: MeteorShower = null
var storm_said := 0
## The deepest the pilot has been inside, this day (Interior.depth).
var deepest := 0.0
var _since_storm_line := INF
var _tracked := false
var _was_inside := false
## The pilot flew out through the breach (Interior.left_through_breach) since boarding: only
## that is coming back out. A load, a warp or a tow taken aboard leaves the derelict too
## (InteriorHost.leave), but is no exit.
var _through_breach := false


static func find(tree: SceneTree) -> OddReturn:
	return tree.get_first_node_in_group(GROUP) as OddReturn


func _ready() -> void:
	add_to_group(GROUP)
	EventBus.prologue_stage_changed.connect(func(_s: int) -> void: restart())
	EventBus.planets_restored.connect(restart)
	EventBus.ship_respawned.connect(restart)
	_listen_host.call_deferred()


## Hear each boarding, to tell a real exit through the breach from any other way out.
func _listen_host() -> void:
	var host := _host() if is_inside_tree() else null
	if host and not host.boarded.is_connected(_on_boarded):
		host.boarded.connect(_on_boarded)


func _on_boarded(interior: Interior) -> void:
	_through_breach = false
	if interior and not interior.left_through_breach.is_connected(_on_left_through_breach):
		interior.left_through_breach.connect(_on_left_through_breach)


func _on_left_through_breach() -> void:
	_through_breach = true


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
	_through_breach = false
	var gs := _gs()
	RobotRadio.crew_signal = 0.0 if gs and gs.progress.flagged(Progress.STORM_HIT) else 1.0


## Whether day 3's story is running: DAY_3 and the storm not yet hit.
static func running_on(progress: Progress) -> bool:
	return progress.stage() == Progress.Stage.DAY_3 and not progress.flagged(Progress.STORM_HIT)


## Whether the storm's story runs (the shower building, the STORM lines, the channel fading
## inside, the wake): day 3's story with the storm set to come (Progress.STORM_ARMED). Plain
## DAY_3 has none of it.
static func storm_on(progress: Progress) -> bool:
	return running_on(progress) and progress.flagged(Progress.STORM_ARMED)


## Whether waking the robot at the derelict's console is still to come (DerelictTerminal
## offers WAKE UNIT): only with the storm on (storm_on).
static func wake_pending(progress: Progress) -> bool:
	return storm_on(progress)


## The crew channel's signal at `depth` inside the derelict (0 at the breach, 1 at the
## console): clear at the breach, down to SIGNAL_AT_CONSOLE (NO CARRIER) at the console.
static func signal_at(depth: float) -> float:
	return lerpf(1.0, SIGNAL_AT_CONSOLE, clampf(depth, 0.0, 1.0))


## How far along the way from SRV-7 (`home`) to the derelict (`to`) a ship at `at` is: 0 at
## SRV-7 or further off, 1 at the derelict.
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
	var storm := storm_on(gs.progress)
	var host := _host()
	var inside := host != null and host.is_inside() and host.interior != null
	if is_instance_valid(shower):
		shower.visible = not inside  # the sky is outside; the hull is all there is in here
	if inside:
		_was_inside = true
		if storm:
			inside_tick(host.interior.depth())
	elif _was_inside:
		# Back out (before the wake, with the storm on): the channel clears, and, out through
		# the breach, day 3's job is done
		_was_inside = false
		RobotRadio.crew_signal = 1.0
		if _through_breach:
			_through_breach = false
			came_out()
	if not inside:
		_outbound(storm)


## The pilot came back out of the derelict on DAY_3: the day's job is done
## (Progress.end_day_3). Returns whether this is what ended it.
func came_out() -> bool:
	var gs := _gs()
	return gs != null and gs.progress.end_day_3()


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


## Out in the world: the tracker on the derelict once the pilot is up, and with the storm on
## (`storm`), the shower's build-up as the pilot gets further out.
func _outbound(storm: bool) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	var d := BigDerelict.find(get_tree())
	if ship == null or d == null or not _pilot_flying():
		return
	var home := get_tree().get_first_node_in_group("space_stations") as Node2D
	if home == null:
		return
	if not _gs().progress.flagged(Progress.SIGNAL_FOUND):
		var rook := home.get("parent_planet") as Node2D
		if not heading_out(ship.global_position, home.global_position, rook.global_position if rook else d.global_position):
			return
		find_signal()
	if not _tracked:
		track_odd_return()
	if not storm:
		return
	var reached := way_out(ship.global_position, home.global_position, d.global_position)
	if buildup_said < due(CrewLines.SHOWER_BUILDUP, reached) and _chatter_on() \
			and not RobotRadio.crew_channel.is_active():
		var line: Array = CrewLines.SHOWER_BUILDUP[buildup_said]
		buildup_said += 1
		RobotRadio.crew(line[1], line[2])
	_build_shower(ship, reached)


## The sky the crew are talking about: from where the first build-up line is due, close in on
## the derelict, the odd meteor crosses the view; none any further off.
func _build_shower(ship: Node2D, reached: float) -> void:
	var first: float = CrewLines.SHOWER_BUILDUP[0][0]
	if reached < first:
		if is_instance_valid(shower):
			shower.level = 0.0
		return
	var lvl := remap(clampf(reached, first, 1.0), first, 1.0, GLIMPSE.x, GLIMPSE.y)
	if not is_instance_valid(shower):
		shower = MeteorShower.start_building(ship.get_parent() if ship.get_parent() else self, lvl)
	shower.level = lvl


## The building shower goes (the storm brings its own, StormAftermath; a new day has none).
func _end_shower() -> void:
	if is_instance_valid(shower):
		shower.queue_free()
	shower = null


## Whether a ship at `at` has set out from SRV-7 (`home`) toward Rook (`rook`).
static func heading_out(at: Vector2, home: Vector2, rook: Vector2) -> bool:
	return at.distance_to(rook) <= home.distance_to(rook) - HEADING_OUT


## The unknown signal comes up: pinned, its breach open, and the Foreman sends the pilot.
func find_signal() -> void:
	var gs := _gs()
	if gs == null or not gs.progress.flag(Progress.SIGNAL_FOUND):
		return
	get_tree().call_group("big_derelicts", "restore_heard")
	if _chatter_on():
		for line in CrewLines.SIGNAL:
			RobotRadio.crew(line[0], line[1])


## The tracker on the derelict (the unknown signal), if there is one. Returns whether it did.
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
	RobotRadio.mark_storm_seen()  # it never wakes at SRV-7's core now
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
