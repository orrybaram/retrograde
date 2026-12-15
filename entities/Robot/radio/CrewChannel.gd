class_name CrewChannel
extends RefCounted

## The crew's own radio channel: the lines waiting to be said, the one on air, and the
## last few said (the chatter log shows them, CrewLog). Crew
## lines never wait on UNIT-7 being awake.
##
## How well the channel carries is a signal from 0 to 1 (RobotRadio.crew_signal): clear
## from CLEAR_FROM up, scrambled more and more below it, and only carrier hiss under
## NO_CARRIER_BELOW (garble()).

## The voices on the channel whose names are tinted when a line says them (tint_names), and
## who are met (Progress.MET_CREW) when they speak: SRV-7's crew, and MOSS the trader
## (MossCarrier), who calls in on his visits.
const REGULARS: Array[String] = ["FOREMAN", "DALLA", "BEX", "OLLO", "MOSS"]
## How many lines the log keeps, the one on air included.
const HISTORY := 4
const MAX_PENDING := 16
## Signal at or above this reads clean.
const CLEAR_FROM := 0.7
## Below this nothing gets through: a row reads NO_CARRIER.
const NO_CARRIER_BELOW := 0.06
## The most of a line the noise eats, just above NO_CARRIER_BELOW.
const MAX_SCRAMBLE := 0.85
const NO_CARRIER := "- - -  NO CARRIER  - - -"

## {line: RadioLine, vars: Dictionary} on air, or empty.
var current: Dictionary = {}
## The lines said, oldest first, the one on air last. At most HISTORY.
var history: Array[Dictionary] = []
var _pending: Array[Dictionary] = []

enum Push { STARTED, QUEUED, FULL }

## Queues `line`: STARTED when it goes straight on air (nothing was playing), QUEUED behind
## what is, FULL (dropped) when MAX_PENDING lines already wait or there is no line.
func push(line: RadioLine, vars: Dictionary = {}) -> Push:
	if line == null or not has_room():
		return Push.FULL
	_pending.append({"line": line, "vars": vars})
	if current.is_empty():
		_next()
		return Push.STARTED
	return Push.QUEUED

## Whether `count` more lines fit in the queue.
func has_room(count := 1) -> bool:
	return _pending.size() + count <= MAX_PENDING

## The line on air is done: the next one goes on, or the channel goes quiet (null).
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

## The lines waiting, next first ({line, vars}). A copy.
func pending() -> Array[Dictionary]:
	return _pending.duplicate()

## Quiet, and the log's history gone with it.
## Drops what `callsign` still has waiting.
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

## How much of a line the noise eats at `signal_strength`: 0 when clear, rising to
## MAX_SCRAMBLE just above NO_CARRIER_BELOW.
static func scramble_share(signal_strength: float) -> float:
	if signal_strength >= CLEAR_FROM:
		return 0.0
	return clampf((CLEAR_FROM - signal_strength) / CLEAR_FROM, 0.0, 1.0) * MAX_SCRAMBLE

## `text` as it comes through at `signal_strength` (0-1): whole when clear, each non-space
## character swapped for line noise with the chance scramble_share() gives, and only
## NO_CARRIER when nothing gets through. The noise rolls on `rng`, the log's own: never
## RNG.rng, which rolls gameplay.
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

## `text` as BBCode with every crew member's name in their own colour, but for `speaker`'s
## own. Expects text already escaped for BBCode.
static func tint_names(text: String, speaker := "") -> String:
	var out := text
	for who in REGULARS:
		if who == speaker.to_upper():
			continue
		var regex := RegEx.create_from_string("(?i)\\b%s\\b" % who)
		out = regex.sub(out, "[color=#%s]$0[/color]" % Colors.hex(callsign_color(who)), true)
	return out

## The colour a callsign is tinted in the log: each regular has their own.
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
		"MOSS":  # green for the greenhouse
			return Colors.SIGNAL_GREEN
		"NEW HAND":  # the pilot, at roll call (CrewLines.PILOT)
			return Colors.CREAM
	return Colors.TEXT_SECONDARY
