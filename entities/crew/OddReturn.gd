extends Node
class_name OddReturn

## The prologue's TALLOW job (Progress.on_tallow_job): Sweep's unknown signal, and (only when it is set to come) the
## storm. One in Main, in GROUP.
##
## - The unknown signal is the big derelict just short of Veld (BigDerelict). It comes up on the day the
##   story gives the heading (Mornings: Progress.Stage.HEADING), with the morning's lines
##   (CrewChatter.play_morning), or as the pilot undocks if no morning is owed (a load); a
##   save that already has it up keeps it. Until then nothing is heard, nobody mentions it, and
##   Dalla flies her own runs (CrewShip.shift). Once up it is heard with no core cold start
##   (BigDerelict.heard_on, Progress.SIGNAL_FOUND), the
##   Foreman sends the pilot and Dalla tells them to open the map and set a waypoint on it
##   (CrewLines.SIGNAL). The tracker is NOT set for them: the pilot does it on the chart
##   (SystemMap), and once a waypoint lands on the signal (on_signal) Progress.SIGNAL_PINNED is
##   marked and Dalla says so (CrewLines.SIGNAL_PINNED). Until then she reminds them now and
##   then (CrewLines.SIGNAL_REMIND, REMIND_AFTER). A resumed day with it pinned puts the
##   tracker back on the derelict (track_odd_return), once a day.
## - Dalla (her route is a flank until the stone is out of the Tallow, CrewDays) waits on her pad until the waypoint is set,
##   then flies at the pilot's side, the pilot leading (CrewShip.flank_to). Near the breach,
##   and all the while the pilot is aboard, she holds outside it (hold_spot, from
##   BigDerelict.breach_position: CrewShip.hold_at). Once the pilot is headed home (the day's
##   job done, or the artifact container out of the Tallow: Progress.ARTIFACT_OUT) she flanks
##   them back to SRV-7 and docks. Stopping at the broken ring, either way, has her wait beside it
##   (ring_spot) until they move on. Each frame decides what she does from where things stand (dalla_task), so a load,
##   a death or a rest picks it up again from her berth.
## - Aboard (no storm), her radio is clear except near the artifact container (ArtifactJam:
##   scrambled, then NO CARRIER right beside it and while it is on the nose). She chats now and
##   then by time aboard (CrewLines.DALLA_ABOARD, aboard_tick: the world outside is frozen, this
##   node isn't), reacts to the left door opening (left_door_opened: the interior calls it), and
##   to the pilot coming back out through the breach, with the container (DALLA_QUIET, "you
##   went quiet in there") or without (DALLA_BACK_OUT). Out of the Tallow the channel clears.
## - Coming up on it the first time (arrive_tick: its approach shot starting,
##   DerelictApproach marking Progress.SEEN_DERELICTS, or near the breach before it was ever
##   boarded), Dalla says what it is (CrewLines.DALLA_ARRIVED), or, to a pilot who had found it
##   before the signal came up (Progress.TALLOW_EARLY), that she sees where they have been going
##   (DALLA_KNEW, once a save). Near it or aboard, idle crew
##   talk keeps off the channel (holds_channel, CrewChatter.idle_open), so hers is the first word.
## - All of hers out there needs her out there (with_dalla): the signal's day and a waypoint on it.
##   The TALLOW is open to anyone from day 1 (BigDerelict), and a pilot who goes alone hears none
##   of it; only the channel cutting by the container (ArtifactJam) is the same.
## - The ping: the holds can't be got through without one, so a pilot who never has (PINGED_KEY)
##   gets one nudge from Dalla over the radio at the breach or aboard, alone or not (nudge_tick).
## - The job ends when the gate stone (chunk STONE_1) is fitted back into the Veld Gate
##   (GateHole.seat: Progress.finish_tallow), not on coming out: the mornings after are open
##   shifts. A day that starts with it out but not fitted (STONE_OUT) has Dalla back on her own
##   runs, and nobody sends the pilot anywhere.
##
## The storm has no place in the story yet. Everything below runs
## only while it is set to come (storm_on: Progress.STORM_ARMED, which only the dev panel's
## STORY: HEADING + STORM warp marks for now):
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
##   stays as it was: leaving the derelict is the aftermath's (StormAftermath).
##
## Crew talk here obeys CrewChatter.enabled (the playtest driver runs without it unless a
## scenario asks). Nothing here rolls anything: no RNG at all.

