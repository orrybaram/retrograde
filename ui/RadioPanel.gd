class_name RadioPanel
extends Control

const PANEL_SIZE := Vector2(604, 230)
const SCREEN_MARGIN := Vector2(16, 72)
const TITLE := &"RADIO_PANEL_TITLE"
const ROBOT_FONT_SIZE := 16
const TEXT_SIZE := TerminalScreen.SMALL
const TITLE_HEIGHT := 30.0
const GROUND_ALPHA := 0.6
const ALIEN_SIZE := 12
const CHARS_PER_SECOND := 40.0
# Loaded at runtime; preload fails the first import of a fresh checkout.
const ALIEN_FONT := "res://assets/fonts/alien_placeholder.fnt"
const FADE_TIME := 0.15
const OPENING_GRACE_SEC := 0.3
const GARBLE_PERIOD := 0.1
const NON_BLOCKING := [&"HUD", &"IndicatorManager"]

var robot: RobotView
var _alien_font: Font

var _line: RadioLine = null
var _conv: RadioConversation = null
var _message: RichTextLabel
var _speaker: Label
var _counter: Label
var _choice: Label
var _hint: Label
var _timer_bar: ColorRect
var _typewriter: Typewriter
var _beeper: RobotBeeper
var _hold_total := 0.0
var _hold_left := 0.0
var _typed := 0
var _fade: Tween
var _opened_at := 0.0
var _gated := false
var _action_released := false
var _garble_left := 0.0
var _gs: GameState = null
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	name = "RadioPanel"
	add_to_group("radio_panel")
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()
	_build()
	visible = false
	_typewriter.typing_finished.connect(_on_typing_finished)
	RobotRadio.line_started.connect(_show_line)
	RobotRadio.transmission_ended.connect(_close)
	if RobotRadio.is_active():
		_show_line(RobotRadio.current_line(), RobotRadio.queue.current)

func is_typing() -> bool:
	return _typewriter.is_typing()

func message_text() -> String:
	return _message.get_parsed_text()

func choice_text() -> String:
	return _choice.text if _choice.visible else ""


func _build() -> void:
	_alien_font = load(ALIEN_FONT) as Font
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -SCREEN_MARGIN.x
	offset_bottom = -SCREEN_MARGIN.y
	offset_left = offset_right - PANEL_SIZE.x
	offset_top = offset_bottom - PANEL_SIZE.y

	theme = TerminalScreen.terminal_theme()
	var ground := ColorRect.new()
	ground.color = Color(Colors.TERM_GLASS, GROUND_ALPHA)
	ground.set_anchors_preset(Control.PRESET_FULL_RECT)
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ground)

	_timer_bar = ColorRect.new()
	_timer_bar.color = Colors.TERM_DIM
	_timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_bar.position = Vector2(0, PANEL_SIZE.y - 4)
	_timer_bar.size = Vector2(0, 4)
	add_child(_timer_bar)

	var bar := PanelContainer.new()
	var fill := TerminalScreen.fill(Colors.TERM_FAINT)
	fill.content_margin_left = 10.0
	fill.content_margin_right = 10.0
	bar.add_theme_stylebox_override("panel", fill)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = TITLE_HEIGHT
	add_child(bar)
	var heads := HBoxContainer.new()
	bar.add_child(heads)
	heads.add_child(TerminalScreen.text(Loc.t(TITLE), Colors.TERM_HIGH, TEXT_SIZE))
	heads.add_child(TerminalWindow.spacer())
	_counter = TerminalScreen.text("", Colors.TERM, TEXT_SIZE)
	heads.add_child(_counter)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", int(TITLE_HEIGHT) + 10)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	margin.add_child(row)

	robot = RobotView.new()
	robot.font_size = ROBOT_FONT_SIZE
	robot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(robot)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)

	_speaker = TerminalScreen.text("", Colors.TERM, TEXT_SIZE)
	column.add_child(_speaker)

	_message = RichTextLabel.new()
	_message.bbcode_enabled = true
	_message.scroll_active = false
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.add_theme_font_size_override("normal_font_size", TEXT_SIZE)
	_message.add_theme_color_override("default_color", Colors.TERM_HIGH)
	_message.add_theme_constant_override("line_separation", 2)
	column.add_child(_message)

	_choice = TerminalScreen.text("", Colors.TERM, TEXT_SIZE)
	column.add_child(_choice)

	_hint = TerminalScreen.text("", Colors.TERM_DIM, TEXT_SIZE)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(_hint)

	_typewriter = Typewriter.new()
	_typewriter.chars_per_second = CHARS_PER_SECOND
	_typewriter.tick_sound = &""
	_typewriter.setup(_message)
	add_child(_typewriter)

	_beeper = RobotBeeper.new()
	add_child(_beeper)


