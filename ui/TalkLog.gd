extends Control
class_name TalkLog

## A conversation told the way a text adventure tells it, in a terminal: lines of scene
## (PROSE, in gray), someone talking (SPEECH, their callsign in its crew colour on the first of
## their lines in a row), what the pilot said (YOU, "> ..."), and small notes (NOTE). A word
## that matters is written *like this* and shows bold and blue (`marked`, `unmarked`). Lines type out one after another (`write`, queued);
## a numbered list of replies (`offer`) comes up under the last of them once they are done.
## The pilot picks one with UP/DOWN or its number and ENTER (`chosen`). While lines are still
## typing, ENTER held hurries them and a tap finishes them (TextHurry).
##
## It keeps to a column (TerminalScreen.READ_WIDTH), the replies and all, and reads from the top
## of the page down, the replies at the foot. Everything before the
## pilot's last reply is faded, so the exchange going on now reads bright, and goes once there
## is no room for it. An exchange too long for one page stops when the page is full (`is_paused`)
## until ENTER turns it, so nothing scrolls away unread. A call that takes the pilot elsewhere
## leaves the last lines up long enough to read first (`then_after_reading`).
## Takes keys only through `handle`, which its owner calls. Whoever owns it answers the
## replies: a TraderPage, or any other character with something to say.

enum Kind { PROSE, SPEECH, YOU, NOTE }

## How fast a line types out.
const CHARS_PER_SEC := 120.0
## The beat after a line has typed out before the next one starts, by Kind.
const PAUSE := {Kind.PROSE: 0.3, Kind.SPEECH: 0.2, Kind.YOU: 0.0, Kind.NOTE: 0.1}
## Between one line and the next.
const LINE_GAP := 10
## Clear of the bar over the page, and of the rule under it.
const TOP := 20.0
const BOTTOM := 10.0
## How long the last lines stay before a call that waits for them to be read: so long a
## character, and at least this.
const READ_PER_CHAR := 0.018
const READ_LEAST := 1.6
## A character of the talk, and of the replies.
const CELL := Vector2(TerminalScreen.READ / 2.0, TerminalScreen.READ)
## The space, with a rule across it, above a reply that stands apart.
const APART_GAP := 20.0
## How bright the lines before the pilot's last reply are.
const OLD_ALPHA := 0.5

## The pilot took reply `index` (of the last `offer`).
signal chosen(index: int)
## Typing started or finished, the replies came or went, or the cursor moved: the foot of the
## screen (`message`, the key hint) may have changed.
signal changed

var _lines: VBoxContainer
var _choices: VBoxContainer
## Lines (and calls, {"fn": Callable}) waiting their turn.
var _queue: Array[Dictionary] = []
var _typing: RichTextLabel = null
var _typed := 0.0
var _wait := 0.0
var _hurry := TextHurry.new()
var _cursor: TerminalCursor = null
## The page is full and what is left of the exchange waits for ENTER.
var _paused := false
## Left of the time the last lines are given to be read, before the call waiting on it.
var _reading := 0.0
## Nothing types yet: the page is still coming up (its owner sets it).
var held := false:
	set(value):
		if held == value:
			return
		held = value
		set_process(busy())
		changed.emit()
## The replies waiting for the lines to finish, and the ones up now.
var _offer: Array[Dictionary] = []
var _offer_at := 0
var _shown: Array[Dictionary] = []
var _sel := 0
## Everything written, as [kind, who, text], for asking what was said.
var _said: Array = []


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true  # a line settling into its height never shows past the page
	_lines = TerminalScreen.column(LINE_GAP)
	add_child(_lines)
	_choices = TerminalScreen.column()
	add_child(_choices)
	_lines.minimum_size_changed.connect(_layout)
	_choices.minimum_size_changed.connect(_layout)
	resized.connect(_layout)
	set_process(false)


## Queue a line of `kind`; `who` is the speaker's callsign for SPEECH.
func write(kind: Kind, text: String, who := "") -> void:
	_queue.append({"kind": kind, "text": text, "who": who})
	_clear_choices()
	set_process(true)
	changed.emit()


## Queue `lines`, each [who, text]: "" for scene, a callsign for speech.
func write_all(lines: Array) -> void:
	for l in lines:
		write(Kind.PROSE if l[0] == "" else Kind.SPEECH, l[1], l[0])


## Queue a call for when the lines before it have typed out.
func then(fn: Callable) -> void:
	_queue.append({"fn": fn})
	set_process(true)


