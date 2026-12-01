extends Node
class_name BerthGift

## The Foreman's day-2 gift for the pilot's berth. When roll call's tally (RollCall,
## EventBus.tally_read) has the pilot on top on DAY_2, and nothing has been gifted yet
## (Progress.BERTH_GIFT), it holds roll call before the forecast (RollCall.hold) and:
##
##   the Foreman's offer (CrewLines.GIFT_OFFER) types out in the chatter log ->
##   the choice row under it (CrewLog.show_choice): left / right cycle the items
##     (BerthDecoration.KINDS), each one showing live on the berth (BerthDecoration.preview)
##   -> ACTION (or CONFIRM) takes it: kept in the ledger (Progress.BERTH_GIFT) ->
##   that item's crew reaction (CrewLines.GIFT_REACTION) -> roll call goes on (release)
##
## Roll call waits on a hold for as long as it takes, so every way out lets go of it
## (cancel): the rest is cut off (Rest.clear: a new game, a load), the stage moves off
## DAY_2, the ship comes up again (a relaunch), quitting to the menu (Main), and this node
## leaving the tree. A cancelled pick keeps nothing; a save from before it offers it again.
##
## The pick takes the keys while it is up: the pilot is resting in the berth, so the dock
## ignores them (LandedState), and every press it uses is marked handled. A menu over the
## log (pause, the Log) has them instead. One in Main, in GROUP.

const GROUP := &"berth_gift"
## What it holds roll call for (RollCall.hold).
const HOLD := &"gift"
## Longest the offer line may take to type out before the choice shows anyway (s).
const OFFER_WAIT := 8.0

enum Phase { IDLE, OFFER, CHOOSING }

var phase := Phase.IDLE
## Which of BerthDecoration.KINDS the choice row is on.
var index := 0
var _offer_for := 0.0


static func find(tree: SceneTree) -> BerthGift:
	return tree.get_first_node_in_group(GROUP) as BerthGift


func _ready() -> void:
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	EventBus.tally_read.connect(_on_tally_read)
	EventBus.prologue_stage_changed.connect(func(stage: int) -> void:
		if stage != Progress.Stage.DAY_2:
			cancel())
	EventBus.ship_respawned.connect(cancel)


func _exit_tree() -> void:
	cancel()


## Whether the pick is under way (offered and not yet taken or cancelled).
func is_offering() -> bool:
	return phase != Phase.IDLE


## The kind the choice row is on.
func current() -> String:
	return BerthDecoration.KINDS[index]


## Whether a tally on `stage`, `topped` or not, earns the gift in the game `gs`: DAY_2, on
## top, and nothing gifted yet.
static func earned(gs: GameState, stage: int, topped: bool) -> bool:
	return gs != null and topped and stage == Progress.Stage.DAY_2 \
			and gs.progress.stage() == Progress.Stage.DAY_2 \
			and BerthDecoration.chosen(gs.progress) == ""


func _on_tally_read(stage: int, topped: bool) -> void:
	if is_offering() or not earned(_gs(), stage, topped):
		return
	offer()


## The Foreman makes the offer: roll call holds, and the choice follows his line.
func offer() -> void:
	RollCall.hold(HOLD)
	phase = Phase.OFFER
	index = 0
	_offer_for = 0.0
	RobotRadio.crew(CrewLines.GIFT_OFFER[0], CrewLines.GIFT_OFFER[1])


## Steps the choice by `step` (-1 left, 1 right), round the three.
func cycle(step: int) -> void:
	if phase != Phase.CHOOSING:
		return
	index = posmod(index + step, BerthDecoration.KINDS.size())
	_show()


## Takes the item the choice is on: kept, shown, the crew's reaction, roll call goes on.
func pick() -> void:
	if phase != Phase.CHOOSING:
		return
	var kind := current()
	var gs := _gs()
	_close()
	if gs:
		gs.progress.mark(Progress.BERTH_GIFT, kind)
	for line in CrewLines.GIFT_REACTION.get(kind, []):
		RobotRadio.crew(line[0], line[1])
	RollCall.release(HOLD)


## Stops the pick where it is, keeping nothing, and lets roll call go. Safe to call any
## time; does nothing when no pick is under way.
func cancel() -> void:
	if phase == Phase.IDLE:
		return
	_close()
	RollCall.release(HOLD)


func _close() -> void:
	phase = Phase.IDLE
	if is_inside_tree():
		get_tree().call_group(BerthDecoration.GROUP, "preview", "")
		var log := _log()
		if log:
			log.hide_choice()


func _process(delta: float) -> void:
	if phase == Phase.IDLE:
		return
	# The rest was cut off, or the story moved on: let roll call go
	var gs := _gs()
	if not Rest.is_resting() or gs == null or gs.progress.stage() != Progress.Stage.DAY_2:
		cancel()
		return
	if phase == Phase.OFFER:
		_offer_for += delta
		var log := _log()
		var typed := log == null or not RobotRadio.crew_channel.is_active() \
				or (not log.is_typing() and _offer_for > 0.1)
		if typed or _offer_for >= OFFER_WAIT:
			phase = Phase.CHOOSING
			_show()


func _unhandled_input(event: InputEvent) -> void:
	if phase != Phase.CHOOSING or not event.is_pressed():
		return
	var log := _log()
	if log and not log.visible:
		return  # a menu is over it
	if _any(event, [&"menu_left", &"turn_left", &"strafe_left"]):
		cycle(-1)
	elif _any(event, [&"menu_right", &"turn_right", &"strafe_right"]):
		cycle(1)
	elif not event.is_echo() and _any(event, [&"action", &"menu_accept"]):
		pick()
	else:
		return
	get_viewport().set_input_as_handled()


static func _any(event: InputEvent, actions: Array) -> bool:
	for a in actions:
		if InputMap.has_action(a) and event.is_action_pressed(a, true):
			return true
	return false


## The choice row's hint: "< > CHOOSE   SPACE TAKE IT", in the device's names.
static func hint() -> String:
	return "< > CHOOSE   %s TAKE IT" % Controls.label(&"action")


func _show() -> void:
	var kind := current()
	get_tree().call_group(BerthDecoration.GROUP, "preview", kind)
	var log := _log()
	if log:
		log.show_choice(BerthDecoration.NAMES[kind], hint())


func _gs() -> GameState:
	return get_tree().get_first_node_in_group("game_state") as GameState if is_inside_tree() else null


func _log() -> CrewLog:
	return get_tree().get_first_node_in_group("crew_log") as CrewLog if is_inside_tree() else null