const GROUP := &"odd_return"
## What the robot says waking in the derelict.
const MSG_WAKE := preload("res://entities/Robot/radio/messages/derelict_wake.tres")
## The tracker on the derelict: its label and arrival radius (px).
const TRACK_LABEL := "UNKNOWN SIGNAL"
const TRACK_ARRIVAL := 400.0
## How thick the shower is (MeteorShower.level) where it first shows, and at the derelict:
## only glimpses, one every several seconds up to one every two or so.
const GLIMPSE := Vector2(0.02, 0.07)
## The fewest seconds between two storm lines inside (each also waits for the one before
## it to finish).
const STORM_GAP := 2.5
## The crew channel at the console's depth: just under CrewChannel.NO_CARRIER_BELOW.
const SIGNAL_AT_CONSOLE := 0.03
## A waypoint within this of the derelict (px) is on the signal: a `???` waypoint on its search
## area is set at the area's middle, up to MinimapTarget.SEARCH_RADIUS (2250) off.
const PIN_REACH := 2400.0
## Seconds out flying with the signal up and no waypoint on it before Dalla or the Foreman
## reminds the pilot (once per line of CrewLines.SIGNAL_REMIND).
const REMIND_AFTER := 45.0
## Dalla holds station when the pilot is this near the breach (px), and goes on flanking once
## they are HOLD_LEAVE off again.
const HOLD_RANGE := 900.0
const HOLD_LEAVE := 1500.0
## Her hold spot: out from the breach's mouth, and aside, clear of the way in and out (px).
const HOLD_OUT := 260.0
const HOLD_ASIDE := 170.0
## Dalla waits by the ring for a pilot this near its middle (px) and slower than RING_STOPPED
## (px/s), until they are RING_LEAVE off. Her spot is RING_OUT from its middle, clear of the
## stones drifting round it.
const RING_RANGE := 600.0
const RING_STOPPED := 120.0
const RING_LEAVE := 1000.0
const RING_OUT := 520.0
## Taking the pilot home, she peels off for her berth once they are this near SRV-7 (px).
const HOME_REACH := 1400.0
## Aboard: seconds before her first line, and between lines.
const ABOARD_FIRST := 15.0
const ABOARD_GAP := 40.0
## Idle crew talk keeps off the channel with the pilot this near the derelict (px from its
## middle, holds_channel): well before the approach shot (DerelictApproach.START_GAP off the hull).
const QUIET_RANGE := 4500.0

## The show-once flags (RobotRadio.has_seen): the pilot has pinged, ever; Dalla has told them how
## to (CrewLines.PING_NUDGE); she has named the TALLOW (DALLA_ARRIVED) or said she sees where they
## have been going (DALLA_KNEW); heard the left hold's door (DALLA_LEFT_DOOR); caught the stone on
## her board (DALLA_STONE); and greeted them coming out with it (DALLA_QUIET).
const PINGED_KEY := &"pilot_pinged"
const NUDGE_KEY := &"crew_ping_nudge"
const ARRIVED_KEY := &"crew_tallow_arrived"
const KNEW_KEY := &"crew_tallow_knew"
const DOOR_KEY := &"crew_tallow_door"
const STONE_KEY := &"crew_tallow_stone"
const QUIET_KEY := &"crew_tallow_quiet"

## What Dalla does on the job (dalla_task).
enum DallaTask { BERTH, FLANK_OUT, HOLD, FLANK_HOME }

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
## SIGNAL_REMIND lines said, and the seconds to the next.
var reminders_said := 0
var _remind_in := REMIND_AFTER
## DALLA_ABOARD lines said on this boarding, and seconds aboard.
var aboard_said := 0
var _aboard_time := 0.0
## Whether the TALLOW was already seen (Progress.SEEN_DERELICTS) last frame: -1 not yet looked,
## so a load that finds it seen isn't the first sight.
var _seen_was := -1
## Dalla is waiting by the ring (RING_RANGE).
var _at_ring := false
## Dalla has brought the pilot home this day: she stays on her pad.
var _escorted_home := false


static func find(tree: SceneTree) -> OddReturn:
	return tree.get_first_node_in_group(GROUP) as OddReturn


