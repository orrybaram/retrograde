class_name RadioLine
extends Resource

## One line of radio chatter. `{key:<action>}` in `text` becomes that action's key
## name (e.g. "{key:thrust}" -> "UP") so hints follow the input map, and `{name}`
## is filled from the conversation's `vars`. `{key:<action>|<other>}` names the key the two
## share, if they do (Controls.shared_label).
##
## Who says it (`kind`) decides where it plays (RobotRadio.request): UNIT-7's lines in
## RadioPanel with the face, a crew member's (`callsign`) in the crew chatter log
## (CrewLog). Crew lines play while UNIT-7 sleeps.

enum Kind { ROBOT, CREW }

## Either side of a key's name in display_text(vars, true), for a log that draws keys as
## blocks (KeyCapEffect): a no-break space.
const KEY_EDGE := "\u00a0"
const MIN_READ_TIME := 3.0
const MAX_READ_TIME := 9.0
const READ_SECONDS_PER_CHAR := 0.06

## Empty means the guide robot (RobotRadio.SPEAKER_NAME).
@export var speaker: String = ""
## Whose voice: the robot (the default, every line written before the crew), or a
## crew member on the crew channel.
@export var kind: Kind = Kind.ROBOT
## A crew line's speaker, as the log's callsign column shows it (FOREMAN, DALLA, BEX, OLLO).
@export var callsign: String = ""
@export_multiline var text: String = ""
## A face name from RobotFaces.FACES.
@export var expression: StringName = &"neutral"
## Scramble the robot's face and beeps while this line plays.
@export var glitch: bool = false
## Nothing of this line survives the trip: `display_text` comes back as line
## noise of the same shape, so it types and wraps like speech but says nothing.
## `text` still holds what the robot meant, for tests and for reading the source.
@export var garbled: bool = false
## Non-empty makes this a confirm line: it shows `> <confirm>` and waits for the
## player to accept (RobotRadio.confirm). It can't be skipped or time out.
@export var confirm: String = ""
## Multiplies read_time: below 1 a line clears sooner (roll call's brisk check-ins).
var read_scale: float = 1.0

static func make(line_text: String, face: StringName = &"neutral", glitchy: bool = false, confirm_label: String = "") -> RadioLine:
	var line := RadioLine.new()
	line.text = line_text
	line.expression = face
	line.glitch = glitchy
	line.confirm = confirm_label
	return line

## One crew member's line on the crew channel.
static func crew_line(who: String, line_text: String, pace: float = 1.0) -> RadioLine:
	var line := RadioLine.new()
	line.kind = Kind.CREW
	line.callsign = who.to_upper()
	line.text = line_text
	line.read_scale = pace
	return line

func is_confirm() -> bool:
	return confirm != ""

func is_robot() -> bool:
	return kind == Kind.ROBOT

func speaker_name() -> String:
	match kind:
		Kind.CREW:
			return callsign if callsign != "" else "CREW"
	return speaker if speaker != "" else RobotRadio.SPEAKER_NAME

## `mark_keys` puts a KEY_EDGE either side of every key named.
func display_text(vars: Dictionary = {}, mark_keys := false) -> String:
	var filled := _fill(text, vars, KEY_EDGE if mark_keys else "")
	return scramble(filled) if garbled else filled

## Line noise shaped like the original: word lengths and punctuation spacing
## survive so it still reads as someone talking, and `read_time` still holds.
static func scramble(source: String) -> String:
	var out := ""
	for i in source.length():
		var c := source[i]
		out += c if c in [" ", "\n", KEY_EDGE] else RobotFaces.GLITCH_CHARS[randi() % RobotFaces.GLITCH_CHARS.length()]
	return out

func confirm_text(vars: Dictionary = {}) -> String:
	return _fill(confirm, vars)

## `template` with its `{key:<action>}` and `{name}` placeholders filled, as a line's text is.
static func fill(template: String, vars: Dictionary = {}) -> String:
	return _fill(template, vars)

static func _fill(template: String, vars: Dictionary, edge := "") -> String:
	var regex := RegEx.create_from_string("\\{key:([a-z_]+)(?:\\|([a-z_]+))?\\}")
	var out := Names.fill(template)
	for m in regex.search_all(template):
		var key: String = Controls.label(m.get_string(1)) if m.get_string(2) == "" \
			else Controls.shared_label(m.get_string(1), m.get_string(2))
		out = out.replace(m.get_string(), edge + key + edge)
	return out.format(vars) if not vars.is_empty() else out

## Seconds the finished line stays up before it auto-dismisses.
func read_time(vars: Dictionary = {}) -> float:
	return clampf(1.5 + display_text(vars).length() * READ_SECONDS_PER_CHAR, MIN_READ_TIME, MAX_READ_TIME) * read_scale
