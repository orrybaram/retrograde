extends Control
class_name CoreTerminal

signal terminal_closed
signal reboot_requested
signal rest_requested

const TEXT_WIDTH := 650.0
const LOG_HOLD := 0.6

const STATUS_LINES: Array[String] = [
	"AUX BATTERY ....... STANDBY",
	"HULL SECTIONS ..... SEATED",
	"CARGO ARM ......... LOCKED OUT",
	"CORE .............. COLD",
]
const NAME_WIDTH := 19

const REBOOT_LINES: Array[String] = [
	"SEAT .............. OK",
	"CYCLE ............. OK",
	"CORE .............. CAUGHT",
]

var _menu_items: Array[Dictionary]:
	get:
		return _menu.items()
var _missing := PackedStringArray()
var _running := false

var _frame: TerminalScreen
var _plan: StationPlan
var _readout: TerminalLog
var _menu: TerminalMenu
var _log: TerminalLog

func _ready() -> void:
	visible = false
	add_to_group("core_terminal")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()


func _build_ui() -> void:
	_frame = TerminalScreen.new(Names.STATION_FULL)
	add_child(_frame)

	var columns := HBoxContainer.new()
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 0)
	_frame.body.add_child(columns)
	var col := TerminalScreen.column()
	col.custom_minimum_size.x = TEXT_WIDTH
	col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	columns.add_child(col)
	columns.add_child(TerminalScreen.rule(true))
	_plan = StationPlan.new()
	_plan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(_plan)
	col.add_child(TerminalScreen.inset(TerminalScreen.headline("CORE OFFLINE"), 10.0, 10.0))

	_readout = TerminalLog.new()
	col.add_child(TerminalScreen.inset(_readout, 0.0, 10.0))
	_menu = TerminalMenu.new()
	_menu.right_dim = true
	_menu.moved.connect(_readout.finish)
	_menu.back.connect(close)
	col.add_child(_menu)
	_log = TerminalLog.new()
	col.add_child(TerminalScreen.inset(_log))

static func readout(missing: PackedStringArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for line in STATUS_LINES:
		out.append({"text": line, "fault": false})
	if missing.is_empty():
		return out
	out[1] = {"text": status_line("HULL SECTIONS", "OPEN"), "fault": true}
	var at := 2
	for piece in missing:
		out.insert(at, {"text": status_line(piece, "MISSING"), "fault": true})
		at += 1
	return out

static func status_line(what: String, value: String) -> String:
	var dots := maxi(3, NAME_WIDTH - what.length() - 1)
	return "%s %s %s" % [what, ".".repeat(dots), value]


func open(missing := PackedStringArray()) -> void:
	_running = false
	_missing = missing
	_plan.show_missing(missing)
	_log.clear()
	_show_menu(true)
	var whole := missing.is_empty()
	_menu.clear()
	_menu.show_items([
		{"enabled": whole, "action": _on_reboot_pressed, "label": "REBOOT CORE",
			"right": "" if whole else "HULL OPEN"},
		{"enabled": true, "action": rest_requested.emit, "label": "REST", "right": "END DAY"},
		{"enabled": true, "action": close, "label": "DEPART", "right": "UNDOCK", "separator_before": true},
	])
	_frame.set_aside("DAY %03d" % Calendar.day)
	_frame.set_message("STANDING BY")
	_frame.set_hint(Controls.menu_hint("CONFIRM", "LEAVE"))
	visible = true
	_frame.animate_in()
	var lines := _readout_lines()
	_readout.custom_minimum_size.y = lines.size() * TerminalScreen.CELL.y
	_readout.type(lines, "core %d" % missing.size())

func _readout_lines() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for line in readout(_missing):
		out.append({"text": line["text"], "color": Colors.TERM_HIGH if line["fault"] else Colors.TERM})
	return out

func selected_label() -> String:
	return _menu.selected_label()

func is_running() -> bool:
	return _running

func close() -> void:
	if not visible:
		return
	visible = false
	_running = false
	_readout.clear()
	_log.clear()
	terminal_closed.emit()

func _show_menu(shown: bool) -> void:
	_readout.get_parent().visible = shown
	_menu.visible = shown


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var taken := _log.handle(event) if _running else _menu.handle(Controls.menu_action(event), event.is_echo())
	if taken:
		get_viewport().set_input_as_handled()


func _on_reboot_pressed() -> void:
	_running = true
	_show_menu(false)
	_frame.set_message("")
	_frame.set_hint(TextHurry.hint())
	var lines: Array[Dictionary] = []
	for i in REBOOT_LINES.size():
		lines.append({"text": REBOOT_LINES[i], "color": Colors.TERM_HIGH if i == REBOOT_LINES.size() - 1 else Colors.TERM})
	_log.type(lines)
	if not await _log.finished:
		return
	await get_tree().create_timer(LOG_HOLD).timeout
	_running = false
	if not visible:
		return
	close()
	reboot_requested.emit()