## The same, once there has been time to read those lines. A tap that finishes the typing
## doesn't cut it short; a press after that does.
func then_after_reading(fn: Callable) -> void:
	_queue.append({"fn": fn, "read": true})
	set_process(true)


## Put up `replies` once the lines have typed out, the cursor on reply `at`. Each is {"text"},
## and may be "dim" (nothing new behind it, or not to be had now), have a word at its "right", and stand "apart" under a rule.
func offer(replies: Array[Dictionary], at := 0) -> void:
	_offer = replies
	_offer_at = at
	if not busy():
		_show_choices()


## Empty it: no lines, no replies, nothing waiting.
func clear() -> void:
	_queue.clear()
	_stop_typing()
	_wait = 0.0
	_reading = 0.0
	_paused = false
	_hurry.drop()
	_offer = []
	_said.clear()
	_clear_choices()
	for c in _lines.get_children():
		_lines.remove_child(c)
		c.queue_free()
	set_process(false)


## Whether lines are still typing out or waiting.
func busy() -> bool:
	return _typing != null or _wait > 0.0 or not _queue.is_empty()


## Whether the page is full, and the rest of the exchange waits for ENTER.
func is_paused() -> bool:
	return _paused


## Whether the last lines are up to be read before something waiting on them happens.
func is_reading() -> bool:
	return _reading > 0.0


## Finish every waiting line at once, past any full page.
func skip() -> void:
	while busy():
		_finish_page()
		if _paused:
			_turn()
		elif is_reading():
			_read()


## Finish the lines that fit on the page.
func _finish_page() -> void:
	_stop_typing()
	_wait = 0.0
	while not _queue.is_empty() and not _paused and not is_reading():
		_next()
		_stop_typing()
	if not _paused and not is_reading():
		set_process(false)
		_done()


## The last lines have been read: on with the call that was waiting.
func _read() -> void:
	_reading = 0.0
	_hurry.drop()
	_next()
	if not busy():
		set_process(false)
		_done()


## How long what has been said since the pilot last spoke takes to read.
func _reading_time() -> float:
	var chars := 0
	for i in range(_said.size() - 1, -1, -1):
		if _said[i][0] == Kind.YOU:
			break
		chars += (_said[i][2] as String).length()
	return maxf(READ_LEAST, chars * READ_PER_CHAR)


## On with an exchange too long for the page: what was read makes room.
func _turn() -> void:
	_paused = false
	set_old()
	set_process(true)
	changed.emit()


## Everything said so far is over with: faded, and free to go when room is needed.
func set_old() -> void:
	for c in _lines.get_children():
		c.set_meta("old", true)
		(c as CanvasItem).modulate.a = OLD_ALPHA


func _stop_typing() -> void:
	if _typing:
		_typing.visible_characters = -1
		_typing = null
	if is_instance_valid(_cursor):
		_cursor.queue_free()
	_cursor = null


## What the foot of the screen says under it: that there is more, or that it is the pilot's turn.
func message() -> String:
	if _paused:
		return "MORE"
	return "READY" if not _shown.is_empty() else ""


## The key hint, with ESC doing `back_verb` and ENTER `accept_verb` once there are replies.
func hint(accept_verb: String, back_verb: String) -> String:
	if held and busy():
		return ""
	if _paused:
		return "%s READ ON" % Controls.label(&"menu_accept")
	if is_reading():
		return "%s NOW" % Controls.label(&"menu_accept")
	if busy():
		return TextHurry.hint()
	return Controls.menu_hint(accept_verb, back_verb)


## The replies up now, as their text.
func replies() -> PackedStringArray:
	var out := PackedStringArray()
	for r in _shown:
		out.append(r["text"])
	return out


## The ones of them that are dim.
func dimmed() -> PackedStringArray:
	var out := PackedStringArray()
	for r in _shown:
		if r.get("dim", false):
			out.append(r["text"])
	return out


## Which reply the cursor is on (-1 with none up).
func selected() -> int:
	return _sel if not _shown.is_empty() else -1


## Everything said so far, one line each (speech as "MOSS: ...").
func transcript() -> PackedStringArray:
	var out := PackedStringArray()
	for s in _said:
		out.append(("%s: %s" % [s[1], s[2]]) if s[0] == Kind.SPEECH else ("> " + s[2] if s[0] == Kind.YOU else s[2]))
	return out


## The last thing `who` said ("" if nothing yet).
func last_said(who: String) -> String:
	for i in range(_said.size() - 1, -1, -1):
		if _said[i][0] == Kind.SPEECH and _said[i][1] == who:
			return _said[i][2]
	return ""


