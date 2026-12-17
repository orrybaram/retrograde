extends RefCounted
class_name FlightCheck

const WHO := "DALLA"
const STEPS := [
	{"line": "THRUST", "marks": [BootChecklist.THRUST]},
	{"line": "REVERSE", "marks": [BootChecklist.REVERSE]},
	{"line": "TURN", "marks": [BootChecklist.TURN_LEFT, BootChecklist.TURN_RIGHT]},
	{"line": "STRAFE", "marks": [BootChecklist.STRAFE_LEFT, BootChecklist.STRAFE_RIGHT]},
]
const REMIND_AFTER := 12.0
const EAGER_GAP := 6.0

var step := 0
var _used := {}
var _heard := false
var _quiet := 0.0
var _since_eager := EAGER_GAP


func _init(from_step := 0) -> void:
	step = from_step


func start() -> void:
	_ask()


func is_done() -> bool:
	return step >= STEPS.size()


func is_heard() -> bool:
	return _heard


func use(mark: StringName) -> void:
	if _heard:
		_used[mark] = true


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


func nudge() -> String:
	var missing: Array = []
	for mark in STEPS[step]["marks"]:
		if not _used.has(mark):
			missing.append(mark)
	if missing.size() == 1 and STEPS[step]["marks"].size() > 1:
		return CrewLines.FLIGHT_CHECK_NUDGE[String(missing[0])]
	return CrewLines.FLIGHT_CHECK_NUDGE[STEPS[step]["line"]]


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
	RobotRadio.crew_cut(WHO)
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