func _show_line(line: RadioLine, conv: RadioConversation) -> void:
	var opening := _line == null
	_line = line
	_conv = conv
	var robot_speaks := line.speaker_name() == RobotRadio.SPEAKER_NAME
	_speaker.visible = not robot_speaks
	_speaker.text = "" if robot_speaks else line.speaker_name().to_upper()
	if robot_speaks:
		_message.add_theme_font_override("normal_font", _alien_font)
		_message.add_theme_font_size_override("normal_font_size", ALIEN_SIZE)
	else:
		_message.remove_theme_font_override("normal_font")
		_message.add_theme_font_size_override("normal_font_size", TEXT_SIZE)
	var pending := RobotRadio.queue.pending_count()
	_counter.text = "%d/%d" % [RobotRadio.queue.line_index + 1, conv.lines.size()]
	if pending > 0:
		_counter.text += "  +%d" % pending
	robot.expression = line.expression
	robot.talking = true
	robot.glitch_rate = 2.5 if line.glitch else 0.0
	if line.glitch or opening:
		robot.glitch_burst(0.35)
	_maybe_titan_flash(line)
	_hold_left = 0.0
	_hold_total = 0.0
	_typed = 0
	_garble_left = GARBLE_PERIOD
	if opening:
		_opened_at = Time.get_ticks_msec() / 1000.0
		_gated = Input.is_action_pressed("action")
		_action_released = false
	_typewriter.type_text(line.display_text(conv.vars))
	_choice.visible = line.is_confirm()
	_choice.text = ">  %s" % line.confirm_text(conv.vars)
	_choice.add_theme_color_override("font_color", Colors.TERM_DIM)
	if opening:
		Sfx.play(&"radio_open")
	_beeper.chirp(line.expression)
	_update_hint()
	if opening:
		visible = not _is_blocked()
		_fade_to(1.0)

func _maybe_titan_flash(line: RadioLine) -> void:
	if line.speaker_name() != RobotRadio.SPEAKER_NAME:
		return
	if TitanInfluence.flashes_titan_face(_titan_influence(), _rng):
		robot.titan_flash()

func _titan_influence() -> int:
	if not is_instance_valid(_gs):
		_gs = get_tree().get_first_node_in_group("game_state") as GameState
	return _gs.titan_influence() if _gs else 0

func _on_typing_finished() -> void:
	robot.talking = false
	robot.glitch_rate = 0.0
	_choice.add_theme_color_override("font_color", Colors.TERM_HIGH)
	if _line and _waits_for_player():
		_hold_total = 0.0
		_hold_left = 0.0
	elif _line:
		_hold_total = _line.read_time(_conv.vars)
		_hold_left = _hold_total
	_update_hint()

func _waits_for_player() -> bool:
	return _line.is_confirm() or _conv.pause_game

func _action_armed() -> bool:
	if not _gated:
		return true
	return _action_released and Time.get_ticks_msec() / 1000.0 - _opened_at >= OPENING_GRACE_SEC

