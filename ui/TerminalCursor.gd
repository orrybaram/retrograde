class_name TerminalCursor
extends ColorRect

## The terminal's block cursor, a cell big, blinking after the last character shown of the
## label it is put on (`put`, and it goes when the label does): a Label on one line, or a
## RichTextLabel as it types. Drawn as a block rather than typed, so it never moves the text.

const BLINK_HZ := 2.0

var _of: Control
var _clock := 0.0


func _init() -> void:
	color = Colors.TERM_HIGH
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


static func put(label: Control) -> TerminalCursor:
	var c := TerminalCursor.new()
	c._of = label
	label.add_child(c)
	c._place()
	return c


func _process(delta: float) -> void:
	if not is_visible_in_tree() and modulate.a > 0.0:
		return
	_clock += delta
	modulate.a = 1.0 if fmod(_clock * BLINK_HZ, 1.0) < 0.6 else 0.0
	_place()


func _place() -> void:
	var font_size: int
	var at := Vector2.ZERO
	var rich := _of as RichTextLabel
	if rich:
		font_size = rich.get_theme_font_size("normal_font_size")
		var shown := rich.visible_characters
		if shown < 0:
			shown = rich.get_total_character_count()
		if shown > 0:
			var line := rich.get_character_line(shown - 1)
			at = Vector2(shown - rich.get_line_range(line).x, line)
	else:
		font_size = _of.get_theme_font_size("font_size")
		at.x = (_of as Label).text.length()
	size = Vector2(font_size / 2.0, font_size)
	position = at * size
