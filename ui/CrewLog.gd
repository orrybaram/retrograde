class_name CrewLog
extends Control

## The crew channel's chatter log (RobotRadio's crew lines, CrewChannel): a callsign
## column, right-aligned and tinted per crew member, and the message beside it. The newest
## line types out at the bottom; older ones sit above it, dimmed, up to CrewChannel.HISTORY.
## When the newest line has been up for its read time the channel moves on; once it is
## quiet the log fades out, and the next line brings it back with its history.
##
## Rows garble by RobotRadio.crew_signal (CrewChannel.garble), re-rolled every
## GARBLE_PERIOD while the signal is low, on the log's own RNG.
##
## A choice can sit under the rows (show_choice: the Foreman's berth gift, BerthGift): one
## row of `<  NAME  >` in mustard, with a hint below it. The log stays up while it shows,
## however quiet the channel goes. The log draws it; whoever asked takes the keys.
##
## Takes no input, so flight is never blocked. Sits bottom-right where UNIT-7's RadioPanel
## does: while UNIT-7 is on air its panel wins, and the log hides and holds its place (the
## typing and read time wait) until the robot is done. Steps aside for a menu as RadioPanel
## does. Pauses with the game. Added to the HUD at runtime.

const PANEL_SIZE := Vector2(600, 190)
const SCREEN_MARGIN := RadioPanel.SCREEN_MARGIN
const TITLE := "/ C R E W   C H A N N E L /"
const ROW_SIZE := 10
const SMALL_SIZE := 10
const CALLSIGN_WIDTH := 90
const ROW_GAP := 8
const ROW_LINE_SPACING := 4
const CHARS_PER_SECOND := 40.0
const FADE_TIME := 0.4
## Older rows are drawn at this alpha.
const OLD_ALPHA := 0.45
const GARBLE_PERIOD := 0.12
## Height the choice row and its hint take from the rows while they show.
const CHOICE_HEIGHT := 2 * ROW_SIZE + 3 * ROW_GAP

var _rows: VBoxContainer
## Each shown row: {entry (CrewChannel history entry), who: Label, msg: Label}.
var _row_nodes: Array[Dictionary] = []
var _shown := 0.0  # characters of the newest row typed so far
var _typing := false
var _hold_left := 0.0
var _garble_left := 0.0
var _last_signal := 1.0  # the signal the rows were last garbled at
var _fade: Tween
## The log's own generator. Never RNG.rng — that one rolls gameplay.
var _rng := RandomNumberGenerator.new()
var _choice_box: VBoxContainer
var _choice_label: Label
var _choice_hint: Label

func _ready() -> void:
	name = "CrewLog"
	add_to_group("crew_log")
	process_mode = Node.PROCESS_MODE_PAUSABLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()
	_build()
	visible = false
	modulate.a = 0.0
	RobotRadio.crew_line_started.connect(_on_line)
	RobotRadio.crew_ended.connect(_on_quiet)
	if RobotRadio.crew_channel.is_active():
		_on_line(RobotRadio.crew_channel.current_line(), RobotRadio.crew_channel.current_vars())

## Whether the newest line is still typing out.
func is_typing() -> bool:
	return _typing

## The rows as shown, oldest first: "CALLSIGN  message".
func row_texts() -> PackedStringArray:
	var out := PackedStringArray()
	for r in _row_nodes:
		out.append("%s  %s" % [(r["who"] as Label).text, (r["msg"] as Label).text])
	return out

## Puts a choice under the rows, `option` shown as `<  OPTION  >`, with `hint` beneath it,
## and keeps the log up (with its history) until hide_choice. Calling it again changes the
## option shown.
func show_choice(option: String, hint: String) -> void:
	_choice_label.text = choice_text(option)
	_choice_hint.text = hint
	if _choice_box.visible:
		return
	_choice_box.visible = true
	_rebuild_rows()
	if _typing and _newest_msg():
		_newest_msg().visible_characters = int(_shown)
	_fade_to(1.0)


