class_name CrewLog
extends Control

## The crew channel's chatter (RobotRadio's crew lines, CrewChannel), shown as subtitles:
## outlined text low on the screen, left-aligned just right of the dashboard, on a faint dark
## backing (BACKING) as wide as the text. Each row
## is the callsign, tinted per crew member, then the message. The newest line types out at
## the bottom; the one before it stays above, dimmed (VISIBLE_ROWS). When the newest line
## has been up for its read time the channel moves on; once it is quiet the subtitles fade
## out, and the next line brings them back.
##
## Rows garble by RobotRadio.crew_signal (CrewChannel.garble), re-rolled while the signal is
## low (garble_period: every GARBLE_PERIOD at its worst, slower when the noise is faint), on
## the log's own RNG. A signal that drifts as the ship moves doesn't re-roll them every frame
## (signal_moved): a faint interference stays a faint flicker.
##
## A choice can sit under the rows (show_choice): one
## row of `<  NAME  >` in mustard, with a hint below it. The log stays up while it shows,
## however quiet the channel goes. The log draws it; whoever asked takes the keys.
##
## Its only key is CONFIRM (ENTER): it finishes the newest line's typing, or else moves the
## channel on, as the radio panel's does (skip). SPACE stays the flight action key, so
## flight is never blocked. While UNIT-7 is on air its RadioPanel wins,
## and the log hides and holds its place (the typing and read time wait) until the robot
## is done. Steps aside for a menu as RadioPanel does. Pauses with the game. Added to the
## HUD at runtime. Only as tall as what it shows, sitting SCREEN_MARGIN above the bottom.

## Left edge of the subtitles: clear of the dashboard.
const BAND_LEFT := 400.0
## Right and bottom insets from the screen's edges.
const SCREEN_MARGIN := Vector2(20, 20)
## The widest a row runs before it wraps, px.
const ROW_WIDTH := 800.0
## The text's size; the dev panel tunes `text_size`. The choice's hint is a little smaller.
const DEFAULT_SIZE := 18
const SIZE_LIMIT := Vector2i(8, 32)
const SMALL_SHARE := 0.77
## Behind the text: faint, just enough to lift it off the station.
const BACKING := Color(0.0, 0.0, 0.0, 0.35)
const BACKING_PAD := Vector2(10, 8)
## Spare width on a row, so it doesn't wrap on a rounded-off pixel.
const WRAP_SLACK := 4.0
const ROW_GAP := 6
const ROW_LINE_SPACING := 4
## The dark rim round every glyph that keeps it readable over the sky and the station.
const OUTLINE := 6
## Rows on screen at once: the newest and the one before it.
const VISIBLE_ROWS := 2
const CHARS_PER_SECOND := 40.0
const FADE_TIME := 0.4
## Older rows are drawn at this alpha.
const OLD_ALPHA := 0.5
## Seconds between re-rolls of the noise at its worst (CrewChannel.MAX_SCRAMBLE)...
const GARBLE_PERIOD := 0.12
## ...and when it barely touches the text, so a faint interference flickers now and then.
const FAINT_GARBLE_PERIOD := 0.7
## A signal change smaller than this waits for the next re-roll.
const SIGNAL_STEP := 0.1

## The crew_type recipe is itself a run of clicks this long, so it is replayed at this
## rate while a line types rather than per character (which would stack up). It is the
## voice of anyone without one of their own in VOICE_EVERY.
const TYPE_SOUND_EVERY := 0.55
## Each crew member's voice, the way UNIT-7 has its blips: a short note of their own
## (voice_<name>, played in _speak), sounded every this many seconds while their line types,
## a little off pitch each time so it lilts.
const VOICE_EVERY := {"FOREMAN": 0.11, "DALLA": 0.08, "BEX": 0.06, "OLLO": 0.12, "MOSS": 0.13}

## Font size of the rows.
var text_size := DEFAULT_SIZE:
	set(value):
		text_size = clampi(value, SIZE_LIMIT.x, SIZE_LIMIT.y)
		if _rows:
			_apply_size()