func _ready() -> void:
	add_to_group(GROUP)
	EventBus.prologue_stage_changed.connect(func(_s: int) -> void: restart())
	EventBus.day_started.connect(func(_d: int) -> void: restart())
	EventBus.planets_restored.connect(restart)
	EventBus.ship_respawned.connect(restart)
	_listen_host.call_deferred()
	NavSystem.player_tracker.target_changed.connect(_on_target_changed)
	EventBus.sonar_pulsed.connect(func(_at: Vector2) -> void: RobotRadio.mark_seen(PINGED_KEY))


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


## The day starts over (a new day, a new game, a load, a warp, the stage moving on): nothing said yet,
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
	reminders_said = 0
	_remind_in = REMIND_AFTER
	aboard_said = 0
	_aboard_time = 0.0
	_seen_was = -1
	_escorted_home = false
	_at_ring = false
	var gs := GameState.of(self)
	RobotRadio.crew_signal = 0.0 if gs and gs.progress.flagged(Progress.STORM_HIT) else 1.0


## Whether the job's story is running: a TALLOW day and the storm not yet hit.
static func running_on(progress: Progress) -> bool:
	return progress.on_tallow_job() and not progress.flagged(Progress.STORM_HIT)


## Whether Dalla is out there with the pilot: the plain job's day, a waypoint on the signal, and
## not back on her pad from taking them home.
func with_dalla() -> bool:
	var gs := GameState.of(self)
	return gs != null and running_on(gs.progress) and not storm_on(gs.progress) \
		and gs.progress.stage() != Progress.Stage.STONE_OUT \
		and gs.progress.flagged(Progress.SIGNAL_PINNED) and not _escorted_home


## Whether the storm's story runs (the shower building, the STORM lines, the channel fading
## inside, the wake): the job's story with the storm set to come (Progress.STORM_ARMED). A
## plain TALLOW day has none of it.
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
	var gs := GameState.of(self)
	if gs == null or not gs.progress.in_prologue() or gs.progress.flagged(Progress.STORM_HIT):
		return
	var job := running_on(gs.progress)
	var storm := storm_on(gs.progress)
	var host := _host()
	var inside := host != null and host.is_inside() and host.interior != null
	if is_instance_valid(shower):
		shower.visible = not inside  # the sky is outside; the hull is all there is in here
	if inside:
		_was_inside = true
		if storm:
			inside_tick(host.interior.depth())
		else:
			aboard_tick(delta, host.interior.ship)
	elif _was_inside:
		# Back out: the channel clears, and, out through the breach, Dalla says so
		_was_inside = false
		RobotRadio.crew_signal = 1.0
		if _through_breach:
			_through_breach = false
			if not storm:
				_say_came_out()
	if job and not inside:
		_outbound(storm)
		if not storm:
			_remind(delta)
			var ship := _pilot()
			var d := BigDerelict.find(get_tree())
			if ship and d and _pilot_flying():
				arrive_tick(ship.global_position, d)
	if not storm:
		_tick_nudge(inside)
		if job:
			_direct_dalla(inside)


## One frame aboard with no storm (`delta` s, `ship` the pilot's): the crew's radio by how near
## the artifact container is (ArtifactJam), and, with Dalla holding outside (with_dalla), her next
## unseen line once it is due by time aboard.
func aboard_tick(delta: float, ship: Node2D) -> void:
	RobotRadio.crew_signal = ArtifactJam.signal_for(ship)
	if not with_dalla():
		return
	_aboard_time += delta
	stone_tick()
	if not CrewLines.has_unseen("dalla_aboard", CrewLines.DALLA_ABOARD) or not _chatter_on():
		return
	if _aboard_time < ABOARD_FIRST + aboard_said * ABOARD_GAP or RobotRadio.crew_channel.is_active():
		return
	var line: Variant = CrewLines.take_unseen("dalla_aboard", CrewLines.DALLA_ABOARD)
	if line == null:
		return
	aboard_said += 1
	RobotRadio.crew(line[0], line[1])


