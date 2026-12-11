extends Node
class_name CrewChatter

## SRV-7's crew talking through the prologue's day, on the crew channel (CrewLines' data):
## - each day's morning, once the story moves to a new prologue day (a new game, a rest, a
##   dev warp: EventBus.prologue_stage_changed), held until the pilot is up and flying the
##   day (no rest under way, the game running, the wake faded in, no diagnostic on screen)
##   and then a beat more (MORNING_BEAT); a new day still on the same stage gets its
##   MORNING_AGAIN;
## - a crew reaction to the pilot's deliveries (EventBus.scrap_delivered): always to the
##   day's first block, then one of the day's lines in turn, at most one per REACTION_GAP.
## - idle talk while the crew are out on shift: one of the day's CrewLines.IDLE exchanges every
##   IDLE_GAP seconds or so (rolled on its own generator, never RNG.rng) while the pilot is
##   up, the crew channel is quiet and the fleet is flying, in a shuffled order that doesn't
##   repeat until the day's pool runs out. Day 3's stops once the shower starts building
##   (OddReturn's first line), and none plays once the storm has hit.
## Idle talk and reactions keep off the channel while a lesson runs (CrewShip.lesson_running).
## The battery: a tip once, after the first delivery (said once no lesson runs), and a
## warning as the cell runs LOW and onto RESERVE.
## The artifact: Bex on it as the pilot brings it near the arm, and the crew once it is stored.
## The TALLOW's gate stone fitted in the Veld Gate: the crew react (STONE_1_FITTED), unless that
## fit powered the Gate (the Gate's own GATE_POWERED says it then).
## A gate chunk (ScrapBlock.is_chunk) brought near SRV-7's bay: Bex won't take it and puts the
## Veld Gate on the pilot's board (refuse), the whole of it once a save, a short reminder on a
## later day, at most once a calendar day.
## Straying: yelled at once, the first time out past STRAY_AT from SRV-7 (day 3: from SRV-7
## or the derelict, whichever is nearer), and never again (show-once STRAY_KEY).
## Towed home (Main.tow_home calls on_towed): the crew's TOWED for how far out the ship died
## (TowReach), before the morning.
## Roll call at rest is RollCall's. Nothing after the prologue.
##
## The playtest driver runs scenarios without it unless they ask (Main.force_crew_chatter),
## as with the boot log, so a scenario's own crew lines read alone. One in Main, in GROUP.

const GROUP := &"crew_chatter"
## The show-once flag (RobotRadio.has_seen) of the battery tip.
## How far from home the STRAY yell goes off (px): the ring's far edge is about 9600.
const STRAY_AT := 11000.0
## The show-once flag of the STRAY yell.
const STRAY_KEY := &"crew_stray_yell"
## The show-once flag of Bex on the artifact, and how near the arm it is when Bex sees it (px).
const ARTIFACT_KEY := &"crew_artifact_near"
const ARTIFACT_SIGHT := 600.0
## The show-once flag of Bex's whole refusal of a gate chunk, and how near a bay the chunk is
## when she sees it (px). Each day she has said either line is marked too (refused_key).
const REFUSED_KEY := &"crew_chunk_refused"
const REFUSE_SIGHT := 600.0
const BATTERY_KEY := &"crew_battery_tip"
## Seconds the pilot has been up before the morning starts.
const MORNING_BEAT := 2.0
## The fewest seconds between two delivery reactions (the day's first always plays).
const REACTION_GAP := 40.0
## Seconds between two idle lines (rolled in this range each time), and how long after the
## morning before the first.
const IDLE_GAP := Vector2(35.0, 70.0)
const IDLE_FIRST := Vector2(25.0, 45.0)

## The prologue Stage whose morning is still owed, or -1.
var morning_owed := -1
## The morning owed is its stage's second or later (MORNING_AGAIN).
var _again := false
var _up_for := 0.0
## The battery tip is owed.
var battery_owed := false
## A tow's ribbing is owed, for a ship that died this far out, and how many the crew have
## given at each reach (this session).
var towed_owed := false
var towed_reach := TowReach.Reach.MID
var _tows := [0, 0, 0]
var _since_reaction := INF
## Stage -> how many of its DELIVERY lines have been said.
var _said := {}
## Seconds until the next idle line may play (counted only while one could).
var idle_in := 0.0
## The idle lines still to say this day (indices into CrewLines.IDLE[stage]), shuffled.
var _idle_queue: Array[int] = []
var _idle_stage := -1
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
	EventBus.artifact_stored.connect(_on_artifact_stored)
	EventBus.stone_fitted.connect(_on_stone_fitted)


