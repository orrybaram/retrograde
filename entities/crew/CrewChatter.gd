extends Node
class_name CrewChatter

## SRV-7's crew talking through the prologue's day, on the crew channel (CrewLines' data):
## - each day's morning, by the shift it brings (EventBus.prologue_stage_changed, or a new day
##   on the same one: EventBus.day_started), held until the pilot is up and flying the
##   day (no rest under way, the game running, the wake faded in, no diagnostic on screen)
##   and then a beat more (MORNING_BEAT); DAY_1 over again gets MORNING_AGAIN;
## - a crew reaction to the pilot's deliveries (EventBus.scrap_delivered): always to the
##   day's first block, then one of the day's lines in turn, at most one per REACTION_GAP.
## - idle talk while the crew are out on shift: one of the day's CrewLines.IDLE exchanges every
##   IDLE_GAP seconds or so (rolled on its own generator, never RNG.rng) while the pilot is
##   up, the crew channel is quiet and the fleet is flying, in a shuffled order that doesn't
##   repeat until the shift's pool runs out. A TALLOW day's stops once the shower starts building
##   (OddReturn's first line), and none plays once the storm has hit.
## Idle talk and reactions keep off the channel while a lesson runs (CrewShip.lesson_running).
## The battery: a tip once, after the first delivery (said once no lesson runs), and a
## warning as the cell runs LOW and onto RESERVE.
## The artifact: Bex on it as the pilot brings it near the arm, and the crew once it is stored.
## The CALLOW's seed drawer put by in the bay: Bex, one line (SEEDS_STORED).
## Stone 2 fitted in the Veld Gate: Bex (STONE_2_FITTED), unless that fit powered the Gate (the
## Gate's own GATE_POWERED says it then).
## Straying: yelled at once, the first time out past STRAY_AT from SRV-7 (with the signal up: from SRV-7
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
## The morning owed is DAY_1's second or later (MORNING_AGAIN).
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
## The idle lines still to say this day (indices into its CrewLines.IDLE pool), shuffled.
var _idle_queue: Array[int] = []
## The pool they are from: shifts that share one go on through it, day after day.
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
	EventBus.stone_fitted.connect(_on_stone_fitted)
	EventBus.gear_fitted.connect(_on_gear_fitted)


func _process(delta: float) -> void:
	_since_reaction += delta
	if battery_owed:
		_tick_battery()
	_tick_stray()
	_tick_artifact()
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


## How far from home a ship at `at` is: with the signal up the way out to the derelict is the job.
func distance_out(at: Vector2) -> float:
	var home := get_tree().get_first_node_in_group("space_stations") as Node2D
	if home == null:
		return 0.0
	var out := at.distance_to(home.global_position)
	var gs := _gs()
	if gs and gs.progress.on_tallow_job() and gs.progress.flagged(Progress.SIGNAL_FOUND):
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


## The morning owed, now, if the story is still on that day. JOB's marks the job told, and
## HEADING's brings the unknown signal up right behind it (OddReturn.find_signal).
func play_morning() -> void:
	var stage := morning_owed
	morning_owed = -1
	_up_for = 0.0
	if stage != _stage() or not enabled():
		return
	var progress := _gs().progress
	var lines: Array = CrewLines.turn(CrewLines.pool(CrewLines.MORNING, stage), Calendar.day)
	if _again:
		lines = CrewLines.MORNING_AGAIN
	elif stage == Progress.Stage.HEADING and not progress.flagged(Progress.JOB_TOLD):
		lines = CrewLines.HEADING_UNTOLD
	for line in lines:
		RobotRadio.crew(line[0], line[1])
	if stage in [Progress.Stage.JOB, Progress.Stage.HEADING]:
		progress.flag(Progress.JOB_TOLD)
	if stage == Progress.Stage.HEADING:
		get_tree().call_group(&"odd_return", "find_signal")


## The story moved on: a prologue day's morning is owed; after the prologue, nothing is.
func _on_stage_changed(stage: int) -> void:
	_owe_morning(stage, false)


## A new day. One that brings another stage has its morning owed from that (_on_stage_changed,
## whichever of the two comes first); one on the same stage is owed here.
func _on_day_started(_day: int) -> void:
	var gs := _gs()
	if morning_owed >= 0 or gs == null or gs.progress.flagged(Progress.STORM_HIT):
		return
	_owe_morning(_stage(), _stage() == Progress.Stage.DAY_1)


