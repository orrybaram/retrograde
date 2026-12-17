class_name CrewChannel
extends RefCounted

const REGULARS: Array[String] = ["FOREMAN", "DALLA", "BEX", "OLLO", "MOSS"]
const HISTORY := 4
const MAX_PENDING := 16
const CLEAR_FROM := 0.7
const NO_CARRIER_BELOW := 0.06
const MAX_SCRAMBLE := 0.85
const NO_CARRIER := "- - -  NO CARRIER  - - -"

var current: Dictionary = {}
var history: Array[Dictionary] = []
var _pending: Array[Dictionary] = []

enum Push { STARTED, QUEUED, FULL }

func push(line: RadioLine, vars: Dictionary = {}) -> Push:
	if line == null or not has_room():
		return Push.FULL
	_pending.append({"line": line, "vars": vars})
	if current.is_empty():
		_next()
		return Push.STARTED
	return Push.QUEUED

func has_room(count := 1) -> bool:
	return _pending.size() + count <= MAX_PENDING

func advance() -> RadioLine:
	_next()
	return current_line()

func current_line() -> RadioLine:
	return current.get("line") as RadioLine

func current_vars() -> Dictionary:
	return current.get("vars", {})

func is_active() -> bool:
	return not current.is_empty()

func pending_count() -> int:
	return _pending.size()

func pending() -> Array[Dictionary]:
	return _pending.duplicate()

func drop_pending(callsign: String) -> void:
	_pending = _pending.filter(func(p: Dictionary) -> bool: return (p["line"] as RadioLine).callsign != callsign)

func clear() -> void:
	current = {}
	_pending.clear()
	history.clear()

func _next() -> void:
	current = {}
	if _pending.is_empty():
		return
	current = _pending.pop_front()
	var line := current_line()
	if line.kind == RadioLine.Kind.CREW:
		history.append(current)
		while history.size() > HISTORY:
			history.pop_front()

static func scramble_share(signal_strength: float) -> float:
	if signal_strength >= CLEAR_FROM:
		return 0.0
	return clampf((CLEAR_FROM - signal_strength) / CLEAR_FROM, 0.0, 1.0) * MAX_SCRAMBLE

static func garble(text: String, signal_strength: float, rng: RandomNumberGenerator) -> String:
	if signal_strength < NO_CARRIER_BELOW:
		return NO_CARRIER
	var share := scramble_share(signal_strength)
	if share <= 0.0:
		return text
	var out := ""
	for i in text.length():
		var c := text[i]
		if not c in [" ", "\n", RadioLine.KEY_EDGE] and rng.randf() < share:
			c = RobotFaces.GLITCH_CHARS[rng.randi() % RobotFaces.GLITCH_CHARS.length()]
		out += c
	return out

static func tint_names(text: String, speaker := "") -> String:
	var out := text
	for who in REGULARS:
		if who == speaker.to_upper():
			continue
		var regex := RegEx.create_from_string("(?i)\\b%s\\b" % who)
		out = regex.sub(out, "[color=#%s]$0[/color]" % Colors.hex(callsign_color(who)), true)
	return out

static func callsign_color(callsign: String) -> Color:
	match callsign.to_upper():
		"FOREMAN":
			return Colors.PRIMARY
		"DALLA":
			return Colors.SAGE
		"BEX":
			return Colors.BLUE
		"OLLO":
			return Colors.ORANGE
		"MOSS":
			return Colors.SIGNAL_GREEN
		"NEW HAND":
			return Colors.CREAM
	return Colors.TEXT_SECONDARY