func _space_continues() -> bool:
	return _conv.pause_game or _conv.lines.any(func(l: RadioLine) -> bool: return l.is_confirm())

func _close() -> void:
	if _line:
		Sfx.play(&"radio_close")
	_line = null
	_conv = null
	_typewriter.show_immediate(_message.text)
	robot.talking = false
	robot.glitch_rate = 0.0
	_fade_to(0.0)

func _fade_to(alpha: float) -> void:
	if _fade and _fade.is_valid():
		_fade.kill()
	if alpha > 0.0 and modulate.a >= 1.0:
		modulate.a = 0.0
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", alpha, FADE_TIME)
	if alpha <= 0.0:
		_fade.tween_callback(func() -> void:
			if _line == null:
				visible = false)

func _update_hint() -> void:
	var parts: Array[String] = []
	if _conv and _conv.pause_game:
		parts.append(Loc.t(&"RADIO_HINT_PAUSED"))
	if _line and _space_continues():
		var last := RobotRadio.queue.line_index + 1 >= _conv.lines.size() and RobotRadio.queue.pending_count() == 0
		var word := Loc.t(&"RADIO_HINT_NEXT")
		if _typewriter.is_typing():
			word = Loc.t(&"RADIO_HINT_SKIP")
		elif _line.is_confirm():
			word = Loc.t(&"RADIO_HINT_CONFIRM")
		elif last:
			word = Loc.t(&"RADIO_HINT_CLOSE")
		parts.append("%s %s" % [Controls.label(&"action"), word])
	_hint.text = "   ".join(parts)

func _process(delta: float) -> void:
	if _line == null:
		return
	if not _action_released and not Input.is_action_pressed("action"):
		_action_released = true
	var blocked := _is_blocked()
	visible = not blocked
	_typewriter.set_process(not blocked)
	if blocked:
		return
	if _line.garbled and not Sightings.aboard(get_tree()):
		Sfx.hold(&"static", 0.0)
	if _typewriter.is_typing():
		_beep_new_chars()
	else:
		_churn_garble(delta)
	if not _typewriter.is_typing() and _hold_left > 0.0:
		_hold_left -= delta
		_timer_bar.size.x = PANEL_SIZE.x * maxf(_hold_left, 0.0) / _hold_total
		if _hold_left <= 0.0:
			RobotRadio.advance()
	if _hold_left <= 0.0:
		_timer_bar.size.x = 0.0

func _churn_garble(delta: float) -> void:
	if not _line.garbled:
		return
	_garble_left -= delta
	if _garble_left > 0.0:
		return
	_garble_left = GARBLE_PERIOD
	_message.text = _line.display_text(_conv.vars)

func _beep_new_chars() -> void:
	var shown := _message.visible_characters
	if shown <= _typed:
		return
	var text := _message.get_parsed_text()
	var ch := text[mini(shown, text.length()) - 1]
	_typed = shown
	if ch != " ":
		_beeper.blip(_line.expression, _line.glitch)

func _input(event: InputEvent) -> void:
	if _line == null or not visible:
		return
	var enter: bool = event.is_action_pressed(&"menu_accept")
	var space: bool = event.is_action_pressed("action") and _space_continues() and _action_armed()
	if not (space or enter or event.is_action_pressed("radio_next")):
		return
	_continue()
	get_viewport().set_input_as_handled()

func _continue() -> void:
	Sfx.play(&"advance")
	if _typewriter.is_typing():
		_typewriter.skip()
	elif _line.is_confirm():
		RobotRadio.confirm()
	else:
		RobotRadio.advance()

func _is_blocked() -> bool:
	var hud := get_parent()
	var layer := hud.get_parent() if hud else null
	if layer == null:
		return false
	for c in layer.get_children():
		if c != hud and c is CanvasItem and c.visible and not (c.name in NON_BLOCKING) \
				and not c.is_in_group("hud_overlay"):
			return true
	return false