var _panel: PanelContainer
var _rows: VBoxContainer
var _col: VBoxContainer
## Each shown row: {entry (CrewChannel history entry), row: RichTextLabel, who: String, msg: String}.
var _row_nodes: Array[Dictionary] = []
var _shown := 0.0  # characters of the newest row's message typed so far
var _typing := false
var _hold_left := 0.0
var _garble_left := 0.0
var _last_signal := 1.0  # the signal the rows were last garbled at
var _line_heard := false  # the newest line's crew_line sound has played
var _type_sound_left := 0.0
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
		_line_heard = true  # already on air when the log was built

## Whether the newest line is still typing out.
func is_typing() -> bool:
	return _typing

## The rows as shown, oldest first: "CALLSIGN  message".
func row_texts() -> PackedStringArray:
	var out := PackedStringArray()
	for r in _row_nodes:
		out.append("%s  %s" % [r["who"], r["msg"]])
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
	_show_typed()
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
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = BAND_LEFT
	offset_right = -SCREEN_MARGIN.x
	offset_bottom = -SCREEN_MARGIN.y
	offset_top = offset_bottom

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var backing := StyleBoxFlat.new()
	backing.bg_color = BACKING
	backing.content_margin_left = BACKING_PAD.x
	backing.content_margin_right = BACKING_PAD.x
	backing.content_margin_top = BACKING_PAD.y
	backing.content_margin_bottom = BACKING_PAD.y
	_panel.add_theme_stylebox_override("panel", backing)
	add_child(_panel)

	_col = VBoxContainer.new()
	_col.alignment = BoxContainer.ALIGNMENT_END
	_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_col.add_theme_constant_override("separation", ROW_GAP)
	_panel.add_child(_col)

	# Rows stack from the bottom up, newest last
	_rows = VBoxContainer.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_theme_constant_override("separation", ROW_GAP)
	_col.add_child(_rows)

	# The choice under them (show_choice): `<  NAME  >`, a hint below
	_choice_box = VBoxContainer.new()
	_choice_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choice_box.add_theme_constant_override("separation", ROW_GAP)
	_choice_box.visible = false
	_choice_label = _label("", text_size, Colors.PRIMARY)
	_choice_box.add_child(_choice_label)
	_choice_hint = _label("", _small_size(), Colors.PRIMARY_DIM)
	_choice_box.add_child(_choice_hint)
	_col.add_child(_choice_box)

func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Colors.SPACE_BG)
	label.add_theme_constant_override("outline_size", OUTLINE)
	return label

## The newest VISIBLE_ROWS of the history: the newest typing (from nothing), the one before
## it whole and dimmed.
func _rebuild_rows() -> void:
	for r in _row_nodes:
		_rows.remove_child(r["row"])
		(r["row"] as Node).queue_free()
	_row_nodes.clear()
	var history := RobotRadio.crew_channel.history
	var first := maxi(0, history.size() - VISIBLE_ROWS)
	for i in range(first, history.size()):
		var entry: Dictionary = history[i]
		var line: RadioLine = entry["line"]
		var row := RichTextLabel.new()
		row.bbcode_enabled = true
		row.fit_content = true
		row.scroll_active = false
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_font_size_override("normal_font_size", text_size)
		row.add_theme_color_override("default_color", Colors.TEXT)
		row.add_theme_color_override("font_outline_color", Colors.SPACE_BG)
		row.add_theme_constant_override("outline_size", OUTLINE)
		row.add_theme_constant_override("line_separation", ROW_LINE_SPACING)
		if i < history.size() - 1:
			row.modulate.a = OLD_ALPHA
		_rows.add_child(row)
		_row_nodes.append({"row": row, "entry": entry, "who": line.speaker_name(), "msg": "",
			"tint": CrewChannel.callsign_color(line.callsign)})
	_rescramble()

## A row's text: the callsign in its tint, two spaces, the message, with any other crew
## member it names in theirs.
func _draw_row(r: Dictionary) -> void:
	var row := r["row"] as RichTextLabel
	var msg := CrewChannel.tint_names(_escape(r["msg"]), r["who"])
	row.text = "[color=#%s]%s[/color]  %s" % [Colors.hex(r["tint"]), _escape(r["who"]), msg]
	_fit_width(r)

