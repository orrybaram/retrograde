class_name RadioLine
extends Resource

## One line of radio chatter. `{key:<action>}` in `text` becomes that action's key
## name (e.g. "{key:thrust}" -> "UP") so hints follow the input map, and `{name}`
## is filled from the conversation's `vars`.
##
## Who says it (`kind`) decides where it plays (RobotRadio.request): UNIT-7's lines in
## RadioPanel with the face, a crew member's (`callsign`) in the crew chatter log
## (CrewLog), and the ship computer's in the prompt strip at the top of the screen
## (ShipPromptStrip). Crew and SHIP lines play while UNIT-7 sleeps.

enum Kind { ROBOT, CREW, SHIP }

const MIN_READ_TIME := 3.0
const MAX_READ_TIME := 9.0
const READ_SECONDS_PER_CHAR := 0.06

## Empty means the guide robot (RobotRadio.SPEAKER_NAME).
@export var speaker: String = ""
## Whose voice: the robot (the default, every line written before the crew), a crew
## member on the crew channel, or the ship's own computer.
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
## A SHIP line's prompt id. Empty: the prompt times out (RobotRadio.SHIP_LINE_TIMEOUT).
## Set: it stays up until the code that asked for it clears it
## (RobotRadio.clear_prompt(prompt_id)), or a newer prompt replaces it.
@export var prompt_id: StringName = &""

static func make(line_text: String, face: StringName = &"neutral", glitchy: bool = false, confirm_label: String = "") -> RadioLine:
	var line := RadioLine.new()
	line.text = line_text
	line.expression = face
	line.glitch = glitchy
	line.confirm = confirm_label
	return line

## One crew member's line on the crew channel.
static func crew_line(who: String, line_text: String) -> RadioLine:
	var line := RadioLine.new()
	line.kind = Kind.CREW
	line.callsign = who.to_upper()
	line.text = line_text
	return line

## One line of the ship computer's, for the prompt strip.
static func ship_line(line_text: String, id: StringName = &"") -> RadioLine:
	var line := RadioLine.new()
	line.kind = Kind.SHIP
	line.text = line_text
	line.prompt_id = id
	return line

func is_confirm() -> bool:
	return confirm != ""

func is_robot() -> bool:
	return kind == Kind.ROBOT

func speaker_name() -> String:
	match kind:
		Kind.CREW:
			return callsign if callsign != "" else "CREW"
		Kind.SHIP:
			return "SHIP"
	return speaker if speaker != "" else RobotRadio.SPEAKER_NAME

func display_text(vars: Dictionary = {}) -> String:
	var filled := _fill(text, vars)
	return scramble(filled) if garbled else filled

## Line noise shaped like the original: word lengths and punctuation spacing
## survive so it still reads as someone talking, and `read_time` still holds.
static func scramble(source: String) -> String:
	var out := ""
	for i in source.length():
		var c := source[i]
		out += c if c == " " or c == "\n" else RobotFaces.GLITCH_CHARS[randi() % RobotFaces.GLITCH_CHARS.length()]
	return out

func confirm_text(vars: Dictionary = {}) -> String:
	return _fill(confirm, vars)

## `template` with its `{key:<action>}` and `{name}` placeholders filled, as a line's text is.
static func fill(template: String, vars: Dictionary = {}) -> String:
	return _fill(template, vars)

static func _fill(template: String, vars: Dictionary) -> String:
	var regex := RegEx.create_from_string("\\{key:([a-z_]+)\\}")
	var out := Names.fill(template)
	for m in regex.search_all(template):
		out = out.replace(m.get_string(), Controls.label(m.get_string(1)))
	return out.format(vars) if not vars.is_empty() else out

## Seconds the finished line stays up before it auto-dismisses.
func read_time(vars: Dictionary = {}) -> float:
	return clampf(1.5 + display_text(vars).length() * READ_SECONDS_PER_CHAR, MIN_READ_TIME, MAX_READ_TIME)
