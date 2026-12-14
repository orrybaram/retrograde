extends Control
class_name LoadingScreen

## Boot terminal shown while the solar system generates: a power-on self test that
## works down a fixed checklist, one row per check, with a bar counting them off.
##
## Every row is on screen from the first frame - pending ones faint, the running one bright
## with dots writing out behind a cursor, finished ones stamped [ OK ] - so the page holds
## still and can be read rather than scrolling past.

const TITLE := "SYSTEM BOOT"
const SUBTITLE := "POWER-ON SELF TEST"
const FOOTER := "DO NOT POWER DOWN"
const READY := "READY"

## Checks are padded out with dots to this column, then stamped, so every row is the
## same width and the bar below lines up with them.
const DOT_COLUMN := 55
const STAMP_OK := "[ OK ]"
const STAMP_WIDTH := 6
const GUTTER := " "  # breathing room between the dots and the stamp
const ROW_WIDTH := DOT_COLUMN + 1 + STAMP_WIDTH
const CURSOR_HZ := 3.0

## Generation usually finishes long before the checklist has run. The boot sequence is
## meant to be read, so the screen stays up at least this long instead of flashing past.
const MIN_VISIBLE := 3.0

## The checklist runs a little shorter than MIN_VISIBLE on purpose, so the finished
## board and its READY blink get a beat on screen before the screen hands over.
@export var duration: float = 2.4

var _boot_messages: Array[String] = [
	"Initializing navigation systems",
	"Loading stellar database",
	"Calibrating sensors",
	"Establishing communication protocols",
	"Scanning for celestial bodies",
	# Sits between two mundane lines on purpose: nobody reads it the first time.
	"Synchronizing clone manifest",
	"Generating orbital calculations",
	"Finalizing generation",
]

var terminal_label: RichTextLabel = null  # the checklist rows
var _frame: TerminalScreen = null
var _cursor: ColorRect = null
var _meter: Control = null
var _fill: ColorRect = null
var _percent: Label = null
var _shown_at := 0.0
var _elapsed := 0.0
## Rows stamped [ OK ] so far, so each stamp sounds once.
var _stamped := 0
## The running row and how many of its dots are out, so each new dot ticks.
var _dot_row := -1
var _dots := 0
## Wobbles each dot tick's pitch. The screen's own, so the shared RNG.rng's rolls stay put.
var _tick_rng := RandomNumberGenerator.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # always process so it works when paused
	_build()
	visible = false

func show_loading() -> void:
	_shown_at = Time.get_ticks_msec() / 1000.0
	_elapsed = 0.0
	_stamped = 0
	_dot_row = -1
	_dots = 0
	visible = true
	Sfx.play("boot_on")
	_render()

## Waits out the rest of MIN_VISIBLE first, so a fast generation still gets read.
## `hold` is false under the playtest driver, which shouldn't sit through it.
func hide_loading(hold: bool = true) -> void:
	var elapsed := Time.get_ticks_msec() / 1000.0 - _shown_at
	if hold and elapsed < MIN_VISIBLE:
		await get_tree().create_timer(MIN_VISIBLE - elapsed, true, false, true).timeout
	visible = false

func _process(_delta: float) -> void:
	if not visible:
		return
	_elapsed = Time.get_ticks_msec() / 1000.0 - _shown_at
	_render()

# --- Layout ------------------------------------------------------------------

func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_frame = TerminalScreen.new(TITLE)
	_frame.set_aside(SUBTITLE)
	add_child(_frame)
	var page := TerminalScreen.column()
	_frame.body.add_child(page)

	terminal_label = TerminalScreen.prose()
	terminal_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	page.add_child(TerminalScreen.inset(terminal_label, 40.0, 40.0))
	_cursor = ColorRect.new()
	_cursor.color = Colors.TERM_HIGH
	_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor.size = TerminalScreen.CELL
	terminal_label.add_child(_cursor)

	# As wide as a row, the count in the middle of it
	_meter = ColorRect.new()
	_meter.color = Colors.TERM_FAINT
	_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter.custom_minimum_size = Vector2(ROW_WIDTH, 1) * TerminalScreen.CELL
	_meter.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	page.add_child(TerminalScreen.inset(_meter))
	_fill = ColorRect.new()
	_fill.color = Colors.TERM_BAR
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.size.y = TerminalScreen.CELL.y
	_meter.add_child(_fill)
	_percent = TerminalScreen.text("", Colors.TERM_HIGH)
	_percent.position.x = (ROW_WIDTH / 2 - 2) * TerminalScreen.CELL.x
	_meter.add_child(_percent)