## The row as wide as its text, wrapping at ROW_WIDTH. It only widens, so a garbled line's
## churn doesn't shake the backing.
func _fit_width(r: Dictionary) -> void:
	var row := r["row"] as RichTextLabel
	var font := row.get_theme_font("normal_font")
	var text := "%s  %s" % [r["who"], r["msg"]]
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x + WRAP_SLACK
	row.custom_minimum_size.x = maxf(row.custom_minimum_size.x, minf(ceilf(width), ROW_WIDTH))

func _small_size() -> int:
	return maxi(1, roundi(text_size * SMALL_SHARE))

## What is up now, at the new size, without starting the line over.
func _apply_size() -> void:
	_choice_label.add_theme_font_size_override("font_size", text_size)
	_choice_hint.add_theme_font_size_override("font_size", _small_size())
	for r in _row_nodes:
		var row := r["row"] as RichTextLabel
		row.add_theme_font_size_override("normal_font_size", text_size)
		row.custom_minimum_size.x = 0.0
		_fit_width(r)

## The newest row as far as it has typed: its callsign is up at once, the message types.
func _show_typed() -> void:
	if _row_nodes.is_empty():
		return
	var r: Dictionary = _row_nodes.back()
	var row := r["row"] as RichTextLabel
	row.visible_characters = -1 if not _typing else (r["who"] as String).length() + 2 + int(_shown)

## One note of `who`'s voice as their line types (crew_type for anyone without one).
func _speak(who: String) -> void:
	var lilt := _rng.randf()
	match who:
		"FOREMAN":
			Sfx.play(&"voice_foreman", lilt)
		"DALLA":
			Sfx.play(&"voice_dalla", lilt)
		"BEX":
			Sfx.play(&"voice_bex", lilt)
		"OLLO":
			Sfx.play(&"voice_ollo", lilt)
		"MOSS":
			Sfx.play(&"voice_moss", lilt)
		_:
			Sfx.play(&"crew_type")

func _message_length() -> int:
	return (_row_nodes.back()["msg"] as String).length() if not _row_nodes.is_empty() else 0

static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")

## Only as tall as the rows and the choice: the top edge follows them up.
func _fit_height() -> void:
	var box := _panel.get_combined_minimum_size()
	_panel.size = box
	var h := box.y
	if not is_equal_approx(offset_top, offset_bottom - h):
		offset_top = offset_bottom - h

# --- Playback ----------------------------------------------------------------

func _on_line(_line: RadioLine, _vars: Dictionary) -> void:
	_shown = 0.0
	_typing = true
	_line_heard = false
	_type_sound_left = 0.0
	_hold_left = 0.0
	_garble_left = garble_period(RobotRadio.crew_signal)
	_rebuild_rows()
	_show_typed()
	_fade_to(1.0)

func _on_quiet() -> void:
	_typing = false
	_hold_left = 0.0
	if not is_choosing():
		_fade_to(0.0)

## Seconds until the noise re-rolls at `signal_strength`: GARBLE_PERIOD at the worst scramble,
## easing out to FAINT_GARBLE_PERIOD as the scramble thins.
static func garble_period(signal_strength: float) -> float:
	var worst := CrewChannel.scramble_share(signal_strength) / CrewChannel.MAX_SCRAMBLE
	return lerpf(FAINT_GARBLE_PERIOD, GARBLE_PERIOD, clampf(worst, 0.0, 1.0))

## Whether the signal went from `last` to `now` by enough to show at once: past a boundary
## (clear, scrambled, NO CARRIER) or by SIGNAL_STEP. Smaller drift waits for the re-roll.
static func signal_moved(now: float, last: float) -> bool:
	if now == last:
		return false
	if (now < CrewChannel.NO_CARRIER_BELOW) != (last < CrewChannel.NO_CARRIER_BELOW):
		return true
	if (now >= CrewChannel.CLEAR_FROM) != (last >= CrewChannel.CLEAR_FROM):
		return true
	return absf(now - last) >= SIGNAL_STEP