## Takes the choice down; the log goes back to fading once the channel is quiet.
func hide_choice() -> void:
	if not _choice_box.visible:
		return
	_choice_box.visible = false
	if not RobotRadio.crew_channel.is_active():
		_fade_to(0.0)


func is_choosing() -> bool:
	return _choice_box.visible


## The choice row as shown: "<  STRING LIGHTS  >".
static func choice_text(option: String) -> String:
	return "<  %s  >" % option


## The choice row and its hint as shown, or "" when there is none.
func choice_texts() -> PackedStringArray:
	if not _choice_box.visible:
		return PackedStringArray()
	return PackedStringArray([_choice_label.text, _choice_hint.text])

# --- Layout ------------------------------------------------------------------

func _build() -> void:
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -SCREEN_MARGIN.x
	offset_bottom = -SCREEN_MARGIN.y
	offset_left = offset_right - PANEL_SIZE.x
	offset_top = offset_bottom - PANEL_SIZE.y

	var frame := Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Colors.SPACE_BG, 0.95)
	box.border_color = Colors.UI_BORDER
	box.set_border_width_all(2)
	frame.add_theme_stylebox_override("panel", box)
	add_child(frame)

	var title := _label(TITLE, SMALL_SIZE, Colors.PRIMARY)
	var title_bg := StyleBoxFlat.new()
	title_bg.bg_color = Colors.UI_BACKGROUND_SOLID
	title_bg.content_margin_left = 6
	title_bg.content_margin_right = 6
	title.add_theme_stylebox_override("normal", title_bg)
	title.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	title.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	title.offset_right = -16
	title.offset_top = -6
	add_child(title)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", ROW_GAP)
	margin.add_child(col)

	# Rows stack from the bottom up, newest last
	_rows = VBoxContainer.new()
	_rows.alignment = BoxContainer.ALIGNMENT_END
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", ROW_GAP)
	col.add_child(_rows)

	# The choice under them (show_choice): `<  NAME  >` in the message column, a hint below
	_choice_box = VBoxContainer.new()
	_choice_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choice_box.add_theme_constant_override("separation", ROW_GAP)
	_choice_box.visible = false
	var choice_row := HBoxContainer.new()
	choice_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	choice_row.add_theme_constant_override("separation", 10)
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.custom_minimum_size.x = CALLSIGN_WIDTH
	choice_row.add_child(gap)
	_choice_label = _label("", ROW_SIZE, Colors.PRIMARY)
	choice_row.add_child(_choice_label)
	_choice_box.add_child(choice_row)
	_choice_hint = _label("", SMALL_SIZE, Colors.PRIMARY_DIM)
	_choice_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_choice_box.add_child(_choice_hint)
	col.add_child(_choice_box)

func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

## The history, as rows: the newest typing (from nothing), the rest whole and dimmed.
func _rebuild_rows() -> void:
	for r in _row_nodes:
		(r["row"] as Node).queue_free()
	_row_nodes.clear()
	var history := RobotRadio.crew_channel.history
	var first := history.size() - _rows_that_fit(history)
	for i in range(first, history.size()):
		var entry: Dictionary = history[i]
		var line: RadioLine = entry["line"]
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)
		var who := _label(line.speaker_name(), ROW_SIZE, CrewChannel.callsign_color(line.callsign))
		who.custom_minimum_size.x = CALLSIGN_WIDTH
		who.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		who.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(who)
		var msg := _label("", ROW_SIZE, Colors.TEXT)
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		msg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		msg.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
		msg.add_theme_constant_override("line_spacing", ROW_LINE_SPACING)
		row.add_child(msg)
		if i < history.size() - 1:
			row.modulate.a = OLD_ALPHA
		_rows.add_child(row)
		_row_nodes.append({"row": row, "entry": entry, "who": who, "msg": msg})
	_rescramble()

