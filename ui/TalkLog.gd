extends Control
class_name TalkLog

enum Kind { PROSE, SPEECH, YOU, NOTE }

const CHARS_PER_SEC := 120.0
const PAUSE := {Kind.PROSE: 0.3, Kind.SPEECH: 0.2, Kind.YOU: 0.0, Kind.NOTE: 0.1}
const LINE_GAP := 10
const TOP := 20.0
const BOTTOM := 10.0
const READ_BEAT := 0.35
const CELL := Vector2(TerminalScreen.READ / 2.0, TerminalScreen.READ)
const APART_GAP := 20.0
const OLD_ALPHA := 0.5

signal chosen(index: int)
signal changed

var _lines: VBoxContainer
var _choices: VBoxContainer
var _queue: Array[Dictionary] = []
var _typing: RichTextLabel = null
var _typed := 0.0
var _wait := 0.0
var _hurry := TextHurry.new()
var _cursor: TerminalCursor = null
var _paused := false
var _reading := 0.0
var held := false:
	set(value):
		if held == value:
			return
		held = value
		set_process(busy())
		changed.emit()
var _offer: Array[Dictionary] = []
var _offer_at := 0
var _shown: Array[Dictionary] = []
var _sel := 0
var _said: Array = []


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_lines = TerminalScreen.column(LINE_GAP)
	add_child(_lines)
	_choices = TerminalScreen.column()
	add_child(_choices)
	_lines.minimum_size_changed.connect(_layout)
	_choices.minimum_size_changed.connect(_layout)
	resized.connect(_layout)
	set_process(false)


func write(kind: Kind, text: String, who := "") -> void:
	_queue.append({"kind": kind, "text": Loc.t(text), "who": who})
	_clear_choices()
	set_process(true)
	changed.emit()


func write_all(lines: Array) -> void:
	for l in lines:
		write(Kind.PROSE if l[0] == "" else Kind.SPEECH, l[1], l[0])


func then(fn: Callable) -> void:
	_queue.append({"fn": fn})
	set_process(true)


func then_after_reading(fn: Callable) -> void:
	_queue.append({"fn": fn, "read": true})
	set_process(true)


func offer(replies: Array[Dictionary], at := 0) -> void:
	_offer.assign(replies.map(func(r: Dictionary) -> Dictionary: return r.merged({"text": Loc.t(r["text"])}, true)))
	_offer_at = at
	if not busy():
		_show_choices()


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


func busy() -> bool:
	return _typing != null or _wait > 0.0 or not _queue.is_empty()


func is_paused() -> bool:
	return _paused


func is_reading() -> bool:
	return _reading > 0.0


func skip() -> void:
	while busy():
		_finish_page()
		if _paused:
			_turn()
		elif is_reading():
			_read()


func _finish_page() -> void:
	_stop_typing()
	_wait = 0.0
	while not _queue.is_empty() and not _paused and not is_reading():
		_next()
		_stop_typing()
	if not _paused and not is_reading():
		set_process(false)
		_done()


func _read() -> void:
	_reading = 0.0
	_hurry.drop()
	_next()
	if not busy():
		set_process(false)
		_done()


func _turn() -> void:
	_paused = false
	set_old()
	set_process(true)
	changed.emit()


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


func message() -> String:
	if _paused:
		return Loc.t(&"COMMON_MORE")
	return Loc.t(&"COMMON_READY") if not _shown.is_empty() else ""


func hint(accept_verb: String, back_verb: String) -> String:
	if held and busy():
		return ""
	if _paused:
		return Loc.t(&"MENU_READ_ON") % Controls.label(&"menu_accept")
	if is_reading():
		return Loc.t(&"MENU_NOW") % Controls.label(&"menu_accept")
	if busy():
		return TextHurry.hint()
	return Controls.menu_hint(accept_verb, back_verb)


func replies() -> PackedStringArray:
	var out := PackedStringArray()
	for r in _shown:
		out.append(r["text"])
	return out


func dimmed() -> PackedStringArray:
	var out := PackedStringArray()
	for r in _shown:
		if r.get("dim", false):
			out.append(r["text"])
	return out


func selected() -> int:
	return _sel if not _shown.is_empty() else -1


func transcript() -> PackedStringArray:
	var out := PackedStringArray()
	for s in _said:
		out.append(("%s: %s" % [s[1], s[2]]) if s[0] == Kind.SPEECH else ("> " + s[2] if s[0] == Kind.YOU else s[2]))
	return out


func last_said(who: String) -> String:
	for i in range(_said.size() - 1, -1, -1):
		if _said[i][0] == Kind.SPEECH and _said[i][1] == who:
			return _said[i][2]
	return ""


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
			return true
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
			if not event.is_echo():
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
			var next_reads: bool = not _queue.is_empty() and _queue.front().get("read", false)
			_wait = 0.0 if next_reads else PAUSE[_typing.get_meta("kind")] / maxf(Settings.typing(1.0), TextHurry.TIMES if _hurry.held() else 1.0)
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


func _next() -> void:
	var e: Dictionary = _queue.front()
	if e.has("fn"):
		if e.get("read", false):
			e["read"] = false
			_reading = READ_BEAT
			_hurry.drop()
			changed.emit()
			return
		_queue.pop_front()
		e["fn"].call()
		return
	var l := _line(e)
	var room := size.y - TOP - BOTTOM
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


func _height(l: Control) -> float:
	return rows_of(l.get_meta("plain"), columns()) * CELL.y


func columns() -> int:
	return int(_width() / CELL.x)


func _width() -> float:
	return minf(TerminalScreen.READ_WIDTH, size.x - TerminalScreen.CELL.x * 2.0)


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
		h += CELL.y * rows_of(r["text"], columns() - 2)
		if r.get("apart", false):
			h += APART_GAP
	return h


func _goes_on(who: String) -> bool:
	if _lines.get_child_count() == 0:
		return false
	var over := _lines.get_child(-1)
	return over.get_meta("kind") == Kind.SPEECH and over.get_meta("who") == who and not over.has_meta("old")


static func marked(text: String) -> String:
	var parts := TerminalScreen.plain(text).split("*")
	for i in range(1, parts.size(), 2):
		parts[i] = "[b]%s[/b]" % TerminalScreen.ink(parts[i], Colors.TERM_KEY)
	return "".join(parts)


static func unmarked(text: String) -> String:
	return text.replace("*", "")


func _line(e: Dictionary) -> Control:
	var kind: Kind = e["kind"]
	var text: String = e["text"]
	var l := TerminalScreen.prose(TerminalScreen.READ)
	l.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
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


static func name_color(who: String) -> Color:
	var color := CrewChannel.callsign_color(who)
	return Colors.TERM if color == Colors.PRIMARY else color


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
	if is_visible_in_tree() and size.x > 0.0:
		_make_room(LINE_GAP, size.y - TOP - BOTTOM - _offer_height(), true)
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


func _layout() -> void:
	_lines.position = Vector2(TerminalScreen.CELL.x, TOP)
	_lines.size = Vector2(_width(), 0.0)
	_choices.size = Vector2(_width() + CELL.x * 2.0, 0.0)
	_choices.position = Vector2(TerminalScreen.CELL.x - CELL.x, size.y - BOTTOM - _choices.get_combined_minimum_size().y)