## One frame out flying on a plain TALLOW day, the pilot at `at`: the first sight of derelict `d`
## (its approach shot just starting: Progress.SEEN_DERELICTS newly marked, or the pilot near
## the breach) has Dalla, if she is there (with_dalla), say what it is, once a save, and never once
## it has been boarded or the pilot is headed home. A pilot who had found it before the signal
## came up gets DALLA_KNEW instead, once a save, boarded or not. Returns whether she spoke.
func arrive_tick(at: Vector2, d: BigDerelict) -> bool:
	var gs := GameState.of(self)
	if not gs.progress.flagged(Progress.SIGNAL_FOUND):
		return false  # no signal yet: just a dead hull, as on any other day
	var seen := gs.progress.holds(Progress.SEEN_DERELICTS, d.key)
	var first_sight := _seen_was == 0 and seen
	_seen_was = int(seen)
	var knew := gs.progress.flagged(Progress.TALLOW_EARLY)
	if _homeward(d) or not with_dalla():
		return false
	if RobotRadio.has_seen(KNEW_KEY) if knew else (RobotRadio.has_seen(ARRIVED_KEY) or d.is_boarded()):
		return false
	if not first_sight and at.distance_to(d.breach_position()) > HOLD_RANGE:
		return false
	RobotRadio.mark_seen(KNEW_KEY if knew else ARRIVED_KEY)
	if _chatter_on():
		for line in CrewLines.DALLA_KNEW if knew else CrewLines.DALLA_ARRIVED:
			RobotRadio.crew(line[0], line[1])
	return true


## The nudge, when it is due: the pilot flying near the breach (the approach shot over) or aboard.
func _tick_nudge(inside: bool) -> void:
	if RobotRadio.has_seen(PINGED_KEY) or RobotRadio.has_seen(NUDGE_KEY):
		return
	if not inside:
		var ship := _pilot()
		var d := BigDerelict.find(get_tree())
		if ship == null or d == null or not _pilot_flying() or ship.has_node("DerelictApproach") \
				or ship.global_position.distance_to(d.breach_position()) > HOLD_RANGE:
			return
	nudge_tick()


## Dalla tells a pilot at the TALLOW who has never pinged how to (CrewLines.PING_NUDGE), once a
## save, when the channel is free and carries. Returns whether she said it.
func nudge_tick() -> bool:
	if RobotRadio.has_seen(PINGED_KEY) or RobotRadio.has_seen(NUDGE_KEY) or not _chatter_on():
		return false
	if RobotRadio.crew_channel.is_active() or RobotRadio.crew_signal < 1.0:
		return false
	RobotRadio.mark_seen(NUDGE_KEY)
	for line in CrewLines.PING_NUDGE:
		RobotRadio.crew(line[0], line[1])
	return true


## Whether the job's derelict keeps idle crew talk off the channel (CrewChatter.idle_open): Dalla
## out there (with_dalla), not yet headed home, and the pilot aboard or within QUIET_RANGE of it.
func holds_channel() -> bool:
	if not with_dalla():
		return false
	var d := BigDerelict.find(get_tree())
	if d == null or _homeward(d):
		return false
	var host := _host()
	if host != null and host.is_inside():
		return true
	var ship := _pilot()
	return ship != null and ship.global_position.distance_to(d.global_position) <= QUIET_RANGE


## The hook for the TALLOW's interior (#294): call it when the left hold's door opens. Dalla,
## holding outside (with_dalla), hears it through the hull (CrewLines.DALLA_LEFT_DOOR), once a
## save. Returns whether she said it.
func left_door_opened() -> bool:
	if RobotRadio.has_seen(DOOR_KEY) or not with_dalla():
		return false
	RobotRadio.mark_seen(DOOR_KEY)
	if _chatter_on():
		for line in CrewLines.DALLA_LEFT_DOOR:
			RobotRadio.crew(line[0], line[1])
	return true


## The pilot has read the TALLOW's crew log (DerelictTerminal, as it closes): with Dalla outside
## (with_dalla) the crew hear it, once a save (CrewLines.LOG_READ). Returns whether they spoke.
func crew_log_read() -> bool:
	if not with_dalla() or not _chatter_on() or RobotRadio.has_seen(CrewChatter.LOG_KEY):
		return false
	RobotRadio.mark_seen(CrewChatter.LOG_KEY)
	for line in CrewLines.LOG_READ:
		RobotRadio.crew(line[0], line[1])
	return true


