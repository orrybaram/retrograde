extends Node
class_name CrewChatter

## SR-7's crew talking through the prologue's day, on the crew channel (CrewLines' data):
## - each day's morning, once the story moves to a new prologue day (a new game, a rest, a
##   dev warp: EventBus.prologue_stage_changed), held until the pilot is up and flying the
##   day (no rest under way, the game running, the wake faded in, no diagnostic on screen)
##   and then a beat more (MORNING_BEAT);
##   Day 3's morning ends on a SHIP prompt pointing the way (CrewLines.MORNING_SHIP);
## - a crew reaction to the pilot's deliveries (EventBus.scrap_delivered): always to the
##   day's first block, then one of the day's lines in turn, at most one per REACTION_GAP.
## Roll call at rest is RollCall's. Nothing after the prologue.
##
## The playtest driver runs scenarios without it unless they ask (Main.force_crew_chatter),
## as with the boot log, so a scenario's own crew lines read alone. One in Main, in GROUP.

const GROUP := &"crew_chatter"
## Seconds the pilot has been up before the morning starts.
const MORNING_BEAT := 2.0
## The fewest seconds between two delivery reactions (the day's first always plays).
const REACTION_GAP := 40.0

## The prologue Stage whose morning is still owed, or -1.
var morning_owed := -1
var _up_for := 0.0
var _since_reaction := INF
## Stage -> how many of its DELIVERY lines have been said.
var _said := {}


static func find(tree: SceneTree) -> CrewChatter:
	return tree.get_first_node_in_group(GROUP) as CrewChatter


func _ready() -> void:
	add_to_group(GROUP)
	EventBus.prologue_stage_changed.connect(_on_stage_changed)
	EventBus.scrap_delivered.connect(func(_value: int) -> void: _on_delivered.call_deferred())


func _process(delta: float) -> void:
	_since_reaction += delta
	if morning_owed < 0:
		return
	if not _pilot_up():
		_up_for = 0.0
		return
	_up_for += delta
	if _up_for >= MORNING_BEAT:
		play_morning()


## Whether the chatter plays at all: in a real game, or a scenario that asks.
func enabled() -> bool:
	if not Playtest.active:
		return true
	var main := get_tree().get_first_node_in_group("main") if is_inside_tree() else null
	return main != null and bool(main.get("force_crew_chatter"))


## The morning owed, now, if the story is still on that day.
func play_morning() -> void:
	var stage := morning_owed
	morning_owed = -1
	_up_for = 0.0
	if stage != _stage() or not enabled():
		return
	for line in CrewLines.MORNING.get(stage, []):
		RobotRadio.crew(line[0], line[1])
	# The SHIP's prompt, if the day has one, after the crew in the channel's order
	if CrewLines.MORNING_SHIP.has(stage):
		var lines: Array[RadioLine] = [RadioLine.ship_line(CrewLines.MORNING_SHIP[stage], CrewLines.MORNING_SHIP_ID)]
		RobotRadio.request(RadioConversation.make(&"morning_ship", lines, RadioConversation.Priority.CHATTER))


## The story moved on: a prologue day's morning is owed; after the prologue, nothing is.
func _on_stage_changed(stage: int) -> void:
	morning_owed = stage if CrewLines.MORNING.has(stage) else -1
	_up_for = 0.0
	_since_reaction = INF


## A block went in at the port (after GameState counted it toward the tally).
func _on_delivered() -> void:
	var stage := _stage()
	if not CrewLines.DELIVERY.has(stage) or Rest.is_resting() or not enabled():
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
