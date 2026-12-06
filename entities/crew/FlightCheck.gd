extends RefCounted
class_name FlightCheck

## The prologue's flight check, talked through by Dalla on the crew channel: one control at
## a time, she asks for it and waits until the pilot has done it. Each step counts only what
## is pressed once her line has been heard (typed out), so nobody passes a step they haven't
## been asked for yet. The first, the thrust, is what takes the ship off its berth. A step that drags on gets a nudge naming what the pilot still hasn't
## done (REMIND_AFTER, CrewLines.FLIGHT_CHECK_NUDGE). The rest of the stick stays locked: only
## the controls she has asked for so far work (open_controls). It is the model only: BootLog
## feeds it the controls in use, applies the locks, and ends the diagnostic when it is done.
## A pilot working a control she hasn't asked for yet hears about it (reach, EAGER_GAP).

const WHO := "DALLA"
## Each step: the CrewLines.FLIGHT_CHECK line, and the marks (BootChecklist) it wants, all of them.
const STEPS := [
	{"line": "THRUST", "marks": [BootChecklist.THRUST]},
	{"line": "REVERSE", "marks": [BootChecklist.REVERSE]},
	{"line": "TURN", "marks": [BootChecklist.TURN_LEFT, BootChecklist.TURN_RIGHT]},
	{"line": "STRAFE", "marks": [BootChecklist.STRAFE_LEFT, BootChecklist.STRAFE_RIGHT]},
]
## Seconds of quiet before she nudges the pilot about a step not done yet.
const REMIND_AFTER := 12.0
## Seconds before she will tell the pilot off again for working a locked control.
const EAGER_GAP := 6.0

## The step being asked for; STEPS.size() once all are done.
var step := 0
var _used := {}
var _heard := false
var _quiet := 0.0
var _since_eager := EAGER_GAP


## From `from_step`: a lost ship picks up where it left off.
func _init(from_step := 0) -> void:
	step = from_step


func start() -> void:
	_ask()


func is_done() -> bool:
	return step >= STEPS.size()


## Whether she has finished asking for this step, so the pilot's controls count.
func is_heard() -> bool:
	return _heard


## The pilot is using `mark`'s control now.
func use(mark: StringName) -> void:
	if _heard:
		_used[mark] = true


## The pilot is working a control that is still locked. Once she has asked for this step she
## says what to do instead, breaking off her own line but never someone else's, no more than
## once per EAGER_GAP.
func reach() -> void:
	if is_done() or not _heard or _since_eager < EAGER_GAP:
		return
	var channel := RobotRadio.crew_channel
	if channel.is_active() and channel.current_line().callsign != WHO:
		return
	_since_eager = 0.0
	_quiet = 0.0
	RobotRadio.crew_cut(WHO)
	RobotRadio.crew(WHO, CrewLines.FLIGHT_CHECK_EAGER[STEPS[step]["line"]])


## `typing`: the chatter log is still typing the line on air.
func tick(delta: float, typing: bool) -> void:
	if is_done():
		return
	_since_eager += delta
	var channel := RobotRadio.crew_channel
	if not channel.is_active():
		_heard = true
		_quiet += delta
	else:
		_quiet = 0.0
		if not typing and channel.current_line().text == _line():
			_heard = true
	if _passed():
		_next()
	elif _quiet >= REMIND_AFTER:
		_quiet = 0.0
		RobotRadio.crew(WHO, nudge())


## What she says when the step drags on: the one control of a two-sided step still to do,
## or the step's own nudge when nothing of it is done yet.
func nudge() -> String:
	var missing: Array = []
	for mark in STEPS[step]["marks"]:
		if not _used.has(mark):
			missing.append(mark)
	if missing.size() == 1 and STEPS[step]["marks"].size() > 1:
		return CrewLines.FLIGHT_CHECK_NUDGE[String(missing[0])]
	return CrewLines.FLIGHT_CHECK_NUDGE[STEPS[step]["line"]]


## The flight controls (BootChecklist marks, which are their Controls ids) she has asked
## for so far: every earlier step's, and this one's once her line has been heard. All of
## them once the check is done.
func open_controls() -> Array[StringName]:
	var open: Array[StringName] = []
	for i in mini(step + (1 if _heard else 0), STEPS.size()):
		for mark in STEPS[i]["marks"]:
			open.append(mark)
	return open


func _passed() -> bool:
	for mark in STEPS[step]["marks"]:
		if not _used.has(mark):
			return false
	return true


func _next() -> void:
	step += 1
	RobotRadio.crew_cut(WHO)  # the step is done: she stops asking for it
	if is_done():
		RobotRadio.crew(WHO, CrewLines.FLIGHT_CHECK["PASS"])
	else:
		_ask()


func _ask() -> void:
	_used.clear()
	_heard = false
	_quiet = 0.0
	RobotRadio.crew(WHO, _line())


func _line() -> String:
	return CrewLines.FLIGHT_CHECK[STEPS[step]["line"]]
