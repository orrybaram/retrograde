class_name RadioLine
extends Resource

enum Kind { ROBOT, CREW }

const KEY_EDGE := "\u00a0"
const MIN_READ_TIME := 3.0
const MAX_READ_TIME := 9.0
const READ_SECONDS_PER_CHAR := 0.06

@export var speaker: String = ""
@export var kind: Kind = Kind.ROBOT
@export var callsign: String = ""
@export_multiline var text: String = ""
@export var expression: StringName = &"neutral"
@export var glitch: bool = false
@export var garbled: bool = false
@export var confirm: String = ""
var read_scale: float = 1.0

static func make(line_text: String, face: StringName = &"neutral", glitchy: bool = false, confirm_label: String = "") -> RadioLine:
	var line := RadioLine.new()
	line.text = line_text
	line.expression = face
	line.glitch = glitchy
	line.confirm = confirm_label
	return line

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
			return callsign if callsign != "" else Loc.t(&"RADIO_SPEAKER_CREW")
	return speaker if speaker != "" else RobotRadio.SPEAKER_NAME

func display_text(vars: Dictionary = {}, mark_keys := false) -> String:
	var filled := _fill(text, vars, KEY_EDGE if mark_keys else "")
	return scramble(filled) if garbled else filled

static func scramble(source: String) -> String:
	var out := ""
	for i in source.length():
		var c := source[i]
		out += c if c in [" ", "\n", KEY_EDGE] else RobotFaces.GLITCH_CHARS[randi() % RobotFaces.GLITCH_CHARS.length()]
	return out

func confirm_text(vars: Dictionary = {}) -> String:
	return _fill(confirm, vars)

static func fill(template: String, vars: Dictionary = {}) -> String:
	return _fill(template, vars)

static func _fill(template: String, vars: Dictionary, edge := "") -> String:
	var resolved := Loc.t(template)
	var regex := RegEx.create_from_string("\\{key:([a-z_]+)(?:\\|([a-z_]+))?\\}")
	var out := resolved
	for m in regex.search_all(resolved):
		var key: String = Controls.label(m.get_string(1)) if m.get_string(2) == "" \
			else Controls.shared_label(m.get_string(1), m.get_string(2))
		out = out.replace(m.get_string(), edge + key + edge)
	return out.format(vars) if not vars.is_empty() else out

func read_time(vars: Dictionary = {}) -> float:
	return clampf(1.5 + display_text(vars).length() * READ_SECONDS_PER_CHAR, MIN_READ_TIME, MAX_READ_TIME) * read_scale