## The keys: ENTER skips while typing; with replies up, UP/DOWN, a number or ENTER picks.
## Returns whether it took the event.
func handle(event: InputEvent) -> bool:
	var act := Controls.menu_action(event)
	var taken := act == &"menu_accept"
	if busy():
		if TextHurry.is_press(event):
			if _paused:
				_turn()
			elif is_reading():
				_read()
			else:
				_hurry.press()
			return true
		if taken:
			return true  # the key, still down
		return act == &"menu_up" or act == &"menu_down"
	if _shown.is_empty():
		return false
	match act:
		&"menu_up", &"menu_down":
			_sel = (_sel + (1 if act == &"menu_down" else -1) + _shown.size()) % _shown.size()
			Sfx.play("ui_move")
			_draw_choices()
			changed.emit()
			return true
		&"menu_accept":
			if not event.is_echo():  # held since the text was typing: only a fresh press picks
				_choose(_sel)
			return true
	if event.is_action_pressed(&"action"):
		_choose(_sel)
		return true
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode >= KEY_1 and key.keycode <= KEY_9:
		var i := key.keycode - KEY_1
		if i < _shown.size():
			_choose(i)
			return true
	return false


func _choose(i: int) -> void:
	Sfx.play("ui_select")
	_clear_choices()
	chosen.emit(i)


func _process(delta: float) -> void:
	if _paused or held:
		return
	if is_reading():
		_reading -= delta
		if not is_reading():
			_read()
		return
	if _hurry.tapped():
		_finish_page()
		return
	if _typing:
		var total := _typing.get_total_character_count()
		_typed += _hurry.rate(Settings.typing(CHARS_PER_SEC)) * delta
		_typing.visible_characters = mini(total, int(_typed))
		if _typed >= total:
			_wait = PAUSE[_typing.get_meta("kind")] / maxf(Settings.typing(1.0), TextHurry.TIMES if _hurry.held() else 1.0)
			_stop_typing()
			if _wait <= 0.0 and _queue.is_empty():
				_done()
		return
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0 and _queue.is_empty():
			_wait = 0.0
			_done()
		return
	if not _queue.is_empty():
		_next()
		if _queue.is_empty() and _typing == null:
			_done()
	if not busy():
		set_process(false)


## The next thing waiting: a call made, or a line put on the page to type, unless the page is
## full of what hasn't been read yet (`_paused`).
func _next() -> void:
	var e: Dictionary = _queue.front()
	if e.has("fn"):
		if e.get("read", false):
			e["read"] = false
			_reading = _reading_time()
			_hurry.drop()
			changed.emit()
			return
		_queue.pop_front()
		e["fn"].call()
		return
	var l := _line(e)
	var room := size.y - TOP - BOTTOM
	# The last line shares the page with the replies coming up under it
	if _queue.size() == 1:
		room -= _offer_height()
	if is_visible_in_tree() and size.x > 0.0 and not _make_room(_height(l) + LINE_GAP, room, e["kind"] == Kind.YOU):
		l.free()
		_paused = true
		_hurry.drop()
		changed.emit()
		return
	_queue.pop_front()
	_add(e, l)


func _done() -> void:
	_hurry.drop()
	if not _offer.is_empty():
		_show_choices()
	changed.emit()


## Lets lines from before the pilot's last reply go, oldest first, until `height` more fits in
## `room`. False if only the exchange going on is left and it still doesn't. `fresh`: what is
## coming starts a new exchange, so everything up is old.
func _make_room(height: float, room: float, fresh: bool) -> bool:
	var up := _lines.get_children()
	if up.is_empty():
		return true
	var used := 0.0
	for l in up:
		used += _height(l) + LINE_GAP
	var gone: Array[Node] = []
	for l in up:
		if used + height - LINE_GAP <= room:
			break
		if not fresh and not l.has_meta("old"):
			return false
		used -= _height(l) + LINE_GAP
		gone.append(l)
	_drop_lines(gone)
	return true


func _drop_lines(which: Array[Node]) -> void:
	for l in which:
		_lines.remove_child(l)
		l.queue_free()


## How tall a line stands on the page, known before it is laid out: the font is all one width.
func _height(l: Control) -> float:
	return rows_of(l.get_meta("plain"), columns()) * CELL.y


## How many characters a line of the talk holds.
func columns() -> int:
	return int(_width() / CELL.x)


func _width() -> float:
	return minf(TerminalScreen.READ_WIDTH, size.x - TerminalScreen.CELL.x * 2.0)


