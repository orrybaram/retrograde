extends Control
class_name TalkLog

## A conversation told the way a text adventure tells it, in a terminal: lines of scene
## (PROSE), someone talking (SPEECH, their callsign in its crew colour), what the pilot said
## (YOU, "> ..."), and small notes (NOTE). Lines type out one after another (`write`, queued);
## a numbered list of replies (`offer`) comes up under the last of them once they are done.
## The pilot picks one with UP/DOWN or its number and ENTER (`chosen`); ENTER while lines are
## still typing finishes them all at once (`skip`).
##
## The newest line sits at the bottom. Everything before the pilot's last reply is faded, so
## the exchange going on now reads bright, and the oldest lines go once the log is full.
## Takes keys only through `handle`, which its owner calls. Whoever owns it answers the
## replies: a TraderPage, or any other character with something to say.

enum Kind { PROSE, SPEECH, YOU, NOTE }

## How fast a line types out.
const CHARS_PER_SEC := 90.0
## The beat after a line has typed out before the next one starts, by Kind.
const PAUSE := {Kind.PROSE: 0.3, Kind.SPEECH: 0.2, Kind.YOU: 0.0, Kind.NOTE: 0.1}
const TEXT_SIZE := TerminalWindow.HEADER_SIZE
const NOTE_SIZE := TerminalWindow.SMALL_SIZE
## Between a line's rows of text, and between lines.
const LINE_SPACING := 8
const LINE_GAP := 12
## The space, with a rule across it, above a reply that stands apart.
const APART_GAP := 20.0
## How bright the lines before the pilot's last reply are.
const OLD_ALPHA := 0.4

## The pilot took reply `index` (of the last `offer`).
signal chosen(index: int)
## Typing started or finished, or the replies came or went: the key hint may have changed.
signal changed

var _col: VBoxContainer
var _lines: VBoxContainer
var _choices: VBoxContainer
## Lines (and calls, {"fn": Callable}) waiting their turn.
var _queue: Array[Dictionary] = []
var _typing: RichTextLabel = null
var _wait := 0.0
## The replies waiting for the lines to finish, and the ones up now.
var _offer: Array[Dictionary] = []
var _offer_at := 0
var _shown: Array[Dictionary] = []
var _sel := 0
## Everything written, as [kind, who, text], for asking what was said.
var _said: Array = []
## Frames left before the log checks it still fits: a new line's height is only right once its
## width has been laid out.
var _settle := 0


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true  # a line settling into its height never shows above the log
	_col = VBoxContainer.new()
	_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_col.add_theme_constant_override("separation", LINE_GAP)
	add_child(_col)
	_lines = VBoxContainer.new()
	_lines.add_theme_constant_override("separation", LINE_GAP)
	_col.add_child(_lines)
	_choices = VBoxContainer.new()
	_choices.add_theme_constant_override("separation", 2)
	_col.add_child(_choices)
	_col.minimum_size_changed.connect(_layout)
	resized.connect(_layout)
	visibility_changed.connect(_resettle)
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


## Put up `replies` once the lines have typed out, the cursor on reply `at`. Each is {"text"},
## and may be "dim", have a word at its "right", and stand "apart" under a rule.
func offer(replies: Array[Dictionary], at := 0) -> void:
	_offer = replies
	_offer_at = at
	if not busy():
		_show_choices()


## Empty it: no lines, no replies, nothing waiting.
func clear() -> void:
	_queue.clear()
	_typing = null
	_wait = 0.0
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


## Finish every waiting line at once.
func skip() -> void:
	if _typing:
		_typing.visible_characters = -1
		_typing = null
	_wait = 0.0
	while not _queue.is_empty():
		var e: Dictionary = _queue.pop_front()
		if e.has("fn"):
			e["fn"].call()
		else:
			_add(e).visible_characters = -1
	set_process(_settle > 0)
	_done()


