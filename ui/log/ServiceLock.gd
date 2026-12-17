class_name ServiceLock
extends Control

signal accepted
signal closed

const ACTIONS: Array[String] = ["DEL", "ENTER"]
const WIDTH := 680.0
const PAD := 20.0
const REJECTED := &"LOCK_REJECTED"
const HINT_AFTER := 2
const HINT_SIZE := 16
const TYPE_TIME := 0.038
const CAP_PAD := Vector2(13, 7)
const CAP_LIP := 5
const CAP_GAP := 9.0
const ACTIONS_GAP := 17.0

var _rows: Array = [[], []]
var _caps: Array = [[], []]
var _row := 0
var _at := 0
var _picked: Array[String] = []
var _shown := 0.0
var _message := ""
var _wrong := 0

var _key: Label
var _said: Label
var _hint: Label
var _keys: VBoxContainer
var _shade: ColorRect
var _window: PanelContainer
var _going := false


func _init() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	var stack := TerminalScreen.column(int(PAD * 1.2))
	center.add_child(stack)
	var window := PanelContainer.new()
	window.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.custom_minimum_size.x = WIDTH
	var frame := TerminalScreen.fill(Color.BLACK)
	frame.border_color = Colors.TERM
	frame.set_border_width_all(int(TerminalScreen.RULE))
	window.add_theme_stylebox_override("panel", frame)
	stack.add_child(window)
	_window = window
	var inside := TerminalScreen.column()
	window.add_child(inside)
	var bar := PanelContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ground := TerminalScreen.fill(Colors.TERM)
	ground.content_margin_left = PAD / 2.0
	ground.content_margin_right = PAD / 2.0
	bar.add_theme_stylebox_override("panel", ground)
	bar.add_child(TerminalScreen.text(Loc.t(&"LOCK_TITLE") % Manual.REGULATOR, Colors.TERM_INK, TerminalScreen.SMALL))
	inside.add_child(bar)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", int(PAD))
	margin.add_theme_constant_override("margin_right", int(PAD))
	margin.add_theme_constant_override("margin_top", int(PAD))
	margin.add_theme_constant_override("margin_bottom", int(PAD / 2.0))
	inside.add_child(margin)
	var page := TerminalScreen.column(8)
	margin.add_child(page)
	page.add_child(_line())
	_hint = TerminalScreen.text(Loc.t(&"LOCK_HINT") % Loc.t(Manual.KEY_HINT), Colors.TERM_DIM, HINT_SIZE)
	page.add_child(_hint)
	_keys = TerminalScreen.column(int(CAP_GAP))
	stack.add_child(_keys)


func _line() -> Control:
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
	typed_row.add_child(TerminalScreen.text(Loc.t(&"LOCK_PROMPT"), Colors.TERM_DIM, TerminalScreen.READ))
	_key = TerminalScreen.text("", Colors.TERM_HIGH, TerminalScreen.READ)
	typed_row.add_child(_key)
	line.add_child(typed_row)
	TerminalCursor.put(_key)
	_said = TerminalScreen.text("", Colors.DANGER, TerminalScreen.SMALL)
	_said.custom_minimum_size.x = Loc.t(REJECTED).length() * TerminalScreen.SMALL / 2.0
	_said.size_flags_horizontal = Control.SIZE_SHRINK_END
	_said.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(_said)
	return line


func open(columns: Array) -> void:
	_rows = [columns[0], columns[1] + ACTIONS]
	_row = 0
	_at = 0
	_picked.clear()
	_message = ""
	_going = false
	_shade.modulate.a = 1.0
	_window.visible = true
	_window.scale = Vector2.ONE
	visible = true
	_lay_keys()
	_redraw()


func _process(delta: float) -> void:
	if visible and _shown < typed().length():
		_shown = minf(_shown + delta / TYPE_TIME, typed().length())
		_key.text = typed().left(int(_shown))


func close() -> void:
	visible = false


func is_open() -> bool:
	return visible and not _going


func key_rect() -> Rect2:
	return Rect2(_key.global_position, Vector2(typed().length() * TerminalScreen.READ / 2.0, TerminalScreen.READ))


func message_at() -> Vector2:
	return _said.global_position


func window_rect() -> Rect2:
	return _window.get_global_rect()


func shut(amount: float) -> void:
	_window.pivot_offset = _window.size / 2.0
	_window.scale = Vector2(1.0, 1.0).lerp(Vector2(920.0 / WIDTH, 3.0 / maxf(_window.size.y, 3.0)), amount)


func lift(left: float) -> void:
	_window.visible = false
	_shade.modulate.a = left
	if left < 0.02:
		close()


func typed() -> String:
	return "".join(_picked)


func message() -> String:
	return _message