## How many rows `text` wraps to at `columns` characters.
static func rows_of(text: String, columns: int) -> int:
	var rows := 1
	var at := 0
	for word in text.split(" "):
		var n := word.length()
		if at > 0 and at + n > columns:
			rows += 1
			at = 0
		at += n + 1
	return rows


func _offer_height() -> float:
	var h := float(LINE_GAP)
	for r in _offer:
		h += CELL.y * rows_of(r["text"], columns() - 2)  # its number, and the space after
		if r.get("apart", false):
			h += APART_GAP
	return h


## Whether the line over the next one is `who` still talking, so their name needn't come again.
## Not over a page turn: there the line may be gone.
func _goes_on(who: String) -> bool:
	if _lines.get_child_count() == 0:
		return false
	var over := _lines.get_child(-1)
	return over.get_meta("kind") == Kind.SPEECH and over.get_meta("who") == who and not over.has_meta("old")


## `text` as BBCode, its *marked* words bold and in Colors.TERM_KEY.
static func marked(text: String) -> String:
	var parts := TerminalScreen.plain(text).split("*")
	for i in range(1, parts.size(), 2):
		parts[i] = "[b]%s[/b]" % TerminalScreen.ink(parts[i], Colors.TERM_KEY)
	return "".join(parts)


## `text` as it reads, without the marks.
static func unmarked(text: String) -> String:
	return text.replace("*", "")


## `e` as a line for the page, not on it yet.
func _line(e: Dictionary) -> Control:
	var kind: Kind = e["kind"]
	var text: String = e["text"]
	var l := TerminalScreen.prose(TerminalScreen.READ)
	l.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING  # laid out whole as it types
	var body := marked(text)
	var bare := unmarked(text)
	match kind:
		Kind.PROSE:
			l.text = TerminalScreen.ink(body, Colors.TERM_SCENE)
		Kind.SPEECH:
			l.text = TerminalScreen.ink(body, Colors.TERM_HIGH)
			if not _goes_on(e["who"]):
				l.text = "%s  %s" % [TerminalScreen.ink(e["who"], name_color(e["who"])), l.text]
				bare = "%s  %s" % [e["who"], bare]
		Kind.YOU:
			l.text = "> %s" % TerminalScreen.ink(body, Colors.TERM_HIGH)
			bare = "> %s" % bare
		Kind.NOTE:
			l.text = TerminalScreen.ink(body, Colors.TERM_DIM)
	l.set_meta("kind", kind)
	l.set_meta("who", e["who"])
	l.set_meta("plain", bare)
	return l


## A speaker's crew colour. The Foreman's is the HUD's own mustard, which in here is the gold.
static func name_color(who: String) -> Color:
	var color := CrewChannel.callsign_color(who)
	return Colors.TERM if color == Colors.PRIMARY else color


## Puts `l` on the page, the lines before it faded when it is the pilot's, and starts it typing.
func _add(e: Dictionary, l: RichTextLabel) -> void:
	_said.append([e["kind"], e["who"], unmarked(e["text"])])
	if e["kind"] == Kind.YOU:
		set_old()
	_lines.add_child(l)
	_typing = l
	_typed = 0.0
	l.visible_characters = 0
	_cursor = TerminalCursor.put(l)
	set_process(true)


func _show_choices() -> void:
	_shown = _offer
	_offer = []
	_sel = _offer_at
	_draw_choices()


func _clear_choices() -> void:
	_shown = []
	_draw_choices()


func _draw_choices() -> void:
	for c in _choices.get_children():
		_choices.remove_child(c)
		c.queue_free()
	_choices.visible = not _shown.is_empty()
	for i in _shown.size():
		var r: Dictionary = _shown[i]
		if r.get("apart", false):
			_choices.add_child(TerminalScreen.gap(APART_GAP, true))
		_choices.add_child(TerminalScreen.row(r["text"], r.get("right", ""), i == _sel,
			{"size": TerminalScreen.READ, "number": i + 1, "dim": r.get("dim", false)}))


## The lines from the top, in from the edge; the replies along the foot, their bars a character
## wider each side so the words line up with the lines.
func _layout() -> void:
	_lines.position = Vector2(TerminalScreen.CELL.x, TOP)
	_lines.size = Vector2(_width(), 0.0)
	_choices.size = Vector2(_width() + CELL.x * 2.0, 0.0)
	_choices.position = Vector2(TerminalScreen.CELL.x - CELL.x, size.y - BOTTOM - _choices.get_combined_minimum_size().y)