func _process(delta: float) -> void:
	_since_reaction += delta
	if battery_owed:
		_tick_battery()
	_tick_stray()
	_tick_artifact()
	_tick_refusal()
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


## Whether the chatter plays at all: in a real game, or a scenario that asks.
func enabled() -> bool:
	if not Playtest.active:
		return true
	var main := get_tree().get_first_node_in_group("main") if is_inside_tree() else null
	return main != null and bool(main.get("force_crew_chatter"))


## SRV-7 has the ship in tow from `reach` out: they hear about it once they are up.
func on_towed(reach: TowReach.Reach = TowReach.Reach.MID) -> void:
	var gs := _gs()
	towed_owed = gs != null and _crew_talk(gs)
	towed_reach = reach
	_up_for = 0.0


func play_towed() -> void:
	towed_owed = false
	var gs := _gs()
	if gs == null or not _crew_talk(gs):
		return
	var pool: Array = CrewLines.TOWED[towed_reach]
	for line in pool[_tows[towed_reach] % pool.size()]:
		RobotRadio.crew(line[0], line[1])
	_tows[towed_reach] += 1


func _tick_stray() -> void:
	var gs := _gs()
	if gs == null or not _crew_talk(gs) or not _pilot_up():
		return
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	# Aboard a derelict the ship flies the interior's own space: its position says nothing
	# about how far out it is, and the pilot is where the job is
	if ship and not (ship.has_method("is_aboard") and ship.call("is_aboard")):
		stray_tick(distance_out(ship.global_position))


## How far from home a ship at `at` is: on day 3 the way out to the derelict is the job.
func distance_out(at: Vector2) -> float:
	var home := get_tree().get_first_node_in_group("space_stations") as Node2D
	if home == null:
		return 0.0
	var out := at.distance_to(home.global_position)
	var gs := _gs()
	if _stage() == Progress.Stage.DAY_3 and gs and gs.progress.flagged(Progress.SIGNAL_FOUND):
		var d := get_tree().get_first_node_in_group("big_derelicts") as Node2D
		if d:
			out = minf(out, at.distance_to(d.global_position))
	return out


## The pilot `out` px from home: the yell, the first time ever out past STRAY_AT.
func stray_tick(out: float) -> void:
	if out < STRAY_AT or RobotRadio.has_seen(STRAY_KEY):
		return
	RobotRadio.mark_seen(STRAY_KEY)
	if CrewShip.lesson_running(get_tree()):
		RobotRadio.crew("DALLA", CrewLines.STRAY_LESSON)
		return
	for line in CrewLines.STRAY:
		RobotRadio.crew(line[0], line[1])


## The morning owed, now, if the story is still on that day.
func play_morning() -> void:
	var stage := morning_owed
	morning_owed = -1
	_up_for = 0.0
	if stage != _stage() or not enabled():
		return
	if _again and stage == Progress.Stage.DAY_2 and _gs().progress.flagged(Progress.SCRAP_DELIVERED):
		for line in CrewLines.MORNING_SCRAP_IN:
			RobotRadio.crew(line[0], line[1])
		return
	if _again and stage == Progress.Stage.DAY_3 and _gs().progress.flagged(Progress.SIGNAL_FOUND):
		for line in CrewLines.MORNING_SIGNAL:
			RobotRadio.crew(line[0], line[1])
		return
	var lines: Dictionary = CrewLines.MORNING_AGAIN if _again else CrewLines.MORNING
	for line in lines.get(stage, []):
		RobotRadio.crew(line[0], line[1])


## The story moved on: a prologue day's morning is owed; after the prologue, nothing is.
func _on_stage_changed(stage: int) -> void:
	_again = false
	morning_owed = stage if CrewLines.MORNING.has(stage) else -1
	_up_for = 0.0
	_since_reaction = INF
	idle_in = _idle_rng.randf_range(IDLE_FIRST.x, IDLE_FIRST.y)


## A new day the story didn't move on for: the pilot hears what is still to do. (A rest that
## moves it on has changed the stage before the day starts, so its morning is already owed.)
func _on_day_started(_day: int) -> void:
	var gs := _gs()
	if morning_owed >= 0 or gs == null or gs.progress.flagged(Progress.STORM_HIT):
		return
	if CrewLines.MORNING_AGAIN.has(_stage()) and not gs.progress.outcome_met():
		_again = true
		morning_owed = _stage()
		_up_for = 0.0


## Count down to the next idle line while one could play, and play it when it is due.
func _tick_idle(delta: float) -> void:
	if not idle_open():
		return
	idle_in -= delta
	if idle_in <= 0.0:
		play_idle()