## Aboard, Dalla outside (with_dalla): the pilot's ping has reached the gate stone in its hold (its
## `revealed`), so Dalla, who sees the sweep on her board, tells them to bring the whole thing
## out (CrewLines.DALLA_STONE), once a save. Returns whether she said it.
func stone_tick() -> bool:
	if RobotRadio.has_seen(STONE_KEY) or not with_dalla() or not _chatter_on():
		return false
	var stone := ArtifactJam.find_aboard(get_tree())
	if stone == null or stone.get("revealed") != true:
		return false
	RobotRadio.mark_seen(STONE_KEY)
	for line in CrewLines.DALLA_STONE:
		RobotRadio.crew(line[0], line[1])
	return true


## Out through the breach: Dalla, if she is there (with_dalla), with the artifact container on the pilot's nose
## (ArtifactJam.carried_by: "you went quiet in there", once a save) or without it (one unseen line
## of DALLA_BACK_OUT per empty exit).
func _say_came_out() -> void:
	if not with_dalla() or not _chatter_on():
		return
	if ArtifactJam.carried_by(_pilot()):
		if RobotRadio.has_seen(QUIET_KEY):
			return
		RobotRadio.mark_seen(QUIET_KEY)
		for line in CrewLines.DALLA_QUIET:
			RobotRadio.crew(line[0], line[1])
		return
	var line: Variant = CrewLines.take_unseen("dalla_back_out", CrewLines.DALLA_BACK_OUT)
	if line != null:
		RobotRadio.crew(line[0], line[1])


## One frame inside the derelict at `depth`: the channel fades with it, and the next unseen storm
## line due plays once the last is done.
func inside_tick(depth: float) -> void:
	deepest = maxf(deepest, depth)
	RobotRadio.crew_signal = signal_at(depth)
	while storm_said < due(CrewLines.STORM, deepest) \
			and RobotRadio.has_seen(CrewLines.seen_key("storm", CrewLines.STORM[storm_said])):
		storm_said += 1
	if storm_said >= due(CrewLines.STORM, deepest) or not _chatter_on():
		return
	if RobotRadio.crew_channel.is_active() or _since_storm_line < STORM_GAP:
		return
	var line: Array = CrewLines.STORM[storm_said]
	storm_said += 1
	_since_storm_line = 0.0
	RobotRadio.mark_seen(CrewLines.seen_key("storm", line))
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
	if not GameState.of(self).progress.flagged(Progress.SIGNAL_FOUND) and not _morning_owed():
		find_signal()
	# With the storm (the dev panel's) the tracker goes on as it used to; a plain day leaves it
	# to the pilot, and only puts it back on a resumed day they had already pinned it
	if not _tracked and (storm or GameState.of(self).progress.flagged(Progress.SIGNAL_PINNED)) and not _homeward(d):
		track_odd_return()
	if not storm:
		return
	var reached := way_out(ship.global_position, home.global_position, d.global_position)
	while buildup_said < due(CrewLines.SHOWER_BUILDUP, reached) \
			and RobotRadio.has_seen(CrewLines.seen_key("shower_buildup", CrewLines.SHOWER_BUILDUP[buildup_said])):
		buildup_said += 1
	if buildup_said < due(CrewLines.SHOWER_BUILDUP, reached) and _chatter_on() \
			and not RobotRadio.crew_channel.is_active():
		var line: Array = CrewLines.SHOWER_BUILDUP[buildup_said]
		buildup_said += 1
		RobotRadio.mark_seen(CrewLines.seen_key("shower_buildup", line))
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



## The unknown signal comes up and the Foreman sends the pilot. Whether they had already found
## what it is, is kept for Dalla (Progress.TALLOW_EARLY). Any cell hears it. Returns whether this
## call is what brought it up (once a save).
func find_signal() -> bool:
	var gs := GameState.of(self)
	# Not once her stone is out: a pilot who went alone has nothing left to be sent for
	if gs == null or _homeward(BigDerelict.find(get_tree())) or not gs.progress.flag(Progress.SIGNAL_FOUND):
		return false
	if gs.progress.holds(Progress.SEEN_DERELICTS, BigDerelict.FIRST) \
			or gs.progress.holds(Progress.BOARDED_DERELICTS, BigDerelict.FIRST):
		gs.progress.flag(Progress.TALLOW_EARLY)
	get_tree().call_group("big_derelicts", "restore_heard")
	if _chatter_on():
		for line in CrewLines.SIGNAL:
			RobotRadio.crew(line[0], line[1])
	return true


