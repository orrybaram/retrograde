extends Control
class_name IntroScreen

const LINES: Array[StringName] = [
	&"INTRO_SALVAGE_AND_RECOVERY_VESSEL",
	&"INTRO_OUTER_RIM_OF_THE_KSD_78",
	&"INTRO_YOUR_FIRST_SHIFT_BEGINS",
]

const SEPARATOR := "\n"
const CURSOR_HZ := 1.6

const LEAD_IN := 1.6
const LINE_END_PAUSE := 0.35
const LINE_BEAT := 0.7
const CHARS_PER_SEC := 26.0
const PROMPT := &"INTRO_PRESS_ENTER"
const PROMPT_DELAY := 1.0
const PROMPT_FADE := 0.6
const COMMA_PAUSE := 0.18
const SKIP_GUARD := 0.35

signal finished

var _text: Label = null
var _prompt: Label = null
var _cursor: ColorRect = null
var _elapsed := 0.0
var _playing := false
var _done := false
var _shown_len := 0
var _lines_shown := 0
var _key_rng := RandomNumberGenerator.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false

func play() -> void:
	_elapsed = 0.0
	_done = false
	_shown_len = 0
	_lines_shown = 1
	_playing = true
	visible = true
	_render()
	await finished
	_playing = false
	visible = false

static func lines() -> Array[String]:
	var out: Array[String] = []
	for key in LINES:
		out.append(Loc.t(key))
	return out


static func _schedule() -> Array[Vector2]:
	var out: Array[Vector2] = []
	var appear := 0.0
	for i in LINES.size():
		var start := appear + (LEAD_IN if i == 0 else LINE_BEAT)
		out.append(Vector2(appear, start))
		appear = start + _type_time(Loc.t(LINES[i])) + LINE_END_PAUSE
	return out

static func typed_by() -> float:
	var last := _schedule()[-1]
	return last.y + _type_time(Loc.t(LINES[-1]))

func _process(delta: float) -> void:
	if not _playing:
		return
	_elapsed += delta
	_render()
	if _done:
		_playing = false
		finished.emit()

func _input(event: InputEvent) -> void:
	if not _playing or _elapsed < SKIP_GUARD:
		return
	if not (event.is_action_pressed(&"menu_accept") or event.is_action_pressed(&"menu_back") \
			or event.is_action_pressed(&"action")):
		return
	get_viewport().set_input_as_handled()
	if _elapsed < typed_by():
		_elapsed = typed_by()
		_lines_shown = LINES.size()
	else:
		_done = true


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var frame := TerminalScreen.new()
	frame.hide_bar()
	frame.set_message("")
	add_child(frame)
	var page := TerminalScreen.column()
	page.alignment = BoxContainer.ALIGNMENT_CENTER
	frame.body.add_child(page)

	_text = TerminalScreen.text(SEPARATOR.join(lines()))
	_text.add_theme_constant_override("line_spacing", int(TerminalScreen.CELL.y))
	_text.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	page.add_child(_text)
	_cursor = ColorRect.new()
	_cursor.color = Colors.TERM_HIGH
	_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor.size = TerminalScreen.CELL
	_text.add_child(_cursor)

	_prompt = TerminalScreen.text(Loc.t(PROMPT), Colors.TERM_DIM, TerminalScreen.SMALL)
	_prompt.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_prompt.offset_top = TerminalScreen.CELL.y * -2.5 - TerminalScreen.FOOT
	_prompt.offset_bottom = _prompt.offset_top + TerminalScreen.CELL.y
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_prompt)
	_prompt.theme = TerminalScreen.terminal_theme()


static func _type_time(line: String) -> float:
	return line.length() / CHARS_PER_SEC + _pauses_in(line, line.length())

static func _pauses_in(line: String, count: int) -> float:
	var t := 0.0
	for i in mini(count, line.length()):
		if line[i] in [",", ".", ";", ":"] and i < line.length() - 1:
			t += COMMA_PAUSE
	return t

static func _typed(line: String, t: float) -> int:
	var shown := 0
	var clock := 0.0
	while shown < line.length():
		clock += 1.0 / CHARS_PER_SEC
		if clock > t + 0.0001:
			break
		shown += 1
		if line[shown - 1] in [",", ".", ";", ":"] and shown < line.length():
			clock += COMMA_PAUSE
	return shown

static func text_at(elapsed: float) -> String:
	var out := PackedStringArray()
	var schedule := _schedule()
	for i in LINES.size():
		if elapsed < schedule[i].x:
			break
		var line := Loc.t(LINES[i])
		out.append(line.substr(0, _typed(line, elapsed - schedule[i].y)))
	return SEPARATOR.join(out)

func _render() -> void:
	var shown := text_at(_elapsed)
	if shown.length() > _shown_len and _is_typing(_elapsed):
		Sfx.play("intro_key", _key_rng.randf())
	_shown_len = shown.length()
	var lines := shown.count(SEPARATOR) + 1
	if lines > _lines_shown:
		Sfx.play("intro_line")
	_lines_shown = lines
	_text.visible_characters = shown.length()
	_cursor.visible = _is_typing(_elapsed) or fmod(_elapsed * CURSOR_HZ, 1.0) < 0.55
	var line := shown.get_slice(SEPARATOR, lines - 1)
	_cursor.position = Vector2(line.length() * TerminalScreen.CELL.x, (lines - 1) * TerminalScreen.CELL.y * 2.0)

	var since := _elapsed - typed_by() - PROMPT_DELAY
	_prompt.modulate.a = clampf(since / PROMPT_FADE, 0.0, 1.0)

static func _is_typing(elapsed: float) -> bool:
	var schedule := _schedule()
	for i in LINES.size():
		var t := elapsed - schedule[i].y
		if t >= 0.0 and t < _type_time(Loc.t(LINES[i])):
			return true
	return false
