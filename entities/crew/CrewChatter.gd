extends Node
class_name CrewChatter

const GROUP := &"crew_chatter"
const STRAY_AT := 11000.0
const STRAY_KEY := &"crew_stray_yell"
const ARTIFACT_KEY := &"crew_artifact_near"
const ARTIFACT_SIGHT := 600.0
const RING_KEY := &"crew_ring_sight"
const RING_KNEW_KEY := &"crew_ring_knew"
const SCOOPED_KEY := &"crew_job_scooped"
const POD_RUMOUR_KEY := CallowPod.RUMOUR_KEY
const REFUSE_SIGHT := 600.0
const GLOBE_PART_SIGHT := 600.0
const HORSESHOE_KEY := &"crew_horseshoe"
const LOG_KEY := &"crew_log_read"
const TOW_KEY := &"crew_tow"
const HORSESHOE_QUIET := 12.0
const BATTERY_KEY := &"crew_battery_tip"
const MORNING_BEAT := 2.0
const REACTION_GAP := 40.0
const IDLE_GAP := Vector2(35.0, 70.0)
const IDLE_FIRST := Vector2(25.0, 45.0)

var morning_owed := -1
var _again := false
var _up_for := 0.0
var battery_owed := false
var horseshoe_owed := false
var _quiet_for := 0.0
var globe_part_owed := false
var towed_owed := false
var towed_reach := TowReach.Reach.MID
var _since_reaction := INF
var idle_in := 0.0
var _idle_queue: Array[int] = []
var _idle_pool := []
var _idle_rng := RandomNumberGenerator.new()


static func find(tree: SceneTree) -> CrewChatter:
	return tree.get_first_node_in_group(GROUP) as CrewChatter


func _ready() -> void:
	add_to_group(GROUP)
	EventBus.cell_level_changed.connect(_on_cell_level)
	_idle_rng.randomize()
	idle_in = _idle_rng.randf_range(IDLE_FIRST.x, IDLE_FIRST.y)
	EventBus.prologue_stage_changed.connect(_on_stage_changed)
	EventBus.day_started.connect(_on_day_started)
	EventBus.scrap_delivered.connect(func(_value: int) -> void: _on_delivered.call_deferred())
	EventBus.seeds_stored.connect(_on_seeds_stored)
	EventBus.artifact_stored.connect(_on_artifact_stored)
	EventBus.globe_part_stored.connect(func(_id: String) -> void: globe_part_owed = true)
	EventBus.stone_fitted.connect(_on_stone_fitted)
	EventBus.gear_fitted.connect(_on_gear_fitted)
	EventBus.gate_identified.connect(_on_gate_identified)


func _process(delta: float) -> void:
	_since_reaction += delta
	if battery_owed:
		_tick_battery()
	elif horseshoe_owed:
		_tick_horseshoe(delta)
	if globe_part_owed:
		_tick_globe_part()
	_tick_stray()
	_tick_artifact()
	_tick_globe_part_near()
	_tick_refusal()
	_tick_ring()
	if morning_owed < 0 and not towed_owed:
		_tick_idle(delta)
		return
	if not _pilot_up():
		_up_for = 0.0
		return
	_up_for += delta
	if _up_for >= MORNING_BEAT:
		if towed_owed:
			play_towed()
		if morning_owed >= 0:
			play_morning()


func enabled() -> bool:
	if not Playtest.active:
		return true
	var main := get_tree().get_first_node_in_group("main") if is_inside_tree() else null
	return main != null and bool(main.get("force_crew_chatter"))


func on_towed(reach: TowReach.Reach = TowReach.Reach.MID) -> void:
	var gs := GameState.of(self)
	towed_owed = gs != null and _crew_talk(gs) and CrewLines.has_unseen("towed", CrewLines.TOWED[reach])
	towed_reach = reach
	_up_for = 0.0


func play_towed() -> void:
	towed_owed = false
	var gs := GameState.of(self)
	if gs == null or not _crew_talk(gs):
		return
	var exchange: Variant = CrewLines.take_unseen("towed", CrewLines.TOWED[towed_reach])
	if exchange == null:
		return
	for line in exchange:
		RobotRadio.crew(line[0], line[1])


func _tick_stray() -> void:
	var gs := GameState.of(self)
	if gs == null or not _crew_talk(gs) or not _pilot_up():
		return
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if ship and not (ship.has_method("is_aboard") and ship.call("is_aboard")):
		stray_tick(distance_out(ship.global_position))