# --- The checklist -----------------------------------------------------------

func _render() -> void:
	var steps := _boot_messages.size()
	var step_time := duration / float(steps)
	var running := int(_elapsed / step_time)  # index of the check being run
	var sub := fmod(_elapsed, step_time) / step_time
	var lines := PackedStringArray()
	for i in steps:
		if i < running:
			lines.append(_done_row(_boot_messages[i]))
		elif i == running:
			lines.append(_running_row(_boot_messages[i], sub))
		else:
			lines.append(_pending_row(_boot_messages[i]))
	terminal_label.text = "\n".join(lines)
	_cursor.visible = running < steps and _blink()
	if running < steps:
		var typed := _boot_messages[running].length() + _dots_out(_boot_messages[running], sub)
		_cursor.position = Vector2(typed, running) * TerminalScreen.CELL
	var stamped := mini(running, steps)
	if stamped > _stamped:
		_stamped = stamped
		Sfx.play("boot_ok")
	_tick_dots(running, sub)

	var progress := clampf(_elapsed / duration, 0.0, 1.0)
	var filled := filled_cells(progress)
	_fill.size.x = filled * TerminalScreen.CELL.x
	_percent.text = "%3d%%" % int(progress * 100.0)
	var covered := filled * TerminalScreen.CELL.x > _percent.position.x
	_percent.add_theme_color_override("font_color", Colors.TERM_INK if covered else Colors.TERM_HIGH)
	var says := READY if progress >= 1.0 else FOOTER
	if _frame.message() != says:
		_frame.set_message(says)

## Each dot written out ticks; Sfx's own gap between plays turns the run into chatter.
func _tick_dots(running: int, sub: float) -> void:
	if running >= _boot_messages.size():
		return
	var dots := _dots_out(_boot_messages[running], sub)
	if running != _dot_row:
		_dot_row = running
		_dots = 0
	if dots > _dots:
		Sfx.play("boot_dots", _tick_rng.randf())
	_dots = dots

## How many dots of `message`'s row are out, `sub` (0..1) of the way through its check.
static func _dots_out(message: String, sub: float) -> int:
	var room := maxi(DOT_COLUMN - message.length(), 0)
	return clampi(int(sub * room), 0, room)

## A check with its dots run out to the stamp column.
static func dotted(message: String) -> String:
	return message.to_upper().rpad(DOT_COLUMN, ".")

## A full row: the dotted check plus its stamp, the same width whatever the stamp says.
static func row_text(message: String, stamp: String) -> String:
	return dotted(message) + GUTTER + stamp.rpad(STAMP_WIDTH)

func _done_row(message: String) -> String:
	return TerminalScreen.ink(dotted(message) + GUTTER, Colors.TERM) + TerminalScreen.ink(TerminalScreen.plain(STAMP_OK), Colors.TERM_HIGH)

## Dots write out behind the cursor as the check runs, like the line is being typed.
func _running_row(message: String, sub: float) -> String:
	var head := message.to_upper()
	return TerminalScreen.ink(head, Colors.TERM_HIGH) + TerminalScreen.ink(".".repeat(_dots_out(head, sub)), Colors.TERM_DIM)

func _pending_row(message: String) -> String:
	return TerminalScreen.ink(dotted(message), Colors.TERM_FAINT)

## How many whole cells of the bar are lit.
static func filled_cells(progress: float) -> int:
	return clampi(roundi(clampf(progress, 0.0, 1.0) * ROW_WIDTH), 0, ROW_WIDTH)

func _blink() -> bool:
	return fmod(_elapsed * CURSOR_HZ, 1.0) < 0.6
