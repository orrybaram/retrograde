extends RefCounted
class_name CrewLesson

## What Dalla teaches the pilot over the scrap (CrewRoute.lesson), one step at a time. She
## shows a step, then waits until the pilot has done the same; nothing here is on a clock
## except a reminder when a step drags on (REMIND_AFTER).
##
##   CUT (day 1, on debris): BREAK (her hits, then the block falls) -> the pilot breaks theirs
##                   CLAMP (the block comes onto her nose)  -> the pilot clamps theirs
##                   TOW (she leads home, holding for them)
##                   DROP (hers goes in the bay)            -> the pilot's goes in
##   SCRAP (day 2):  PING -> the pilot's ping lights a piece of good scrap
##                   SCRAP -> the pilot breaks it
##   ARTIFACT (day 2, once good scrap is in): FIND -> GRAB: the pilot clamps onto it
##                   STRAIN -> they back off, and it holds
##                   BOOST  -> they boost it out of the ground
##                   TOW, DROP -> home to the bay
##
## A block the pilot loses gets them another piece to break. Delivering a block ends the CUT
## lesson wherever it has got to. CrewShip owns one and does the flying; this holds which
## step it is on, what is said, and what the pilot has done. It never names CrewShip (no
## class cycle): `ship` is one.

const CUT := &"cut"
const SCRAP := &"scrap"
const ARTIFACT := &"artifact"

enum Step { BREAK, BREAK_WAIT, CLAMP, CLAMP_WAIT, TOW, DROP, DROP_WAIT, PING_WAIT, SCRAP_WAIT,
	FIND, GRAB_WAIT, STRAIN_WAIT, BOOST_WAIT, ARTIFACT_TOW, ARTIFACT_DROP, DONE }

## Seconds between one of her hits and the beam starting on the next.
const HIT_GAP := 1.0
## Seconds the block takes to come onto her nose.
const CLAMP_TIME := 1.2
## A step waited on this long is said again (s).
const REMIND_AFTER := 30.0
## The pilot's block missing from the world this long is lost (s). Longer than the bay's
## beam takes to swallow one (ScrapIntake.INTAKE_TIME).
const LOST_AFTER := 4.0

## Steps the pilot's own doing starts: whatever she was still saying is out of date.
const MOVED_ON := [Step.CLAMP, Step.TOW, Step.SCRAP_WAIT, Step.STRAIN_WAIT, Step.BOOST_WAIT, Step.ARTIFACT_TOW]

var kind := CUT
var step := Step.DONE
## Seconds on this step.
var time := 0.0
## What she has said about the step, said again as a reminder.
var line := ""

var ship: Node2D
var _broke := false
var _since_said := 0.0
var _missing := 0.0
## The pilot lost their block and has another piece to break.
var retrying := false


func _init(of: Node2D, lesson_kind: StringName) -> void:
	ship = of
	kind = lesson_kind


func start() -> void:
	EventBus.harvest_hit.connect(_on_hit)
	match kind:
		SCRAP: go(Step.PING_WAIT)
		ARTIFACT: go(Step.FIND)
		_: go(Step.BREAK)


func stop() -> void:
	if EventBus.harvest_hit.is_connected(_on_hit):
		EventBus.harvest_hit.disconnect(_on_hit)
	step = Step.DONE


func is_running() -> bool:
	return step != Step.DONE


func go(to: Step) -> void:
	step = to
	time = 0.0
	_missing = 0.0
	if to in MOVED_ON:
		RobotRadio.crew_cut(ship.route.callsign)
	if to == Step.BREAK_WAIT:
		RobotRadio.mark_seen(ScrapNode.CUT_EXPLAINED)
	say(CrewLines.LESSON.get(Step.keys()[to], ""))


func say(text: String) -> void:
	line = text
	_since_said = 0.0
	if text != "":
		RobotRadio.crew(ship.route.callsign, text)


## The pilot's own cut has broken a piece into a block.
func _on_hit(node: Node, _grade: HarvestTiming.Grade, _ids: Array[String], final: bool) -> void:
	if not final or not node is ScrapNode:
		return
	if kind != SCRAP or not node.is_in_group("debris_nodes"):
		_broke = true


## Whether the pilot has broken a piece this lesson (or since they lost their block).
func has_broken() -> bool:
	return _broke


func tick(delta: float) -> void:
	time += delta
	if RobotRadio.crew_channel.is_active():
		_since_said = 0.0
		return
	_since_said += delta
	if line != "" and _since_said >= REMIND_AFTER and is_waiting():
		say(line)


## Waiting on the pilot.
func is_waiting() -> bool:
	return retrying or step in [Step.BREAK_WAIT, Step.CLAMP_WAIT, Step.DROP_WAIT, Step.PING_WAIT, Step.SCRAP_WAIT,
		Step.GRAB_WAIT, Step.STRAIN_WAIT, Step.BOOST_WAIT, Step.ARTIFACT_DROP]


## Whether the pilot has a block on the nose.
func pilot_carries() -> bool:
	var pilot: Node2D = ship.pilot
	return pilot != null and is_instance_valid(pilot) and pilot.get("freight") is ScrapBlock


## The pilot's hold on the buried piece: 0 none, 1 coupled on, 2 pulling at it.
func pilot_grip() -> int:
	var machine: Variant = ship.pilot.get("state_machine") if ship.pilot and is_instance_valid(ship.pilot) else null
	var state: Variant = machine.get("current_state") if machine else null
	if state == null or not is_instance_valid(state.get("_coupled")) or state.get("_latched") != true:
		return 0
	return 2 if ship.pilot.get("want_reverse_thrust") else 1


## The pilot's boost is spent.
func pilot_dry() -> bool:
	var drive: Variant = ship.pilot.get("drive") if ship.pilot and is_instance_valid(ship.pilot) else null
	return drive != null and float(drive.get("fuel")) <= 0.0


## Watches the pilot's block from CLAMP_WAIT on: true once it has been gone LOST_AFTER.
func lost_block(delta: float) -> bool:
	var out := pilot_carries()
	if not out:
		for n in ship.get_tree().get_nodes_in_group(&"freight"):
			if n is ScrapBlock and not n.is_queued_for_deletion():
				out = true
				break
	_missing = 0.0 if out else _missing + delta
	return _missing >= LOST_AFTER


## The pilot's block is gone: another piece is lit for them. `retrying` until they carry again.
func retry() -> void:
	_missing = 0.0
	_broke = false
	if not retrying:
		retrying = true
		say(CrewLines.LESSON["LOST"])


## The pilot carries a block again: back to the step, said again.
func resume() -> void:
	retrying = false
	_missing = 0.0
	say(CrewLines.LESSON.get(Step.keys()[step], ""))
