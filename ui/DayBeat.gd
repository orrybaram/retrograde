extends Control

## The day's number, typed out in the middle of the dark while a rest turns the day
## (Rest.run): `DAY 008`, held a beat, then gone before the dark lifts. Main builds it on
## the fade layer, above the black sheet: everything under CanvasLayer/Glow/UI is behind
## the dark at this point, so it can't live there.
##
## Built in code.

const TEXT_SIZE := TerminalScreen.LARGE
const CHARS_PER_SEC := 14.0
## How long the number stays up once it has typed out.
const HOLD := 0.9

var _label: RichTextLabel
var _typer: Typewriter


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = TerminalScreen.terminal_theme()
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("normal_font_size", TEXT_SIZE)
	_label.add_theme_color_override("default_color", Colors.TERM)
	_label.fit_content = false
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_label)
	_typer = Typewriter.new()
	_typer.chars_per_second = CHARS_PER_SEC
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
	var line := "[center]%s[/center]" % day_text(day)
	visible = true
	_typer.type_text(line)
	while _typer.is_typing():
		await get_tree().process_frame
	await get_tree().create_timer(HOLD, true, false, true).timeout
	visible = false
