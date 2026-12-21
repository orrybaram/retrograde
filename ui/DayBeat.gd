extends Control

const CHARS_PER_SEC := 14.0
const LEAD_IN := 0.6
const PROMPT_DELAY := 0.4
const PROMPT_FADE := 0.6

signal confirmed

var _label: RichTextLabel
var _typer: Typewriter
var _prompt: Label
var _waiting := false


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	var frame := TerminalScreen.new()
	frame.hide_bar()
	frame.set_message("")
	add_child(frame)
	var page := TerminalScreen.column()
	page.alignment = BoxContainer.ALIGNMENT_CENTER
	frame.body.add_child(page)
	_label = TerminalScreen.prose()
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	page.add_child(_label)
	TerminalCursor.put(_label)
	_typer = Typewriter.new()
	_typer.chars_per_second = CHARS_PER_SEC
	_typer.tick_sound = &"intro_key"
	_label.add_child(_typer)
	_typer.setup(_label)
	_prompt = TerminalScreen.text(Loc.t(&"INTRO_PRESS_ENTER"), Colors.TERM_DIM, TerminalScreen.SMALL)
	_prompt.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_prompt.offset_top = TerminalScreen.CELL.y * -2.5 - TerminalScreen.FOOT
	_prompt.offset_bottom = _prompt.offset_top + TerminalScreen.CELL.y
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_prompt)
	_prompt.theme = TerminalScreen.terminal_theme()


static func day_text(day: int) -> String:
	return Loc.t(&"COMMON_DAY_PADDED") % day


func is_showing() -> bool:
	return visible


func is_waiting() -> bool:
	return _waiting


func text() -> String:
	return _label.get_parsed_text() if _label else ""


func play(day: int) -> void:
	await _type(day_text(day))


func play_slip(day: int, rows: Array) -> void:
	await _type(slip_text(day, rows))


static func slip_text(day: int, rows: Array) -> String:
	var lines := [day_text(day), ""]
	var wide := 0
	for row: Array in rows:
		if row.size() > 1:
			wide = maxi(wide, (row[0] as String).length())
	for row: Array in rows:
		if row.size() == 1:
			lines.append(row[0])
		else:
			lines.append("%s   [color=#%s]%s[/color]" % [(row[0] as String).rpad(wide), Colors.hex(row[2]), row[1]])
	return "\n".join(lines)


func _type(what: String) -> void:
	_label.text = what
	_label.visible_characters = 0
	_prompt.modulate.a = 0.0
	visible = true
	await get_tree().create_timer(LEAD_IN, true, false, true).timeout
	_typer.type_text(what)
	while _typer.is_typing():
		await get_tree().process_frame
	_waiting = true
	var tween := _prompt.create_tween()
	tween.tween_interval(PROMPT_DELAY)
	tween.tween_property(_prompt, "modulate:a", 1.0, PROMPT_FADE)
	await confirmed
	tween.kill()
	_waiting = false
	visible = false


func _input(event: InputEvent) -> void:
	if not visible or not TextHurry.is_press(event):
		return
	get_viewport().set_input_as_handled()
	if _typer.is_typing():
		_typer.skip()
	elif _waiting:
		confirmed.emit()