func distance_out(at: Vector2) -> float:
	var home := get_tree().get_first_node_in_group("space_stations") as Node2D
	if home == null:
		return 0.0
	var out := at.distance_to(home.global_position)
	var d := get_tree().get_first_node_in_group("big_derelicts") as Node2D
	return minf(out, at.distance_to(d.global_position)) if d else out


func stray_tick(out: float) -> void:
	if out < STRAY_AT or RobotRadio.has_seen(STRAY_KEY):
		return
	RobotRadio.mark_seen(STRAY_KEY)
	if CrewShip.lesson_running(get_tree()):
		RobotRadio.crew("DALLA", CrewLines.STRAY_LESSON)
		return
	for line in CrewLines.STRAY:
		RobotRadio.crew(line[0], line[1])


func play_morning() -> void:
	var stage := morning_owed
	morning_owed = -1
	_up_for = 0.0
	if stage != _stage() or not enabled():
		return
	var progress := GameState.of(self).progress
	var lines: Array = CrewLines.turn(CrewLines.pool(CrewLines.MORNING, stage), Calendar.day)
	if _again:
		lines = CrewLines.MORNING_AGAIN
	elif stage == Progress.Stage.HEADING and not progress.flagged(Progress.JOB_TOLD):
		lines = CrewLines.HEADING_UNTOLD
	elif stage in [Progress.Stage.STONE_OUT, Progress.Stage.OPEN] \
			and not progress.flagged(Progress.SIGNAL_FOUND) and not RobotRadio.has_seen(SCOOPED_KEY) \
			and Calendar.day >= Mornings.JOB_DAY:
		RobotRadio.mark_seen(SCOOPED_KEY)
		progress.flag(Progress.JOB_TOLD)
		lines = CrewLines.JOB_SCOOPED + (_take_tow(progress) if _owes_tow(progress) else [])
	elif stage in [Progress.Stage.STONE_OUT, Progress.Stage.OPEN] and _owes_tow(progress):
		lines = _take_tow(progress)
	elif stage == Progress.Stage.OPEN and not progress.flagged(Progress.SEEDS_FOUND) \
			and not progress.holds(Progress.PINPOINTED, CallowPodMinimapTarget.KEY) \
			and not RobotRadio.has_seen(POD_RUMOUR_KEY):
		RobotRadio.mark_seen(POD_RUMOUR_KEY)
		lines = lines + CrewLines.POD_RUMOUR
	for line in lines:
		RobotRadio.crew(line[0], line[1])
	if stage in [Progress.Stage.JOB, Progress.Stage.HEADING]:
		progress.flag(Progress.JOB_TOLD)
	if stage == Progress.Stage.HEADING:
		get_tree().call_group(&"odd_return", "find_signal")


func _owes_tow(progress: Progress) -> bool:
	return not RobotRadio.has_seen(TOW_KEY) \
		and progress.list(Progress.FITTED_STONES).size() < GateChunks.COUNT


func _take_tow(progress: Progress) -> Array:
	RobotRadio.mark_seen(TOW_KEY)
	return CrewLines.tow_lines(Mornings.is_stone_fitted(progress))


static func knows_tow() -> bool:
	return RobotRadio.has_seen(TOW_KEY) or RobotRadio.has_seen(LOG_KEY)


func _on_stage_changed(stage: int) -> void:
	_owe_morning(stage, false)


func _on_day_started(_day: int) -> void:
	globe_part_owed = false
	var gs := GameState.of(self)
	if morning_owed >= 0 or gs == null or gs.progress.flagged(Progress.STORM_HIT):
		return
	_owe_morning(_stage(), _stage() == Progress.Stage.DAY_1)


func _owe_morning(stage: int, again: bool) -> void:
	_again = again
	morning_owed = stage if not CrewLines.pool(CrewLines.MORNING, stage).is_empty() else -1
	_up_for = 0.0
	_since_reaction = INF
	idle_in = _idle_rng.randf_range(IDLE_FIRST.x, IDLE_FIRST.y)


func _tick_idle(delta: float) -> void:
	if not idle_open():
		return
	idle_in -= delta
	if idle_in <= 0.0:
		play_idle()


