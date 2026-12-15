class_name ServiceLock
extends Control

## The manual's service lock (Manual.KEY): a terminal window over the MANUAL tab, for the page
## that is `locked`. The Foreman's hint, a KEY> line, and what the pilot has found to build the
## key from, in two columns (Manual.key_columns), WORDS and NUMBERS, then DEL / CLEAR / CANCEL /
## SUBMIT. CONFIRM on a word or number adds it to the line, on an action does it.
## DEL (menu_clear) also takes the last pick off from anywhere, and BACK closes the window.
##
## A wrong key says so and empties the line, nothing more. The right one is `accepted`, and from
## then the window only stands there to be taken away: that, and what the key clears, is the
## owner's to do (ManualTab, UnlockShow). Takes keys only through `handle_action`.

signal accepted
## Put away, by CANCEL or BACK, with nothing let in.
signal closed

const ACTIONS: Array[String] = ["DEL", "CLEAR", "CANCEL", "SUBMIT"]
## The column the actions are, after WORDS (0) and NUMBERS (1).
const ACTION_ROW := 2
const WIDTH := 680.0
const PAD := 20.0
const REJECTED := "KEY REJECTED."

var _columns: Array = [[], []]
var _col := 0
var _row := 0
var _picked: Array[String] = []
var _message := ""

var _body: VBoxContainer
var _key: Label
var _said: Label
var _shade: ColorRect
var _window: PanelContainer
## The right key is in, and the window is going (UnlockShow works it).
var _going := false


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var shade := ColorRect.new()
	shade.color = Colors.MODAL_DIM
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_shade = shade
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var window := PanelContainer.new()
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.custom_minimum_size.x = WIDTH
	var frame := TerminalScreen.fill(Color.BLACK)
	frame.border_color = Colors.TERM
	frame.set_border_width_all(int(TerminalScreen.RULE))
	window.add_theme_stylebox_override("panel", frame)
	center.add_child(window)
	_window = window
	var inside := TerminalScreen.column()
	window.add_child(inside)
	var bar := PanelContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ground := TerminalScreen.fill(Colors.TERM)
	ground.content_margin_left = PAD / 2.0
	ground.content_margin_right = PAD / 2.0
	bar.add_theme_stylebox_override("panel", ground)
	bar.add_child(TerminalScreen.text("DEBA SERVICE LOCK  ·  SECTION %s" % Manual.REGULATOR, Colors.TERM_INK, TerminalScreen.SMALL))
	inside.add_child(bar)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, int(PAD))
	inside.add_child(margin)
	_body = TerminalScreen.column(10)
	margin.add_child(_body)


## Up, on what the pilot has found so far: [words, numbers]. The line starts empty.
func open(columns: Array) -> void:
	_columns = columns
	_col = 0
	_row = 0
	_picked.clear()
	_message = ""
	_going = false
	_shade.modulate.a = 1.0
	_window.visible = true
	_window.scale = Vector2.ONE
	visible = true
	_redraw()


func close() -> void:
	visible = false


func is_open() -> bool:
	return visible and not _going


## Where the key is typed, the message goes and the window is, on the screen.
func key_rect() -> Rect2:
	return Rect2(_key.global_position, Vector2(typed().length() * TerminalScreen.READ / 2.0, TerminalScreen.READ))


func message_at() -> Vector2:
	return _said.global_position


func window_rect() -> Rect2:
	return _window.get_global_rect()


## The window `amount` (0..1) of the way shut to a line.
func shut(amount: float) -> void:
	_window.pivot_offset = _window.size / 2.0
	_window.scale = Vector2(1.0, 1.0).lerp(Vector2(920.0 / WIDTH, 3.0 / maxf(_window.size.y, 3.0)), amount)


## The window is gone and the shade behind it going: `left` of it, 0..1. Closes when it's gone.
func lift(left: float) -> void:
	_window.visible = false
	_shade.modulate.a = left
	if left < 0.02:
		close()


## What the KEY> line reads.
func typed() -> String:
	return "".join(_picked)


## The REJECTED line, or "".
func message() -> String:
	return _message


## Where the cursor is: [column, row], column 2 the actions.
func cursor() -> Vector2i:
	return Vector2i(_col, _row)


func hint() -> String:
	return "%s MOVE   %s PICK   %s ERASE   %s CLOSE" % ["D-PAD" if Controls.using_pad else "ARROWS",
		Controls.label(&"menu_accept"), Controls.label(&"menu_clear"), Controls.label(&"menu_back")]


## Takes every action while it is up.
func handle_action(action: StringName) -> bool:
	if not is_open():
		return false
	match action:
		&"menu_up", &"menu_down", &"menu_left", &"menu_right":
			_move(action)
			Sfx.play("ui_move")
		&"menu_accept":
			_choose()
			return true
		&"menu_clear":
			_picked.pop_back()
			_message = ""
		&"menu_back":
			_cancel()
			return true
	_redraw()
	return true


## Picks `what` (a word or a number on offer) as CONFIRM on it would: for tests and the mouse.
func pick(what: String) -> void:
	for c in 2:
		var at: int = _columns[c].find(what)
		if at >= 0:
			_col = c
			_row = at
			_choose()
			return


## Does action `name` (DEL, CLEAR, CANCEL, SUBMIT) as CONFIRM on it would.
func act(name: String) -> void:
	_col = ACTION_ROW
	_row = ACTIONS.find(name)
	_choose()