## The replies up now, as their text.
func replies() -> PackedStringArray:
	var out := PackedStringArray()
	for r in _shown:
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
	if busy():
		if act == &"menu_accept" or event.is_action_pressed(&"action"):
			skip()
			return true
		return act == &"menu_up" or act == &"menu_down"
	if _shown.is_empty():
		return false
	match act:
		&"menu_up", &"menu_down":
			_sel = (_sel + (1 if act == &"menu_down" else -1) + _shown.size()) % _shown.size()
			Sfx.play("ui_move")
			_draw_choices()
			return true
		&"menu_accept":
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
	if _settle > 0:
		_settle -= 1
		if _settle == 0:
			_prune()
	if _typing:
		var total := _typing.get_total_character_count()
		_typing.visible_characters = mini(total, _typing.visible_characters + maxi(1, int(ceil(CHARS_PER_SEC * delta))))
		if _typing.visible_characters >= total:
			_typing.visible_characters = -1
			_wait = PAUSE[_typing.get_meta("kind")]
			_typing = null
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
		while not _queue.is_empty():
			var e: Dictionary = _queue.pop_front()
			if e.has("fn"):
				e["fn"].call()
				continue
			_typing = _add(e)
			_typing.visible_characters = 0
			return
		_done()
	if _settle == 0 and not busy():
		set_process(false)


func _done() -> void:
	if not _offer.is_empty():
		_show_choices()
	changed.emit()


## A line of `e` on the log, faded lines before it when it is the pilot's.
func _add(e: Dictionary) -> RichTextLabel:
	var kind: Kind = e["kind"]
	var text: String = e["text"]
	_said.append([kind, e["who"], RegEx.create_from_string("\\[/?[a-z]+[^\\]]*\\]").sub(text, "", true) if kind == Kind.NOTE else text])
	if kind == Kind.YOU:
		for c in _lines.get_children():
			(c as CanvasItem).modulate.a = OLD_ALPHA
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_constant_override("line_separation", LINE_SPACING)
	l.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING  # laid out whole as it types
	var font_size := NOTE_SIZE if kind == Kind.NOTE else TEXT_SIZE
	for f in ["normal_font_size", "bold_font_size"]:
		l.add_theme_font_size_override(f, font_size)
	var body := _escape(text)
	match kind:
		Kind.PROSE:
			l.text = "[color=#%s]%s[/color]" % [Colors.CREAM_SOFT.to_html(false), body]
		Kind.SPEECH:
			l.text = "[color=#%s]%s[/color]   [color=#%s]%s[/color]" % [
				CrewChannel.callsign_color(e["who"]).to_html(false), e["who"], Colors.CREAM.to_html(false), body]
		Kind.YOU:
			l.text = "[color=#%s]> %s[/color]" % [Colors.PRIMARY.to_html(false), body]
		Kind.NOTE:
			l.text = "[color=#%s]%s[/color]" % [Colors.HULL_LIGHT.to_html(false), text]
	l.set_meta("kind", kind)
	_lines.add_child(l)
	_settle = 3
	set_process(true)
	return l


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
		var dim: bool = r.get("dim", false)
		if r.get("apart", false):
			_choices.add_child(TerminalWindow.gap(APART_GAP))
		_choices.add_child(TerminalWindow.pick_row("%d.  %s" % [i + 1, r["text"]], r.get("right", ""), i == _sel, TEXT_SIZE,
			Colors.HULL_LIGHT if dim else Colors.CREAM, Colors.PRIMARY_DIM if dim else Colors.PRIMARY))


## Shown again: check it fits once its lines have been laid out.
func _resettle() -> void:
	if is_visible_in_tree():
		_settle = 3
		set_process(true)


## Keeps the newest line at the bottom of the log.
func _layout() -> void:
	_col.size = Vector2(size.x, 0.0)
	_col.position = Vector2(0.0, size.y - _col.size.y)
	# Grown past the top (a line settling into its height late): check again shortly
	if _col.size.y > size.y and _settle == 0 and is_visible_in_tree() and _lines.get_child_count() > 1:
		_settle = 2
		set_process(true)


## Lets the oldest lines go once there is no room for them, once the lines are laid out. Not
## while hidden: lines there have no width yet, and would all look far too tall.
func _prune() -> void:
	if not is_visible_in_tree():
		return
	_layout()
	while _lines.get_child_count() > 1 and _col.size.y > size.y and size.y > 0.0:
		var old := _lines.get_child(0)
		_lines.remove_child(old)
		old.free()
		_layout()


## Square brackets in `text` read as written, not as markup.
static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")