## Whether `target` (a tracker's) is on the signal: the derelict `d` itself, a `???` waypoint
## on its search area, or any waypoint within PIN_REACH of it.
static func on_signal(target: TrackingTarget, d: Node2D) -> bool:
	if target == null or d == null or not is_instance_valid(d):
		return false
	if target is NodeTrackingTarget:
		return (target as NodeTrackingTarget).node == d
	if target is SearchAreaTrackingTarget and (target as SearchAreaTrackingTarget).node == d:
		return true
	return target.get_position().distance_to(d.global_position) <= PIN_REACH


## The pilot set a waypoint: on the signal, with it up on a plain TALLOW day, it is pinned
## (Progress.SIGNAL_PINNED) and Dalla says so, once.
func _on_target_changed(target: TrackingTarget) -> void:
	var gs := GameState.of(self)
	if gs == null or not running_on(gs.progress) or not gs.progress.flagged(Progress.SIGNAL_FOUND):
		return
	if not on_signal(target, BigDerelict.find(get_tree())):
		return
	# their own waypoint stands: don't swap it for track_odd_return's
	_tracked = true
	if gs.progress.flag(Progress.SIGNAL_PINNED) and _chatter_on() and not storm_on(gs.progress):
		for line in CrewLines.SIGNAL_PINNED:
			RobotRadio.crew(line[0], line[1])


## Out flying with the signal up and no waypoint on it: a reminder every REMIND_AFTER, each
## line of CrewLines.SIGNAL_REMIND once.
func _remind(delta: float) -> void:
	var gs := GameState.of(self)
	if not gs.progress.flagged(Progress.SIGNAL_FOUND) or gs.progress.flagged(Progress.SIGNAL_PINNED):
		return
	if reminders_said >= CrewLines.SIGNAL_REMIND.size() or not _pilot_flying() or _homeward(BigDerelict.find(get_tree())):
		return
	if RobotRadio.crew_channel.is_active():
		return
	_remind_in -= delta
	if _remind_in > 0.0 or not _chatter_on():
		return
	_remind_in = REMIND_AFTER
	var line: Array = CrewLines.SIGNAL_REMIND[reminders_said]
	reminders_said += 1
	RobotRadio.crew(line[0], line[1])


## What Dalla does on the job, from where things stand: on her pad until the signal is
## `pinned`; with the pilot `aboard` (or `near_breach`), holding outside the breach; once they
## are `homeward` (the job done or the container on the nose), at their side home, until they
## are `near_home` (then back to her pad); otherwise at their side out to it. With them stopped
## `at_ring`, she holds there. Whenever the
## pilot isn't out flying (`pilot_flying`: docked, resting) she goes back to her pad.
static func dalla_task(pinned: bool, pilot_flying: bool, aboard: bool, near_breach: bool, homeward: bool,
		near_home: bool, at_ring := false) -> DallaTask:
	if not pinned:
		return DallaTask.BERTH
	if aboard:
		return DallaTask.HOLD
	if not pilot_flying:
		return DallaTask.BERTH
	if at_ring:
		return DallaTask.HOLD
	if homeward:
		return DallaTask.BERTH if near_home else DallaTask.FLANK_HOME
	return DallaTask.HOLD if near_breach else DallaTask.FLANK_OUT


## Where Dalla holds outside a breach whose mouth is at `mouth`, facing out along `outward`:
## HOLD_OUT out from it and HOLD_ASIDE to one side, clear of the way in and out.
static func hold_spot(mouth: Vector2, outward: Vector2) -> Vector2:
	var out := outward.normalized()
	return mouth + out * HOLD_OUT + out.orthogonal() * HOLD_ASIDE


## Where Dalla waits beside the ring at `ring`: RING_OUT from its middle, on the side `from` is.
static func ring_spot(ring: Vector2, from: Vector2) -> Vector2:
	var side := ring.direction_to(from) if ring.distance_to(from) > 1.0 else Vector2.UP
	return ring + side * RING_OUT