func _length(col: int) -> int:
	return ACTIONS.size() if col == ACTION_ROW else _columns[col].size()


## UP and DOWN go through a column and off its foot to the actions under it; LEFT and RIGHT
## between the columns, and along the actions.
func _move(action: StringName) -> void:
	if _col == ACTION_ROW:
		match action:
			&"menu_left":
				_row = maxi(0, _row - 1)
			&"menu_right":
				_row = mini(ACTIONS.size() - 1, _row + 1)
			&"menu_up":
				_col = 0 if _row < ACTIONS.size() / 2 or _length(1) == 0 else 1
				_row = maxi(0, _length(_col) - 1)
		return
	match action:
		&"menu_up":
			_row = maxi(0, _row - 1)
		&"menu_down":
			if _row >= _length(_col) - 1:
				_row = 0 if _col == 0 else ACTIONS.size() - 1
				_col = ACTION_ROW
			else:
				_row += 1
		&"menu_left", &"menu_right":
			var to := 1 - _col
			if _length(to) > 0:
				_col = to
				_row = mini(_row, _length(to) - 1)


func _choose() -> void:
	if _col != ACTION_ROW:
		if _picked.size() < Manual.KEY_ROOM:
			_picked.append(_columns[_col][_row])
			_message = ""
			Sfx.play("ui_select")
		else:
			Sfx.play("ui_deny")
		_redraw()
		return
	match ACTIONS[_row]:
		"DEL":
			_picked.pop_back()
			_message = ""
			Sfx.play("ui_select")
		"CLEAR":
			_picked.clear()
			_message = ""
			Sfx.play("ui_select")
		"CANCEL":
			_cancel()
			return
		"SUBMIT":
			if Manual.fits(_picked):
				_going = true
				accepted.emit()
				return
			if not _picked.is_empty():
				_message = REJECTED
				_picked.clear()
				Sfx.play("ui_deny")
	_redraw()


func _cancel() -> void:
	Sfx.play("ui_back")
	close()
	closed.emit()


func _redraw() -> void:
	# Hidden and freed in place, not taken out: a click on a row may still be under way, and a
	# row out of the tree but not yet freed is an orphan
	for c in _body.get_children():
		c.visible = false
		c.queue_free()
	var hint := HBoxContainer.new()
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_constant_override("separation", int(TerminalScreen.CELL.x / 2.0))
	hint.add_child(TerminalScreen.text("KEY HINT: " + Manual.KEY_HINT, Colors.TERM, TerminalScreen.SMALL))
	hint.add_child(TerminalScreen.text("— " + Manual.KEY_BY, Colors.TERM_DIM, TerminalScreen.SMALL))
	_body.add_child(hint)
	var line := PanelContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := TerminalScreen.fill(Color.BLACK)
	box.border_color = Colors.TERM_DIM
	box.set_border_width_all(int(TerminalScreen.RULE))
	box.content_margin_left = PAD / 2.0
	box.content_margin_right = PAD / 2.0
	box.content_margin_top = 4.0
	box.content_margin_bottom = 4.0
	line.add_theme_stylebox_override("panel", box)
	var typed_row := HBoxContainer.new()
	typed_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	typed_row.add_theme_constant_override("separation", 0)
	typed_row.add_child(TerminalScreen.text("KEY> ", Colors.TERM_DIM, TerminalScreen.READ))
	_key = TerminalScreen.text(typed(), Colors.TERM_HIGH, TerminalScreen.READ)
	typed_row.add_child(_key)
	line.add_child(typed_row)
	_body.add_child(line)
	TerminalCursor.put(_key)
	_said = TerminalScreen.text(_message, Colors.DANGER, TerminalScreen.SMALL)
	_body.add_child(_said)
	var lists := HBoxContainer.new()
	lists.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lists.add_theme_constant_override("separation", int(PAD))
	for c in 2:
		var col := TerminalScreen.column(2)
		col.add_child(TerminalScreen.text("WORDS" if c == 0 else "NUMBERS", Colors.TERM_DIM, TerminalScreen.SMALL))
		col.add_child(TerminalScreen.rule())
		for r in _columns[c].size():
			var what: String = _columns[c][r]
			var row := TerminalScreen.row(what, "", c == _col and r == _row, {"size": TerminalScreen.SMALL, "color": Colors.TERM})
			col.add_child(TerminalScreen.clickable(row, pick.bind(what)))
		lists.add_child(col)
	_body.add_child(lists)
	var acts := HBoxContainer.new()
	acts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	acts.add_theme_constant_override("separation", int(PAD / 2.0))
	for i in ACTIONS.size():
		acts.add_child(TerminalScreen.clickable(_button(ACTIONS[i], _col == ACTION_ROW and _row == i), act.bind(ACTIONS[i])))
	_body.add_child(acts)


## An action: boxed, filled while the cursor is on it.
func _button(what: String, picked: bool) -> Control:
	var b := PanelContainer.new()
	var style := TerminalScreen.fill(Colors.TERM if picked else Color.TRANSPARENT)
	style.border_color = Colors.TERM if picked else Colors.TERM_DIM
	style.set_border_width_all(int(TerminalScreen.RULE))
	style.content_margin_left = PAD / 2.0
	style.content_margin_right = PAD / 2.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	b.add_theme_stylebox_override("panel", style)
	b.add_child(TerminalScreen.text(what, Colors.TERM_INK if picked else Colors.TERM, TerminalScreen.SMALL))
	return b