## Every row's text as it comes through the channel now.
func _rescramble() -> void:
	_last_signal = RobotRadio.crew_signal
	for r in _row_nodes:
		var entry: Dictionary = r["entry"]
		var line: RadioLine = entry["line"]
		r["msg"] = CrewChannel.garble(line.display_text(entry["vars"]), RobotRadio.crew_signal, _rng)
		_draw_row(r)

func _fade_to(alpha: float) -> void:
	if _fade and _fade.is_valid():
		_fade.kill()
	if alpha > 0.0:
		visible = not _is_held()
	_fade = create_tween().set_ignore_time_scale()
	_fade.tween_property(self, "modulate:a", alpha, FADE_TIME)
	if alpha <= 0.0:
		_fade.tween_callback(func() -> void:
			if not RobotRadio.crew_channel.is_active() and not is_choosing():
				visible = false)

func _process(delta: float) -> void:
	if Sightings.revealing(get_tree()) and Engine.time_scale > 0.0:
		delta /= Engine.time_scale  # talk over a reveal keeps real time
	_fit_height()
	if not RobotRadio.crew_channel.is_active():
		if is_choosing():
			visible = not _is_held()
		return
	var held := _is_held()
	visible = not held
	if held:
		return
	if _row_nodes.is_empty():
		return
	# Noise keeps churning while the signal is weak, and a change of signal shows at once
	_garble_left -= delta
	var sig := RobotRadio.crew_signal
	if signal_moved(sig, _last_signal) \
			or (_garble_left <= 0.0 and CrewChannel.scramble_share(sig) > 0.0):
		_garble_left = garble_period(sig)
		_rescramble()
	# Aboard a derelict it is dead quiet: the rows still garble, but no hiss
	if CrewChannel.scramble_share(RobotRadio.crew_signal) > 0.0 and not Sightings.aboard(get_tree()):
		Sfx.hold(&"static", RobotRadio.crew_signal)
	# Sounded as the line shows, not as it arrives: it may have waited out UNIT-7
	if not _line_heard:
		_line_heard = true
		Sfx.play(&"crew_line")
	if _typing:
		_shown += delta * Settings.typing(CHARS_PER_SECOND)
		_type_sound_left -= delta
		if _type_sound_left <= 0.0:
			var who: String = _row_nodes.back()["who"]
			_type_sound_left = VOICE_EVERY.get(who, TYPE_SOUND_EVERY)
			_speak(who)
		if _shown >= _message_length():
			_typing = false
			var entry: Dictionary = RobotRadio.crew_channel.current
			_hold_left = (entry["line"] as RadioLine).read_time(entry["vars"]) * Settings.crew_stay()
		_show_typed()
		return
	_hold_left -= delta
	if _hold_left <= 0.0:
		RobotRadio.crew_advance()

func _input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"menu_accept") or event.is_echo():
		return
	if skip():
		get_viewport().set_input_as_handled()

## One press: finish the newest line's typing, or else end it and play the next. Not while
## a choice is up (whoever asked takes the keys) or while the log is held. Whether it did.
func skip() -> bool:
	if not RobotRadio.crew_channel.is_active() or is_choosing() or _is_held() \
			or _row_nodes.is_empty():
		return false
	Sfx.play(&"advance")
	if _typing:
		_shown = _message_length()
		_typing = false
		var entry: Dictionary = RobotRadio.crew_channel.current
		_hold_left = (entry["line"] as RadioLine).read_time(entry["vars"]) * Settings.crew_stay()
		_show_typed()
	else:
		RobotRadio.crew_advance()
	return true

## UNIT-7 is on air (its panel wins the corner), a menu is up, or the ship's manual
## diagnostic is typing (one thing at a time; the prologue's is Dalla's, on this channel):
## hide and wait.
func _is_held() -> bool:
	return RobotRadio.is_active() or _is_blocked() or _diagnosing()

func _diagnosing() -> bool:
	var log := get_tree().get_first_node_in_group(&"boot_log")
	return log != null and log.call("is_running") and not log.get("prologue")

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
