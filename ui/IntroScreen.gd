extends Control
class_name IntroScreen

## The first thing a new game shows, before the boot terminal: a few lines typed out on
## an empty terminal, with a block cursor blinking after them. It holds on the
## finished text until the player presses ENTER.
##
## Where you are and that the work starts now: the ship, the system's edge, the shift, in
## the flat voice of a duty roster.

const LINES: Array[String] = [
	"SALVAGE AND RECOVERY VESSEL " + Names.STATION_FULL,
	"OUTER RIM OF THE KSD-78 SYSTEM",
	"YOUR FIRST SHIFT BEGINS",
]

const SEPARATOR := "\n"
const CURSOR_HZ := 1.6

## The beat: the cursor blinks on its own before each line is typed. After a line it
## rests where it stopped, then drops to the next line and waits there again.
const LEAD_IN := 1.6
const LINE_END_PAUSE := 0.35
const LINE_BEAT := 0.7
const CHARS_PER_SEC := 26.0
## Once the text is up, the way on shows, dim, after a moment.
const PROMPT := "PRESS ENTER"
const PROMPT_DELAY := 1.0
const PROMPT_FADE := 0.6
## Punctuation holds the typing for a moment, like whoever is typing thought about it.
const COMMA_PAUSE := 0.18
## ENTER that started the game mustn't also skip the typing.
const SKIP_GUARD := 0.35

signal finished

var _text: Label = null
var _prompt: Label = null
var _cursor: ColorRect = null
var _elapsed := 0.0
var _playing := false
var _done := false
## Characters typed as of the last render, so each new one ticks.
var _shown_len := 0
## Lines the cursor has reached as of the last render, so each drop sounds once.
var _lines_shown := 0
## Wobbles each key tick's pitch. The screen's own, so the shared RNG.rng's rolls stay put.
var _key_rng := RandomNumberGenerator.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # the game is paused at the menu
	_build()
	visible = false

## Types the lines out and returns once the player presses ENTER on them.
func play() -> void:
	_elapsed = 0.0
	_done = false
	_shown_len = 0
	_lines_shown = 1  # the cursor starts on the first line: only drops sound
	_playing = true
	visible = true
	_render()
	await finished
	_playing = false
	visible = false

## When each line shows up (the cursor dropping onto it) and when its typing starts.
static func _schedule() -> Array[Vector2]:
	var out: Array[Vector2] = []
	var appear := 0.0
	for i in LINES.size():
		var start := appear + (LEAD_IN if i == 0 else LINE_BEAT)
		out.append(Vector2(appear, start))
		appear = start + _type_time(LINES[i]) + LINE_END_PAUSE
	return out

## When the last character is down, with nothing skipped.
static func typed_by() -> float:
	var last := _schedule()[-1]
	return last.y + _type_time(LINES[-1])

func _process(delta: float) -> void:
	if not _playing:
		return
	_elapsed += delta
	_render()
	if _done:
		_playing = false
		finished.emit()

## CONFIRM (or ACTION / BACK) while it types finishes the text at once; again on the finished text moves on.
func _input(event: InputEvent) -> void:
	if not _playing or _elapsed < SKIP_GUARD:
		return
	if not (event.is_action_pressed(&"menu_accept") or event.is_action_pressed(&"menu_back") \
			or event.is_action_pressed(&"action")):
		return
	get_viewport().set_input_as_handled()
	if _elapsed < typed_by():
		_elapsed = typed_by()
		# The rest lands at once, without a tick or a line drop for it
		_lines_shown = LINES.size()
	else:
		_done = true

# --- Layout ------------------------------------------------------------------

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

	# A line's height between the lines, and all of them laid out from the start, so the block
	# never recentres as it grows
	_text = TerminalScreen.text(SEPARATOR.join(LINES))
	_text.add_theme_constant_override("line_spacing", int(TerminalScreen.CELL.y))
	_text.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	page.add_child(_text)
	_cursor = ColorRect.new()
	_cursor.color = Colors.TERM_HIGH
	_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor.size = TerminalScreen.CELL
	_text.add_child(_cursor)

	_prompt = TerminalScreen.text(PROMPT, Colors.TERM_DIM, TerminalScreen.SMALL)
	_prompt.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_prompt.offset_top = TerminalScreen.CELL.y * -2.5 - TerminalScreen.FOOT
	_prompt.offset_bottom = _prompt.offset_top + TerminalScreen.CELL.y
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_prompt)
	_prompt.theme = TerminalScreen.terminal_theme()

# --- Typing ------------------------------------------------------------------

## How long a line takes to type, pauses included.
static func _type_time(line: String) -> float:
	return line.length() / CHARS_PER_SEC + _pauses_in(line, line.length())

## Punctuation pauses among the first `count` characters of `line`.
static func _pauses_in(line: String, count: int) -> float:
	var t := 0.0
	for i in mini(count, line.length()):
		if line[i] in [",", ".", ";", ":"] and i < line.length() - 1:
			t += COMMA_PAUSE
	return t

## How many characters of `line` are on screen `t` seconds after it started typing.
static func _typed(line: String, t: float) -> int:
	var shown := 0
	var clock := 0.0
	while shown < line.length():
		clock += 1.0 / CHARS_PER_SEC
		if clock > t + 0.0001:  # summed steps drift from _type_time's product on a long line
			break
		shown += 1
		if line[shown - 1] in [",", ".", ";", ":"] and shown < line.length():
			clock += COMMA_PAUSE
	return shown

## The text as it stands `elapsed` seconds in: finished lines, the one being typed or
## waited on (empty until its typing starts), and nothing after. Plain text, so tests
## can read it.
static func text_at(elapsed: float) -> String:
	var out := PackedStringArray()
	var schedule := _schedule()
	for i in LINES.size():
		if elapsed < schedule[i].x:
			break
		var line: String = LINES[i]
		out.append(line.substr(0, _typed(line, elapsed - schedule[i].y)))
	return SEPARATOR.join(out)

func _render() -> void:
	var shown := text_at(_elapsed)
	# A skip lands past the typing and stays quiet
	if shown.length() > _shown_len and _is_typing(_elapsed):
		Sfx.play("intro_key", _key_rng.randf())
	_shown_len = shown.length()
	# The cursor dropping onto the next line, not the first line's lead-in
	var lines := shown.count(SEPARATOR) + 1
	if lines > _lines_shown:
		Sfx.play("intro_line")
	_lines_shown = lines
	_text.visible_characters = shown.length()
	# Solid while it types and blinking while it waits, like a real one
	_cursor.visible = _is_typing(_elapsed) or fmod(_elapsed * CURSOR_HZ, 1.0) < 0.55
	var line := shown.get_slice(SEPARATOR, lines - 1)
	_cursor.position = Vector2(line.length() * TerminalScreen.CELL.x, (lines - 1) * TerminalScreen.CELL.y * 2.0)

	var since := _elapsed - typed_by() - PROMPT_DELAY
	_prompt.modulate.a = clampf(since / PROMPT_FADE, 0.0, 1.0)

static func _is_typing(elapsed: float) -> bool:
	var schedule := _schedule()
	for i in LINES.size():
		var t := elapsed - schedule[i].y
		if t >= 0.0 and t < _type_time(LINES[i]):
			return true
	return false