## Whether idle talk can play now: in the prologue (a day with IDLE lines, the storm not
## hit, day 3's shower not yet building, nor the pilot out at day 3's derelict), the pilot up,
## the channel quiet, and crew out.
func idle_open() -> bool:
	var stage := _stage()
	if not CrewLines.IDLE.has(stage) or not enabled() or not _pilot_up():
		return false
	if CrewShip.lesson_running(get_tree()):
		return false
	var gs := _gs()
	if gs == null or gs.progress.flagged(Progress.STORM_HIT):
		return false
	var odd := get_tree().get_first_node_in_group(&"odd_return")
	if stage == Progress.Stage.DAY_3 and odd and int(odd.get("buildup_said")) > 0:
		return false
	# Out at the derelict (or aboard), the channel is Dalla's (OddReturn.holds_channel)
	if stage == Progress.Stage.DAY_3 and odd and odd.call("holds_channel"):
		return false
	if RobotRadio.crew_off or RobotRadio.crew_channel.is_active():
		return false
	var fleet := get_tree().get_first_node_in_group(&"crew_fleet")
	return fleet != null and not (fleet.call("ships") as Array).is_empty()


## The next idle line of the day, now, and the wait for the one after.
func play_idle() -> void:
	idle_in = _idle_rng.randf_range(IDLE_GAP.x, IDLE_GAP.y)
	var stage := _stage()
	var pool: Array = CrewLines.IDLE.get(stage, [])
	if pool.is_empty():
		return
	if _idle_stage != stage or _idle_queue.is_empty():
		_idle_stage = stage
		_idle_queue.clear()
		for i in pool.size():
			_idle_queue.append(i)
		# Shuffled on our own generator (Array.shuffle would use the global one)
		for i in range(_idle_queue.size() - 1, 0, -1):
			var j := _idle_rng.randi_range(0, i)
			var t := _idle_queue[i]
			_idle_queue[i] = _idle_queue[j]
			_idle_queue[j] = t
	for line in pool[_idle_queue.pop_front()]:
		RobotRadio.crew(line[0], line[1])


## The tip, once nobody else is talking and no lesson runs.
func _tick_battery() -> void:
	var gs := _gs()
	if gs == null or not _crew_talk(gs) or RobotRadio.has_seen(BATTERY_KEY):
		battery_owed = false
		return
	if not _pilot_up() or RobotRadio.crew_channel.is_active() or CrewShip.lesson_running(get_tree()):
		return
	battery_owed = false
	RobotRadio.mark_seen(BATTERY_KEY)
	for line in CrewLines.BATTERY_TIP:
		RobotRadio.crew(line[0], line[1])


## Bex, the first time the pilot brings the artifact near the arm. Said over a lesson, too.
func _tick_artifact() -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	var held: Variant = ship.get("freight") if ship else null
	if not is_instance_valid(held) or not held is ScrapBlock or not (held as ScrapBlock).artifact or (held as ScrapBlock).tallow \
			or (held as ScrapBlock).is_chunk():
		return
	var block := held as ScrapBlock
	var gs := _gs()
	var intake := ScrapIntake.find(get_tree())
	if block.is_buried() or intake == null or gs == null or not _crew_talk(gs) or RobotRadio.has_seen(ARTIFACT_KEY):
		return
	if not _pilot_up() or block.global_position.distance_to(intake.intake_point(block)) > ARTIFACT_SIGHT:
		return
	RobotRadio.mark_seen(ARTIFACT_KEY)
	for line in CrewLines.ARTIFACT_NEAR:
		RobotRadio.crew(line[0], line[1])


## Bex, a gate chunk on the pilot's nose in sight of either of SRV-7's bays (REFUSE_SIGHT).
## Said over a lesson, too.
func _tick_refusal() -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	var held: Variant = ship.get("freight") if ship else null
	if not is_instance_valid(held) or not held is ScrapBlock or not (held as ScrapBlock).is_chunk():
		return
	# Aboard a derelict the ship flies the interior's own space, far from any bay
	if ship.has_method("is_aboard") and ship.call("is_aboard"):
		return
	var gs := _gs()
	if gs == null or not _crew_talk(gs) or not _pilot_up() or RobotRadio.has_seen(refused_key(Calendar.day)):
		return
	if bay_distance(held) <= REFUSE_SIGHT:
		refuse(held)


## How far `block` is from the nearer of SRV-7's bays (ScrapIntake.intake_point), or INF.
func bay_distance(block: ScrapBlock) -> float:
	var best := INF
	for node in get_tree().get_nodes_in_group("scrap_intakes"):
		var intake := node as ScrapIntake
		if intake:
			best = minf(best, block.global_position.distance_to(intake.intake_point(block)))
	return best