func _owe_morning(stage: int, again: bool) -> void:
	_again = again
	morning_owed = stage if not CrewLines.pool(CrewLines.MORNING, stage).is_empty() else -1
	_up_for = 0.0
	_since_reaction = INF
	idle_in = _idle_rng.randf_range(IDLE_FIRST.x, IDLE_FIRST.y)


## Count down to the next idle line while one could play, and play it when it is due.
func _tick_idle(delta: float) -> void:
	if not idle_open():
		return
	idle_in -= delta
	if idle_in <= 0.0:
		play_idle()


## Whether idle talk can play now: in the prologue (the storm not
## hit, its shower not yet building, nor the pilot out at the TALLOW on her job), the pilot up,
## the channel quiet, and crew out.
func idle_open() -> bool:
	if CrewLines.pool(CrewLines.IDLE, _stage()).is_empty() or not enabled() or not _pilot_up():
		return false
	if CrewShip.lesson_running(get_tree()):
		return false
	var gs := _gs()
	if gs == null or gs.progress.flagged(Progress.STORM_HIT):
		return false
	var odd := get_tree().get_first_node_in_group(&"odd_return")
	if gs.progress.on_tallow_job() and odd and int(odd.get("buildup_said")) > 0:
		return false
	# Out at the derelict (or aboard), the channel is Dalla's (OddReturn.holds_channel)
	if odd and odd.call("holds_channel"):
		return false
	if RobotRadio.crew_off or RobotRadio.crew_channel.is_active():
		return false
	var fleet := get_tree().get_first_node_in_group(&"crew_fleet")
	return fleet != null and not (fleet.call("ships") as Array).is_empty()


## The next idle line of the day, now, and the wait for the one after.
func play_idle() -> void:
	idle_in = _idle_rng.randf_range(IDLE_GAP.x, IDLE_GAP.y)
	var pool := CrewLines.pool(CrewLines.IDLE, _stage())
	if pool.is_empty():
		return
	if not is_same(_idle_pool, pool) or _idle_queue.is_empty():
		_idle_pool = pool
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


## Chunk `id` is home in the Veld Gate: stone 2 (out of its boulder), on a fit that powered
## nothing, gets Bex's line (STONE_2_FITTED). Only while the crew talk.
func _on_stone_fitted(id: int, powered: bool) -> void:
	var gs := _gs()
	if id != GateChunks.STONE_2 or powered or gs == null or not _crew_talk(gs) or Rest.is_resting():
		return
	for line in CrewLines.STONE_2_FITTED:
		RobotRadio.crew(line[0], line[1])
	_since_reaction = 0.0


## The big cell is bought with the Foreman's job waiting on it: he gives the heading in the
## morning (Mornings). Nothing if he never brought the job up, or the signal or the TALLOW's
## stone came first.
func _on_gear_fitted(id: String) -> void:
	var gs := _gs()
	if id != Gear.CELL or gs == null or not _crew_talk(gs) or not gs.progress.flagged(Progress.JOB_TOLD):
		return
	if gs.progress.flagged(Progress.SIGNAL_FOUND) or Mornings.pick(gs.progress) != Progress.Stage.HEADING:
		return
	for line in CrewLines.CELL_BOUGHT:
		RobotRadio.crew(line[0], line[1])


## The CALLOW's seed drawer is in the bay: Bex's line. There is one drawer, so it is said once a
## save, over a lesson too. Silent once nobody is there to say it (_crew_talk), or if a new game
## took the drawer back meanwhile.
func _on_seeds_stored() -> void:
	var gs := _gs()
	if gs == null or not _crew_talk(gs) or Rest.is_resting() or not gs.progress.flagged(Progress.SEEDS_HELD):
		return
	for line in CrewLines.SEEDS_STORED:
		RobotRadio.crew(line[0], line[1])
	_since_reaction = 0.0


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
## The artifact is in its container: the crew talk about it. The TALLOW's (`tallow`) is the
## second one (CrewLines.SECOND_ARTIFACT).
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
	if CrewShip.lesson_running(get_tree()):
		return
	var gs := _gs()
	if gs and gs.progress.blocks_today() <= 1:
		var first: Array = CrewLines.turn(CrewLines.pool(CrewLines.FIRST_DELIVERY, stage), Calendar.day)
		RobotRadio.crew(first[0], first[1])
		_since_reaction = 0.0
		return
	if _since_reaction < REACTION_GAP:
		return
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
