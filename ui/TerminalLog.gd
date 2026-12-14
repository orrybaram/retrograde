class_name TerminalLog
extends VBoxContainer

## Lines a console types out one after another: SRV-7's core, a Gate, the TALLOW's computer
## (`type`, with `finished` when the last is out). ENTER held runs them, tapped finishes them
## (TextHurry), and so does ESC: the owner passes the keys on (`handle`). A log already read this session, by its
## `key`, comes up fast.

const CHARS_PER_SEC := 30.0
const SEEN_CHARS_PER_SEC := 960.0
## The beat after each line.
const LINE_GAP := 0.2

## Every line is out: true, or false if it was dropped first (`clear`, or another log).
signal finished(whole: bool)

static var _seen := {}

var _font_size: int
var _lines: Array[Dictionary] = []
var _key := ""
var _typing: RichTextLabel = null
var _shown := 0.0
var _wait := 0.0
var _busy := false
var _hurry := TextHurry.new()
var _cursor: TerminalCursor = null


func _init(font_size := TerminalScreen.LARGE) -> void:
	_font_size = font_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_process(false)


## Forget which logs have been read (a new game, a test).
static func forget() -> void:
	_seen.clear()


## Type `lines` out under nothing: each {"text", "color"}. `key` names the log, for knowing it
## again.
func type(lines: Array[Dictionary], key := "") -> void:
	clear()
	_lines = lines.duplicate()
	_key = key
	_busy = true
	set_process(true)


## `lines` all at once.
func show_all(lines: Array[Dictionary]) -> void:
	clear()
	for l in lines:
		_add(l)


func clear() -> void:
	_lines.clear()
	_typing = null
	_wait = 0.0
	_hurry.drop()
	_drop_cursor()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if _busy:
		_busy = false
		finished.emit(false)
	set_process(false)


func is_typing() -> bool:
	return _busy


## The keys while its owner is busy with it: ENTER or the action key hurries it, ESC finishes it,
## and the rest of a menu's do nothing. Returns whether it took the event.
func handle(event: InputEvent) -> bool:
	if TextHurry.is_press(event):
		press()
		return true
	var action := Controls.menu_action(event)
	if action == &"menu_back":
		finish()
	return action != &""


## ENTER went down on it.
func press() -> void:
	if _busy:
		_hurry.press()


## All of it out, now.
func finish() -> void:
	if not _busy:
		return
	if _typing:
		_typing.visible_characters = -1
		_typing = null
	while not _lines.is_empty():
		_add(_lines.pop_front())
	_end()


## How fast it types now.
func speed() -> float:
	return _hurry.rate(Settings.typing(SEEN_CHARS_PER_SEC if _key != "" and _seen.has(_key) else CHARS_PER_SEC))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _hurry.tapped():
		finish()
		return
	if _typing:
		var total := _typing.get_total_character_count()
		_shown += speed() * delta
		if int(_shown) > _typing.visible_characters:
			Sfx.play(&"type")
		_typing.visible_characters = mini(int(_shown), total)
		if _shown >= total:
			_typing.visible_characters = -1
			_typing = null
			_wait = LINE_GAP * CHARS_PER_SEC / speed()
		return
	_wait -= delta
	if _wait > 0.0:
		return
	if _lines.is_empty():
		_end()
		return
	_typing = _add(_lines.pop_front())
	_typing.visible_characters = 0
	_shown = 0.0
	_drop_cursor()
	_cursor = TerminalCursor.put(_typing)


func _end() -> void:
	_busy = false
	_hurry.drop()
	_drop_cursor()
	set_process(false)
	if _key != "":
		_seen[_key] = true
	finished.emit(true)


func _drop_cursor() -> void:
	if is_instance_valid(_cursor):
		_cursor.queue_free()
	_cursor = null


func _add(line: Dictionary) -> RichTextLabel:
	var l := TerminalScreen.prose(_font_size)
	l.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING  # laid out whole as it types
	l.add_theme_color_override("default_color", line.get("color", Colors.TERM))
	l.text = TerminalScreen.plain(line["text"])
	add_child(l)
	return l


## Every line up, without markup.
func lines() -> PackedStringArray:
	var out := PackedStringArray()
	for c in get_children():
		if c is RichTextLabel:
			out.append((c as RichTextLabel).get_parsed_text())
	return out