func idle_open() -> bool:
	var pool := CrewLines.pool(CrewLines.IDLE, _stage())
	if not CrewLines.has_unseen("idle", pool) or not enabled() or not _pilot_up():
		return false
	if CrewShip.lesson_running(get_tree()):
		return false
	var gs := GameState.of(self)
	if gs == null or gs.progress.flagged(Progress.STORM_HIT):
		return false
	var odd := get_tree().get_first_node_in_group(&"odd_return")
	if gs.progress.on_tallow_job() and odd and int(odd.get("buildup_said")) > 0:
		return false
	if odd and odd.call("holds_channel"):
		return false
	if RobotRadio.crew_off or RobotRadio.crew_channel.is_active():
		return false
	var fleet := get_tree().get_first_node_in_group(&"crew_fleet")
	return fleet != null and not (fleet.call("ships") as Array).is_empty()


func play_idle() -> void:
	idle_in = _idle_rng.randf_range(IDLE_GAP.x, IDLE_GAP.y)
	var pool := CrewLines.pool(CrewLines.IDLE, _stage())
	if pool.is_empty():
		return
	if not is_same(_idle_pool, pool) or _idle_queue.is_empty():
		_refill_idle_queue(pool)
	while not _idle_queue.is_empty():
		var idx: int = _idle_queue.pop_front()
		var key := CrewLines.seen_key("idle", pool[idx])
		if RobotRadio.has_seen(key):
			if _idle_queue.is_empty():
				_refill_idle_queue(pool)
			continue
		RobotRadio.mark_seen(key)
		for line in pool[idx]:
			RobotRadio.crew(line[0], line[1])
		return


func _refill_idle_queue(pool: Array) -> void:
	_idle_pool = pool
	_idle_queue = CrewLines.unseen_indices("idle", pool)
	for i in range(_idle_queue.size() - 1, 0, -1):
		var j := _idle_rng.randi_range(0, i)
		var t := _idle_queue[i]
		_idle_queue[i] = _idle_queue[j]
		_idle_queue[j] = t


func _tick_battery() -> void:
	var gs := GameState.of(self)
	if gs == null or not _crew_talk(gs) or RobotRadio.has_seen(BATTERY_KEY):
		battery_owed = false
		return
	if not _pilot_up() or RobotRadio.crew_channel.is_active() or CrewShip.lesson_running(get_tree()):
		return
	battery_owed = false
	RobotRadio.mark_seen(BATTERY_KEY)
	for line in CrewLines.BATTERY_TIP:
		RobotRadio.crew(line[0], line[1])


func _tick_horseshoe(delta: float) -> void:
	var gs := GameState.of(self)
	if gs == null or not _crew_talk(gs) or RobotRadio.has_seen(HORSESHOE_KEY) or RobotRadio.has_seen(RING_KEY):
		horseshoe_owed = false
		return
	if not _pilot_up() or RobotRadio.crew_channel.is_active() or CrewShip.lesson_running(get_tree()):
		_quiet_for = 0.0
		return
	_quiet_for += delta
	if _quiet_for < HORSESHOE_QUIET:
		return
	horseshoe_owed = false
	RobotRadio.mark_seen(HORSESHOE_KEY)
	for line in CrewLines.HORSESHOE:
		RobotRadio.crew(line[0], line[1])


func _tick_artifact() -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	var held: Variant = ship.get("freight") if ship else null
	if not is_instance_valid(held) or not held is ScrapBlock or not (held as ScrapBlock).artifact or (held as ScrapBlock).tallow \
			or (held as ScrapBlock).is_chunk():
		return
	var block := held as ScrapBlock
	var gs := GameState.of(self)
	var intake := ScrapIntake.find(get_tree())
	if block.is_buried() or intake == null or gs == null or not _crew_talk(gs) or RobotRadio.has_seen(ARTIFACT_KEY):
		return
	if not _pilot_up() or block.global_position.distance_to(intake.intake_point(block)) > ARTIFACT_SIGHT:
		return
	RobotRadio.mark_seen(ARTIFACT_KEY)
	for line in CrewLines.ARTIFACT_NEAR:
		RobotRadio.crew(line[0], line[1])