## Bex won't take chunk `block`: the whole of it (CHUNK_REFUSED) the first time in a save, the
## short one (CHUNK_REFUSED_AGAIN) on a later day, nothing more the same day. Either way the
## tracker goes back on the chunk's hole in the Veld Gate (GateHole, labelled as the Gate is
## on screen). Returns whether she spoke.
func refuse(block: ScrapBlock) -> bool:
	var today := refused_key(Calendar.day)
	if RobotRadio.has_seen(today):
		return false
	RobotRadio.mark_seen(today)
	var lines: Array = CrewLines.CHUNK_REFUSED_AGAIN if RobotRadio.has_seen(REFUSED_KEY) else CrewLines.CHUNK_REFUSED
	RobotRadio.mark_seen(REFUSED_KEY)
	for line in lines:
		RobotRadio.crew(line[0], line[1])
	var hole := GateHole.for_chunk(get_tree(), block.chunk)
	if hole:
		NavSystem.track(hole.tracking_target())
	return true


## The show-once flag of Bex refusing a chunk on calendar day `day`: kept with the save's
## other flags, so a reload the same day stays quiet.
static func refused_key(day: int) -> StringName:
	return StringName("%s@%d" % [REFUSED_KEY, day])


## The cell stepped: told to head in. Dalla says it if a lesson is hers, so nobody else talks
## over her.
func _on_cell_level(level: int) -> void:
	var gs := _gs()
	if level == Cell.Level.OK or gs == null or not _crew_talk(gs) or not _pilot_up():
		return
	var who := "DALLA" if CrewShip.lesson_running(get_tree()) else "FOREMAN"
	RobotRadio.crew(who, CrewLines.BATTERY_LOW if level == Cell.Level.LOW else CrewLines.BATTERY_SPENT)


## Whether the crew are there to say it: the prologue, the storm not hit.
func _crew_talk(gs: GameState) -> bool:
	return enabled() and gs.progress.in_prologue() and not gs.progress.flagged(Progress.STORM_HIT)


## A block went in at the port (after GameState counted it toward the tally).
## The artifact is in its container (only Rook's: an old save's): the crew talk about it.
func _on_artifact_stored() -> void:
	if _stage() == Progress.Stage.POST_STORM or Rest.is_resting() or not enabled():
		return
	for line in CrewLines.ARTIFACT_STORED:
		RobotRadio.crew(line[0], line[1])
	_since_reaction = 0.0


## Chunk `id` is home in the Veld Gate: the TALLOW's stone, on a fit that powered nothing, gets
## the crew's reaction. Only while the crew talk.
func _on_stone_fitted(id: int, powered: bool) -> void:
	var gs := _gs()
	if id != GateChunks.STONE_1 or powered or gs == null or not _crew_talk(gs):
		return
	for line in CrewLines.STONE_1_FITTED:
		RobotRadio.crew(line[0], line[1])
	_since_reaction = 0.0


func _on_delivered() -> void:
	var stage := _stage()
	if not CrewLines.DELIVERY.has(stage) or Rest.is_resting() or not enabled():
		return
	if not RobotRadio.has_seen(BATTERY_KEY):
		battery_owed = true
	if CrewShip.lesson_running(get_tree()):
		return
	var gs := _gs()
	if gs and gs.progress.blocks_delivered(stage) <= 1 and CrewLines.FIRST_DELIVERY.has(stage):
		var first: Array = CrewLines.FIRST_DELIVERY[stage]
		RobotRadio.crew(first[0], first[1])
		_since_reaction = 0.0
		return
	if _since_reaction < REACTION_GAP:
		return
	var pool: Array = CrewLines.DELIVERY[stage]
	var n: int = _said.get(stage, 0)
	var line: Array = pool[n % pool.size()]
	_said[stage] = n + 1
	RobotRadio.crew(line[0], line[1])
	_since_reaction = 0.0


## The pilot is up and flying the day: the game running and unpaused, no rest under way,
## the wake faded in, and no manual diagnostic typing in the corner.
func _pilot_up() -> bool:
	if not is_inside_tree() or get_tree().paused or Rest.is_resting():
		return false
	var main := get_tree().get_first_node_in_group("main")
	if main == null or main.get("current_game_state") != 1 or (main.has_method("is_waking") and main.is_waking()):
		return false
	var boot_log := get_tree().get_first_node_in_group("boot_log")
	return boot_log == null or not boot_log.is_running()


func _stage() -> int:
	var gs := _gs()
	return gs.progress.stage() if gs else Progress.Stage.POST_STORM


func _gs() -> GameState:
	return get_tree().get_first_node_in_group("game_state") as GameState if is_inside_tree() else null