func is_hinting() -> bool:
	return _wrong >= HINT_AFTER


func offered() -> Array:
	return _rows


func under_cursor() -> String:
	return _rows[_row][_at]


func hint() -> String:
	return Loc.t(&"LOCK_KEYS") % [Loc.t(&"COMMON_D_PAD") if Controls.using_pad else Loc.t(&"COMMON_ARROWS"),
		Controls.label(&"menu_accept"), Controls.label(&"menu_clear"), Controls.label(&"menu_back")]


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
			_erase()
		&"menu_back":
			_cancel()
			return true
	_redraw()
	return true


func pick(what: String) -> void:
	for r in 2:
		var at: int = _rows[r].find(what)
		if at >= 0:
			_row = r
			_at = at
			_choose()
			return


func _move(action: StringName) -> void:
	match action:
		&"menu_left":
			_at = maxi(0, _at - 1)
		&"menu_right":
			_at = mini(_rows[_row].size() - 1, _at + 1)
		&"menu_up", &"menu_down":
			var to := 0 if action == &"menu_up" else 1
			if to == _row:
				return
			var from := _middle(_row, _at)
			var nearest := 0
			for i in _rows[to].size():
				if absf(_middle(to, i) - from) < absf(_middle(to, nearest) - from):
					nearest = i
			_row = to
			_at = nearest


func _middle(row: int, at: int) -> float:
	var x := 0.0
	var middle := 0.0
	for i in _rows[row].size():
		if _starts_actions(row, i):
			x += ACTIONS_GAP + CAP_GAP
		var wide: float = _rows[row][i].length() * TerminalScreen.SMALL / 2.0 + CAP_PAD.x * 2.0
		if i == at:
			middle = x + wide / 2.0
		x += wide + CAP_GAP
	return middle - (x - CAP_GAP) / 2.0


func _starts_actions(row: int, at: int) -> bool:
	return row == 1 and at == _rows[1].size() - ACTIONS.size()


func _choose() -> void:
	if not is_open():
		return
	match under_cursor():
		"DEL":
			_erase()
			Sfx.play("ui_select")
		"ENTER":
			if Manual.fits(_picked):
				_message = ""
				_shown = typed().length()
				_going = true
				_redraw()
				accepted.emit()
				return
			if not _picked.is_empty():
				_message = Loc.t(REJECTED)
				_picked.clear()
				_wrong += 1
				Sfx.play("ui_deny")
		_:
			if _picked.size() < Manual.KEY_ROOM:
				_picked.append(under_cursor())
				_message = ""
				Sfx.play("ui_select")
			else:
				Sfx.play("ui_deny")
	_redraw()


func _erase() -> void:
	_picked.pop_back()
	_message = ""


func _cancel() -> void:
	Sfx.play("ui_back")
	close()
	closed.emit()


func _lay_keys() -> void:
	for line: Control in _keys.get_children():
		line.visible = false
		line.queue_free()
	for r in 2:
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", int(CAP_GAP))
		_keys.add_child(line)
		_caps[r] = []
		for i in _rows[r].size():
			if _starts_actions(r, i):
				var apart := Control.new()
				apart.mouse_filter = Control.MOUSE_FILTER_IGNORE
				apart.custom_minimum_size.x = ACTIONS_GAP
				line.add_child(apart)
			var what: String = _rows[r][i]
			var cap := PanelContainer.new()
			cap.add_child(TerminalScreen.text(what, Colors.HUD_LABEL, TerminalScreen.SMALL))
			line.add_child(TerminalScreen.clickable(cap, pick.bind(what)))
			_caps[r].append(cap)


func _redraw() -> void:
	_shown = minf(_shown, typed().length())
	_key.text = typed().left(int(_shown))
	_said.text = _message
	_hint.modulate.a = 1.0 if is_hinting() else 0.0
	_keys.modulate.a = 0.0 if _going else 1.0
	for r in 2:
		for i in _caps[r].size():
			_dress(_caps[r][i], r == _row and i == _at)


func _dress(cap: PanelContainer, lit: bool) -> void:
	var style := TerminalScreen.fill(Colors.TERM_BAR if lit else Colors.HUD_KEY)
	style.border_color = Colors.TERM_DIM if lit else Colors.HUD_KEY_LIP
	style.border_width_bottom = CAP_LIP
	style.content_margin_left = CAP_PAD.x
	style.content_margin_right = CAP_PAD.x
	style.content_margin_top = CAP_PAD.y
	style.content_margin_bottom = CAP_PAD.y + CAP_LIP
	cap.add_theme_stylebox_override("panel", style)
	(cap.get_child(0) as Label).add_theme_color_override("font_color", Colors.TERM_INK if lit else Colors.HUD_LABEL)