func _tick_globe_part_near() -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	var held: Variant = ship.get("freight") if ship else null
	if not is_instance_valid(held) or not held is ScrapBlock or not (held as ScrapBlock).is_part():
		return
	var block := held as ScrapBlock
	var gs := GameState.of(self)
	var key := globe_part_key(block.part)
	if gs == null or not _crew_talk(gs) or not _pilot_up() or RobotRadio.has_seen(key) or CrewShip.lesson_running(get_tree()):
		return
	if bay_distance(block) > GLOBE_PART_SIGHT:
		return
	RobotRadio.mark_seen(key)
	var n := gs.progress.count(Progress.GLOBE_PARTS_IN)
	var line: Array = CrewLines.GLOBE_PART_NEAR[mini(n, CrewLines.GLOBE_PART_NEAR.size() - 1)]
	RobotRadio.crew(line[0], line[1])


static func globe_part_key(id: String) -> StringName:
	return StringName("crew_globe_part_%s" % id)


func _tick_refusal() -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	var held: Variant = ship.get("freight") if ship else null
	if not is_instance_valid(held) or not held is ScrapBlock or not (held as ScrapBlock).is_chunk():
		return
	if ship.has_method("is_aboard") and ship.call("is_aboard"):
		return
	var gs := GameState.of(self)
	if gs == null or not _crew_talk(gs) or not _pilot_up() or RobotRadio.has_seen(refused_key(Calendar.day)):
		return
	if bay_distance(held) <= REFUSE_SIGHT:
		refuse(held)


func bay_distance(block: ScrapBlock) -> float:
	var best := INF
	for node in get_tree().get_nodes_in_group("scrap_intakes"):
		var intake := node as ScrapIntake
		if intake:
			best = minf(best, block.global_position.distance_to(intake.intake_point(block)))
	return best


func refuse(block: ScrapBlock) -> bool:
	var today := refused_key(Calendar.day)
	if RobotRadio.has_seen(today):
		return false
	RobotRadio.mark_seen(today)
	var lines: Array = CrewLines.CHUNK_REFUSED_AGAIN if RobotRadio.has_seen(ScrapBlock.REFUSED_KEY) \
		else CrewLines.CHUNK_REFUSED
	RobotRadio.mark_seen(ScrapBlock.REFUSED_KEY)
	for line in lines:
		RobotRadio.crew(line[0], line[1])
	var hole := GateHole.for_chunk(get_tree(), block.chunk)
	if hole:
		NavSystem.track(hole.tracking_target())
	return true


static func refused_key(day: int) -> StringName:
	return StringName("%s@%d" % [ScrapBlock.REFUSED_KEY, day])


func _on_gate_identified(gate: Node2D) -> void:
	var gs := GameState.of(self)
	if gate == null or not gate.get("broken") or gs == null or not _crew_talk(gs) or RobotRadio.has_seen(RING_KEY):
		return
	RobotRadio.mark_seen(RING_KEY)
	var dalla := _dalla_along()
	if dalla:
		RobotRadio.mark_seen(RING_KNEW_KEY)
	for line in CrewLines.RING_WITH_DALLA if dalla else CrewLines.RING_ALONE:
		RobotRadio.crew(line[0], line[1])


func _tick_ring() -> void:
	if RobotRadio.has_seen(RING_KNEW_KEY) or not _dalla_along():
		return
	var gs := GameState.of(self)
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if ship == null or gs == null or not _crew_talk(gs) or not _pilot_up():
		return
	if ship.has_method("is_aboard") and ship.call("is_aboard"):
		return
	for node in get_tree().get_nodes_in_group("gates"):
		if node.get("broken") and node.call("is_identified") \
				and Identifiable.in_range(ship.global_position, (node as Node2D).global_position):
			RobotRadio.mark_seen(RING_KNEW_KEY)
			for line in CrewLines.RING_KNEW:
				RobotRadio.crew(line[0], line[1])
			return


func _dalla_along() -> bool:
	var odd := get_tree().get_first_node_in_group(&"odd_return")
	return odd != null and bool(odd.call("with_dalla"))


static func fitted_lines(id: int, fitted: int) -> Array:
	match id:
		GateChunks.STONE_1:
			return CrewLines.STONE_1_FITTED_KNOWN if knows_tow() else CrewLines.STONE_1_FITTED
		GateChunks.STONE_2:
			return CrewLines.STONE_2_FITTED
		GateChunks.FLOATER:
			return CrewLines.FLOATER_FITTED_FIRST if fitted <= 1 else []
	return []


