extends Control

## The day's number while a rest turns the day (Rest.run): the intro's empty terminal, a
## cursor blinking in the middle of it, `DAY 008` typed out after it and held a beat. Main
## builds it beside the intro, under the UI's glow, so it gets the same glass; the black
## sheet, which is over all of that, lets it through while it is up (Main.play_day_beat).
##
## Built in code.

const CHARS_PER_SEC := 14.0
## The cursor blinks on its own before it types. Shorter than the intro's: this is every night.
const LEAD_IN := 0.6
## How long the number stays up once it has typed out.
const HOLD := 0.9
## ...and how long a tow's slip does: there is more on it to read.
const SLIP_HOLD := 2.2

var _label: RichTextLabel
var _typer: Typewriter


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


## How the day reads on the beat (and on the HUD): zero-padded to three.
static func day_text(day: int) -> String:
	return "DAY %03d" % day


## Whether the beat is up (a playtest reads it).
func is_showing() -> bool:
	return visible


## The text on the beat once it has typed out.
func text() -> String:
	return _label.get_parsed_text() if _label else ""


## Type `DAY NNN` in the middle of the screen, hold it, and take it down.
func play(day: int) -> void:
	await _type(day_text(day), HOLD)


## The day after a tow (Main.tow_home): the day, and under it what the night came to.
func play_slip(day: int, rows: Array) -> void:
	await _type(slip_text(day, rows), SLIP_HOLD)


## The slip whole: `DAY NNN`, a gap, then each row of [what] or [what, value, colour], the
## values lined up in a column of their own.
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


func _type(what: String, hold: float) -> void:
	# Laid out whole from the start, so the cursor waits where the first letter goes
	_label.text = what
	_label.visible_characters = 0
	visible = true
	await get_tree().create_timer(LEAD_IN, true, false, true).timeout
	_typer.type_text(what)
	while _typer.is_typing():
		await get_tree().process_frame
	await get_tree().create_timer(hold, true, false, true).timeout
	visible = false