## How many of the newest `history` entries fit the panel, wrapped. kongtext is monospace
## (a character is ROW_SIZE wide), so the wrap is counted rather than waited on from layout;
## word wrap breaks early, hence the slack.
func _rows_that_fit(history: Array[Dictionary]) -> int:
	var room: float = PANEL_SIZE.y - 32.0 - (CHOICE_HEIGHT if _choice_box.visible else 0.0)
	var per_line := int((PANEL_SIZE.x - 32.0 - CALLSIGN_WIDTH - 10.0) / ROW_SIZE) - 4
	var used := 0.0
	var n := 0
	for i in range(history.size() - 1, -1, -1):
		var entry: Dictionary = history[i]
		var chars := (entry["line"] as RadioLine).display_text(entry["vars"]).length()
		var h: float = ceilf(float(chars) / per_line) * (ROW_SIZE + ROW_LINE_SPACING) + (ROW_GAP if n > 0 else 0.0)
		if n > 0 and used + h > room:
			break
		used += h
		n += 1
	return n

# --- Playback ----------------------------------------------------------------

func _on_line(_line: RadioLine, _vars: Dictionary) -> void:
	_shown = 0.0
	_typing = true
	_hold_left = 0.0
	_garble_left = GARBLE_PERIOD
	_rebuild_rows()
	_newest_msg().visible_characters = 0
	_fade_to(1.0)

func _on_quiet() -> void:
	_typing = false
	_hold_left = 0.0
	if not is_choosing():
		_fade_to(0.0)

## Every row's text as it comes through the channel now.
func _rescramble() -> void:
	_last_signal = RobotRadio.crew_signal
	for r in _row_nodes:
		var entry: Dictionary = r["entry"]
		var line: RadioLine = entry["line"]
		(r["msg"] as Label).text = CrewChannel.garble(line.display_text(entry["vars"]), RobotRadio.crew_signal, _rng)

func _newest_msg() -> Label:
	return _row_nodes.back()["msg"] if not _row_nodes.is_empty() else null

func _fade_to(alpha: float) -> void:
	if _fade and _fade.is_valid():
		_fade.kill()
	if alpha > 0.0:
		visible = not _is_held()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", alpha, FADE_TIME)
	if alpha <= 0.0:
		_fade.tween_callback(func() -> void:
			if not RobotRadio.crew_channel.is_active() and not is_choosing():
				visible = false)

func _process(delta: float) -> void:
	if not RobotRadio.crew_channel.is_active():
		if is_choosing():
			visible = not _is_held()
		return
	var held := _is_held()
	visible = not held
	if held:
		return
	var msg := _newest_msg()
	if msg == null:
		return
	# Noise keeps churning while the signal is weak, and a change of signal shows at once
	_garble_left -= delta
	if RobotRadio.crew_signal != _last_signal \
			or (_garble_left <= 0.0 and CrewChannel.scramble_share(RobotRadio.crew_signal) > 0.0):
		_garble_left = GARBLE_PERIOD
		_rescramble()
	if _typing:
		_shown += delta * CHARS_PER_SECOND
		var total := msg.get_total_character_count()
		if _shown >= total:
			_typing = false
			msg.visible_characters = -1
			var entry: Dictionary = RobotRadio.crew_channel.current
			_hold_left = (entry["line"] as RadioLine).read_time(entry["vars"])
		else:
			msg.visible_characters = int(_shown)
		return
	_hold_left -= delta
	if _hold_left <= 0.0:
		RobotRadio.crew_advance()

## UNIT-7 is on air (its panel wins the corner) or a menu is up: hide and wait.
func _is_held() -> bool:
	return RobotRadio.is_active() or _is_blocked()

## A menu (dock, store, map, pause, game over) is up: step aside, as RadioPanel does.
func _is_blocked() -> bool:
	var hud := get_parent()
	var layer := hud.get_parent() if hud else null
	if layer == null:
		return false
	for c in layer.get_children():
		if c != hud and c is CanvasItem and c.visible and not (c.name in RadioPanel.NON_BLOCKING) \
				and not c.is_in_group("hud_overlay"):
			return true
	return false