## Whether a ship `off` px from the ring's middle at `speed` has stopped there, or (`waiting`, Dalla
## already holding for it) hasn't left yet.
static func stopped_at_ring(off: float, speed: float, waiting: bool) -> bool:
	return off <= RING_LEAVE if waiting else off <= RING_RANGE and speed <= RING_STOPPED


## The broken ring out toward Veld (Gate.broken, by group), or null.
func _ring() -> Node2D:
	for node in get_tree().get_nodes_in_group("gates"):
		if node.get("broken"):
			return node as Node2D
	return null


## Dalla, sent where dalla_task says (a plain TALLOW day, a flank route). Until the signal is up she
## flies an ordinary shift of runs off her route (CrewShip.shift); once it is, she finishes
## the run she is on and waits on her pad for the waypoint as before.
func _direct_dalla(aboard: bool) -> void:
	var fleet := CrewFleet.find(get_tree())
	var dalla := fleet.ship("DALLA") if fleet else null
	var d := BigDerelict.find(get_tree())
	if dalla == null or d == null or not dalla.route.flank:
		return
	var gs := GameState.of(self)
	dalla.shift = not gs.progress.flagged(Progress.SIGNAL_FOUND)
	if dalla.shift:
		return
	var ship := _pilot()
	var home := get_tree().get_first_node_in_group("space_stations") as Node2D
	var at := ship.global_position if ship else d.global_position
	var reach := HOLD_LEAVE if dalla.is_holding() else HOLD_RANGE
	var homeward := _homeward(d) or ArtifactJam.carried_by(ship)
	var near_home := home != null and at.distance_to(home.global_position) <= HOME_REACH
	var ring := _ring()
	var was_at_ring := _at_ring
	# Only once she is out with them: still on her pad, she has to fly out first
	_at_ring = ring != null and ship != null and not aboard and _pilot_flying() and not _escorted_home \
		and (dalla.is_flanking() or dalla.is_holding()) \
		and stopped_at_ring(at.distance_to(ring.global_position), (ship.get("linear_velocity") as Vector2).length(), was_at_ring)
	var task := dalla_task(gs.progress.flagged(Progress.SIGNAL_PINNED), _pilot_flying(), aboard,
		at.distance_to(d.breach_position()) <= reach, homeward, near_home, _at_ring)
	if homeward and task == DallaTask.BERTH and near_home:
		_escorted_home = true
	if _escorted_home and task != DallaTask.HOLD:
		task = DallaTask.BERTH
	match task:
		DallaTask.BERTH:
			dalla.go_home()
		DallaTask.FLANK_OUT:
			dalla.flank_to(d)
		DallaTask.FLANK_HOME:
			dalla.flank_to(home)
		DallaTask.HOLD when _at_ring:
			if not was_at_ring:
				var spot := ring_spot(ring.global_position, dalla.global_position)
				dalla.hold_at(spot, (ring.global_position - spot).angle())
		DallaTask.HOLD:
			if not dalla.is_holding() or aboard:
				var spot := hold_spot(d.breach_position(), d.breach_outward())
				dalla.hold_at(spot, (d.breach_position() - spot).angle(), aboard)


## Whether the pilot is done at derelict `d`: the job done, or its artifact
## container out of it (Progress.ARTIFACT_OUT: on the nose, or let go somewhere outside).
func _homeward(d: BigDerelict) -> bool:
	var gs := GameState.of(self)
	if gs == null:
		return false
	return gs.progress.flagged(Progress.TALLOW_DONE) or (d != null and gs.progress.holds(Progress.ARTIFACT_OUT, d.key))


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
## lines, and fires EventBus.storm_hit. Only with the storm set to come (wake_pending); returns whether
## this call is what hit it.
func storm_hits() -> bool:
	var gs := GameState.of(self)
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


func _pilot() -> Node2D:
	return get_tree().get_first_node_in_group("ship") as Node2D


## Whether the morning's lines are still to come: they bring the signal up themselves.
func _morning_owed() -> bool:
	var chatter := CrewChatter.find(get_tree())
	return chatter != null and chatter.enabled() and chatter.morning_owed >= 0


func _chatter_on() -> bool:
	var chatter := CrewChatter.find(get_tree())
	return chatter == null or chatter.enabled()


func _host() -> InteriorHost:
	return get_tree().get_first_node_in_group(InteriorHost.GROUP) as InteriorHost
