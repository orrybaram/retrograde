extends Node
class_name OddReturn

const GROUP := &"odd_return"
const MSG_WAKE := preload("res://entities/Robot/radio/messages/derelict_wake.tres")
const TRACK_LABEL := &"NAV_UNKNOWN_SIGNAL"
const TRACK_ARRIVAL := 400.0
const GLIMPSE := Vector2(0.02, 0.07)
const STORM_GAP := 2.5
const SIGNAL_AT_CONSOLE := 0.03
const PIN_REACH := 2400.0
const REMIND_AFTER := 45.0
const HOLD_RANGE := 900.0
const HOLD_LEAVE := 1500.0
const HOLD_OUT := 260.0
const HOLD_ASIDE := 170.0
const RING_RANGE := 600.0
const RING_STOPPED := 120.0
const RING_LEAVE := 1000.0
const RING_OUT := 520.0
const HOME_REACH := 1400.0
const ABOARD_FIRST := 15.0
const ABOARD_GAP := 40.0
const QUIET_RANGE := 4500.0

const PINGED_KEY := &"pilot_pinged"
const NUDGE_KEY := &"crew_ping_nudge"
const ARRIVED_KEY := &"crew_tallow_arrived"
const KNEW_KEY := &"crew_tallow_knew"
const DOOR_KEY := &"crew_tallow_door"
const STONE_KEY := &"crew_tallow_stone"
const QUIET_KEY := &"crew_tallow_quiet"

enum DallaTask { BERTH, FLANK_OUT, HOLD, FLANK_HOME }

var buildup_said := 0
var shower: MeteorShower = null
var storm_said := 0
var deepest := 0.0
var _since_storm_line := INF
var _tracked := false
var _was_inside := false
var _through_breach := false
var reminders_said := 0
var _remind_in := REMIND_AFTER
var aboard_said := 0
var _aboard_time := 0.0
var _seen_was := -1
var _at_ring := false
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


static func running_on(progress: Progress) -> bool:
	return progress.on_tallow_job() and not progress.flagged(Progress.STORM_HIT)


func with_dalla() -> bool:
	var gs := GameState.of(self)
	return gs != null and running_on(gs.progress) and not storm_on(gs.progress) \
		and gs.progress.stage() != Progress.Stage.STONE_OUT \
		and gs.progress.flagged(Progress.SIGNAL_PINNED) and not _escorted_home


static func storm_on(progress: Progress) -> bool:
	return running_on(progress) and progress.flagged(Progress.STORM_ARMED)


static func wake_pending(progress: Progress) -> bool:
	return storm_on(progress)


static func signal_at(depth: float) -> float:
	return lerpf(1.0, SIGNAL_AT_CONSOLE, clampf(depth, 0.0, 1.0))


static func way_out(at: Vector2, home: Vector2, to: Vector2) -> float:
	var span := home.distance_to(to)
	if span <= 0.0:
		return 1.0
	return clampf(1.0 - at.distance_to(to) / span, 0.0, 1.0)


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
		shower.visible = not inside
	if inside:
		_was_inside = true
		if storm:
			inside_tick(host.interior.depth())
		else:
			aboard_tick(delta, host.interior.ship)
	elif _was_inside:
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


func arrive_tick(at: Vector2, d: BigDerelict) -> bool:
	var gs := GameState.of(self)
	if not gs.progress.flagged(Progress.SIGNAL_FOUND):
		return false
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


func nudge_tick() -> bool:
	if RobotRadio.has_seen(PINGED_KEY) or RobotRadio.has_seen(NUDGE_KEY) or not _chatter_on():
		return false
	if RobotRadio.crew_channel.is_active() or RobotRadio.crew_signal < 1.0:
		return false
	RobotRadio.mark_seen(NUDGE_KEY)
	for line in CrewLines.PING_NUDGE:
		RobotRadio.crew(line[0], line[1])
	return true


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


func left_door_opened() -> bool:
	if RobotRadio.has_seen(DOOR_KEY) or not with_dalla():
		return false
	RobotRadio.mark_seen(DOOR_KEY)
	if _chatter_on():
		for line in CrewLines.DALLA_LEFT_DOOR:
			RobotRadio.crew(line[0], line[1])
	return true


func crew_log_read() -> bool:
	if not with_dalla() or not _chatter_on() or RobotRadio.has_seen(CrewChatter.LOG_KEY):
		return false
	RobotRadio.mark_seen(CrewChatter.LOG_KEY)
	for line in CrewLines.LOG_READ:
		RobotRadio.crew(line[0], line[1])
	return true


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


func _end_shower() -> void:
	if is_instance_valid(shower):
		shower.queue_free()
	shower = null


func find_signal() -> bool:
	var gs := GameState.of(self)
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


static func on_signal(target: TrackingTarget, d: Node2D) -> bool:
	if target == null or d == null or not is_instance_valid(d):
		return false
	if target is NodeTrackingTarget:
		return (target as NodeTrackingTarget).node == d
	if target is SearchAreaTrackingTarget and (target as SearchAreaTrackingTarget).node == d:
		return true
	return target.get_position().distance_to(d.global_position) <= PIN_REACH


func _on_target_changed(target: TrackingTarget) -> void:
	var gs := GameState.of(self)
	if gs == null or not running_on(gs.progress) or not gs.progress.flagged(Progress.SIGNAL_FOUND):
		return
	if not on_signal(target, BigDerelict.find(get_tree())):
		return
	_tracked = true
	if gs.progress.flag(Progress.SIGNAL_PINNED) and _chatter_on() and not storm_on(gs.progress):
		for line in CrewLines.SIGNAL_PINNED:
			RobotRadio.crew(line[0], line[1])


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


static func hold_spot(mouth: Vector2, outward: Vector2) -> Vector2:
	var out := outward.normalized()
	return mouth + out * HOLD_OUT + out.orthogonal() * HOLD_ASIDE


static func ring_spot(ring: Vector2, from: Vector2) -> Vector2:
	var side := ring.direction_to(from) if ring.distance_to(from) > 1.0 else Vector2.UP
	return ring + side * RING_OUT


static func stopped_at_ring(off: float, speed: float, waiting: bool) -> bool:
	return off <= RING_LEAVE if waiting else off <= RING_RANGE and speed <= RING_STOPPED


func _ring() -> Node2D:
	for node in get_tree().get_nodes_in_group("gates"):
		if node.get("broken"):
			return node as Node2D
	return null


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


func _homeward(d: BigDerelict) -> bool:
	var gs := GameState.of(self)
	if gs == null:
		return false
	return gs.progress.flagged(Progress.TALLOW_DONE) or (d != null and gs.progress.holds(Progress.ARTIFACT_OUT, d.key))


func track_odd_return() -> bool:
	var d := BigDerelict.find(get_tree())
	if d == null:
		return false
	_tracked = true
	NavSystem.track(NodeTrackingTarget.new(d, Loc.t(TRACK_LABEL), TRACK_ARRIVAL))
	return true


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
	RobotRadio.mark_storm_seen()
	RobotRadio.wake_guide(MSG_WAKE)
	EventBus.storm_hit.emit()
	return true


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


func _morning_owed() -> bool:
	var chatter := CrewChatter.find(get_tree())
	return chatter != null and chatter.enabled() and chatter.morning_owed >= 0


func _chatter_on() -> bool:
	var chatter := CrewChatter.find(get_tree())
	return chatter == null or chatter.enabled()


func _host() -> InteriorHost:
	return get_tree().get_first_node_in_group(InteriorHost.GROUP) as InteriorHost
