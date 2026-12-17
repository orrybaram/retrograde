extends RefCounted
# Must not name CrewShip (class cycle).
class_name CrewLesson

const CUT := &"cut"

enum Step { BREAK, BREAK_WAIT, CLAMP, CLAMP_WAIT, TOW, DROP, DROP_WAIT, DONE }

const HIT_GAP := 1.0
const CLAMP_TIME := 1.2
const REMIND_AFTER := 30.0
const LOST_AFTER := 4.0

const MOVED_ON := [Step.CLAMP, Step.TOW]

var kind := CUT
var step := Step.DONE
var time := 0.0
var line := ""

var ship: Node2D
var _broke := false
var _since_said := 0.0
var _missing := 0.0
var retrying := false


func _init(of: Node2D, lesson_kind: StringName) -> void:
	ship = of
	kind = lesson_kind


func start() -> void:
	EventBus.harvest_hit.connect(_on_hit)
	go(Step.BREAK)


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


func _on_hit(node: Node, _grade: HarvestTiming.Grade, _ids: Array[String], final: bool) -> void:
	if not final or not node is ScrapNode:
		return
	_broke = true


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


func is_waiting() -> bool:
	return retrying or step in [Step.BREAK_WAIT, Step.CLAMP_WAIT, Step.DROP_WAIT]


func pilot_carries() -> bool:
	var pilot: Node2D = ship.pilot
	return pilot != null and is_instance_valid(pilot) and _is_scrap(pilot.get("freight"))


static func _is_scrap(piece: Variant) -> bool:
	return is_instance_valid(piece) and piece is ScrapBlock and not (piece as ScrapBlock).seeds \
		and not (piece as ScrapBlock).is_part()


func lost_block(delta: float) -> bool:
	var out := pilot_carries()
	if not out:
		for n in ship.get_tree().get_nodes_in_group(&"freight"):
			if _is_scrap(n) and not n.is_queued_for_deletion():
				out = true
				break
	_missing = 0.0 if out else _missing + delta
	return _missing >= LOST_AFTER


func retry() -> void:
	_missing = 0.0
	_broke = false
	if not retrying:
		retrying = true
		say(CrewLines.LESSON["LOST"])


func resume() -> void:
	retrying = false
	_missing = 0.0
	say(CrewLines.LESSON.get(Step.keys()[step], ""))