func _on_stone_fitted(id: int, powered: bool) -> void:
	var gs := GameState.of(self)
	if powered or gs == null or not _crew_talk(gs) or Rest.is_resting():
		return
	var lines := fitted_lines(id, gs.progress.list(Progress.FITTED_STONES).size())
	if lines.is_empty():
		return
	for line in lines:
		RobotRadio.crew(line[0], line[1])
	_since_reaction = 0.0


func _on_gear_fitted(id: String) -> void:
	var gs := GameState.of(self)
	if id != Gear.CELL or gs == null or not _crew_talk(gs) or not gs.progress.flagged(Progress.JOB_TOLD):
		return
	if gs.progress.flagged(Progress.SIGNAL_FOUND) or Mornings.pick(gs.progress, Calendar.day + 1) != Progress.Stage.HEADING:
		return
	for line in CrewLines.CELL_BOUGHT:
		RobotRadio.crew(line[0], line[1])


func _on_seeds_stored() -> void:
	var gs := GameState.of(self)
	if gs == null or not _crew_talk(gs) or Rest.is_resting() or not gs.progress.flagged(Progress.SEEDS_HELD):
		return
	for line in CrewLines.SEEDS_STORED:
		RobotRadio.crew(line[0], line[1])
	_since_reaction = 0.0


func _tick_globe_part() -> void:
	var gs := GameState.of(self)
	var n := gs.progress.count(Progress.GLOBE_PARTS_IN) if gs else 0
	if n == 0 or not _crew_talk(gs):
		globe_part_owed = false
		return
	if Rest.is_resting() or RobotRadio.crew_channel.is_active() or CrewShip.lesson_running(get_tree()):
		return
	globe_part_owed = false
	var line: Array = CrewLines.GLOBE_PART_STORED[mini(n, CrewLines.GLOBE_PART_STORED.size()) - 1]
	RobotRadio.crew(line[0], line[1])
	_since_reaction = 0.0


func _on_cell_level(level: int) -> void:
	var gs := GameState.of(self)
	if level == Cell.Level.OK or gs == null or not _crew_talk(gs) or not _pilot_up():
		return
	var who := "DALLA" if CrewShip.lesson_running(get_tree()) else "FOREMAN"
	RobotRadio.crew(who, CrewLines.BATTERY_LOW if level == Cell.Level.LOW else CrewLines.BATTERY_SPENT)


func _crew_talk(gs: GameState) -> bool:
	return enabled() and gs.progress.crew_about()


func _on_artifact_stored(tallow := false) -> void:
	if _stage() == Progress.Stage.POST_STORM or Rest.is_resting() or not enabled():
		return
	for line in CrewLines.SECOND_ARTIFACT if tallow else CrewLines.ARTIFACT_STORED:
		RobotRadio.crew(line[0], line[1])
	_since_reaction = 0.0


func _on_delivered() -> void:
	var stage := _stage()
	var pool := CrewLines.pool(CrewLines.DELIVERY, stage)
	if pool.is_empty() or Rest.is_resting() or not enabled():
		return
	if not RobotRadio.has_seen(BATTERY_KEY):
		battery_owed = true
	if not RobotRadio.has_seen(HORSESHOE_KEY):
		horseshoe_owed = true
	if CrewShip.lesson_running(get_tree()):
		return
	var gs := GameState.of(self)
	if gs and gs.progress.blocks_today() <= 1:
		var first: Variant = CrewLines.take_unseen("first_delivery", CrewLines.pool(CrewLines.FIRST_DELIVERY, stage))
		if first != null:
			RobotRadio.crew(first[0], first[1])
			_since_reaction = 0.0
		return
	if _since_reaction < REACTION_GAP:
		return
	var line: Variant = CrewLines.take_unseen("delivery", pool)
	if line == null:
		return
	RobotRadio.crew(line[0], line[1])
	_since_reaction = 0.0


func _pilot_up() -> bool:
	if not is_inside_tree() or get_tree().paused or Rest.is_resting():
		return false
	var main := get_tree().get_first_node_in_group("main")
	if main == null or main.get("current_game_state") != 1 or (main.has_method("is_waking") and main.is_waking()):
		return false
	if main.has_method("is_adrift") and main.is_adrift():
		return false
	var boot_log := get_tree().get_first_node_in_group("boot_log")
	return boot_log == null or not boot_log.is_running()


func _stage() -> int:
	var gs := GameState.of(self)
	return gs.progress.stage() if gs else Progress.Stage.POST_STORM
