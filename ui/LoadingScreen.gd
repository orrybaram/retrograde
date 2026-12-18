extends Control
class_name LoadingScreen

const TITLE := &"BOOT_SYSTEM_BOOT"
const SUBTITLE := &"BOOT_POWER_ON_SELF_TEST"
const SMALL_PRINT := &"BOOT_SMALL_PRINT"
const FOOTER := &"BOOT_DO_NOT_POWER_DOWN"
const READY := &"COMMON_READY"

const DOT_COLUMN := 55
const STAMP_OK := &"COMMON_STAMP_OK"
const STAMP_WIDTH := 6
const GUTTER := " "
const ROW_WIDTH := DOT_COLUMN + 1 + STAMP_WIDTH
const CURSOR_HZ := 3.0

const MIN_VISIBLE := 3.0

@export var duration: float = 2.4

var _boot_messages: Array[String] = [
	Loc.t(&"BOOT_INITIALIZING_NAVIGATION_SYSTEMS"),
	Loc.t(&"BOOT_LOADING_STELLAR_DATABASE"),
	Loc.t(&"BOOT_CALIBRATING_SENSORS"),
	Loc.t(&"BOOT_ESTABLISHING_COMMUNICATION_PROTOCOLS"),
	Loc.t(&"BOOT_SCANNING_FOR_CELESTIAL_BODIES"),
	Loc.t(&"BOOT_SYNCHRONIZING_CLONE_MANIFEST"),
	Loc.t(&"BOOT_GENERATING_ORBITAL_CALCULATIONS"),
	Loc.t(&"BOOT_FINALIZING_GENERATION"),
]

var terminal_label: RichTextLabel = null
var _frame: TerminalScreen = null
var _cursor: ColorRect = null
var _meter: Control = null
var _fill: ColorRect = null
var _percent: Label = null
var _shown_at := 0.0
var _elapsed := 0.0
var _stamped := 0
var _dot_row := -1
var _dots := 0
var _tick_rng := RandomNumberGenerator.new()

func _ready() -> void:
	# Must run while paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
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


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_frame = TerminalScreen.new(Loc.t(TITLE))
	_frame.set_aside(Loc.t(SUBTITLE))
	_frame.show_maker()
	add_child(_frame)
	var page := TerminalScreen.column()
	_frame.body.add_child(page)

	page.add_child(TerminalScreen.inset(CompanyMark.new(), 16.0, 12.0))
	page.add_child(TerminalScreen.inset(TerminalScreen.text(Loc.t(SMALL_PRINT), Colors.TERM_DIM, TerminalScreen.SMALL)))
	terminal_label = TerminalScreen.prose()
	terminal_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	page.add_child(TerminalScreen.inset(terminal_label, 20.0, 20.0))
	_cursor = ColorRect.new()
	_cursor.color = Colors.TERM_HIGH
	_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor.size = TerminalScreen.CELL
	terminal_label.add_child(_cursor)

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


func _render() -> void:
	var steps := _boot_messages.size()
	var step_time := duration / float(steps)
	var running := int(_elapsed / step_time)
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
	var says := Loc.t(READY) if progress >= 1.0 else Loc.t(FOOTER)
	if _frame.message() != says:
		_frame.set_message(says)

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

static func _dots_out(message: String, sub: float) -> int:
	var room := maxi(DOT_COLUMN - message.length(), 0)
	return clampi(int(sub * room), 0, room)

static func dotted(message: String) -> String:
	return message.to_upper().rpad(DOT_COLUMN, ".")

static func row_text(message: String, stamp: String) -> String:
	return dotted(message) + GUTTER + stamp.rpad(STAMP_WIDTH)

func _done_row(message: String) -> String:
	return TerminalScreen.ink(dotted(message) + GUTTER, Colors.TERM) + TerminalScreen.ink(TerminalScreen.plain(Loc.t(STAMP_OK)), Colors.TERM_HIGH)

func _running_row(message: String, sub: float) -> String:
	var head := message.to_upper()
	return TerminalScreen.ink(head, Colors.TERM_HIGH) + TerminalScreen.ink(".".repeat(_dots_out(head, sub)), Colors.TERM_DIM)

func _pending_row(message: String) -> String:
	return TerminalScreen.ink(dotted(message), Colors.TERM_FAINT)

static func filled_cells(progress: float) -> int:
	return clampi(roundi(clampf(progress, 0.0, 1.0) * ROW_WIDTH), 0, ROW_WIDTH)

func _blink() -> bool:
	return fmod(_elapsed * CURSOR_HZ, 1.0) < 0.6
