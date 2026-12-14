extends Control
class_name CoreTerminal

## SRV-7's dock terminal while the core is cold, opened by LandedState
## when the ship docks at a port nobody is awake to run. Not UNIT-7 and not the hub: the
## station's own maintenance console, on the core's standby battery, reporting what it can
## see and offering the one thing it can do.
##
## Until every piece of SRV-7 is home the readout lists what is missing and REBOOT CORE is
## there but grayed out: the cursor passes over it. REST sits below it, and DEPART is
## always the last row, set apart. Beside it all is a plan of the station (StationPlan), what is
## missing dotted in its place.
##
## The readout types itself out the first time it is seen, and the rows don't wait for it.
## UP/DOWN select, ENTER confirms, ESC leaves. REBOOT CORE types a short log (TerminalLog), then closes and asks for the reboot (`reboot_requested`); LandedState hands that
## to the core (CoreHousing.reboot) and the wake plays out on the station itself.
##
## Built in code; the scene tree holds only the root.

signal terminal_closed
## The player chose to reboot the core; the log has finished.
signal reboot_requested
## REST: the pilot sleeps on the dock and the day ends (LandedState runs Rest).
signal rest_requested

## The gap above DEPART.
const DEPART_GAP := 20.0
## The readout and the rows; the plan has the rest.
const TEXT_WIDTH := 650.0
## The beat on the log's last line before the console closes.
const LOG_HOLD := 0.6

## What the console can see before anything is asked of it, on a station that has just
## had its last piece put back. One still out puts HULL SECTIONS at OPEN and a MISSING line
## under it for each piece (`readout`).
const STATUS_LINES: Array[String] = [
	"AUX BATTERY ....... STANDBY",
	"HULL SECTIONS ..... SEATED",
	"CARGO ARM ......... LOCKED OUT",
	"CORE .............. COLD",
]
## The width the readout's names are dotted out to.
const NAME_WIDTH := 19

## What the core says to itself as it comes back: the placard's two operations, done for
## the player. The last line is the one the whole of Act 1 was for.
const REBOOT_LINES: Array[String] = [
	"SEAT .............. OK",
	"CYCLE ............. OK",
	"CORE .............. CAUGHT",
]

var _menu_items: Array[Dictionary] = []
## The pieces of SRV-7 still out when the console was opened (CoreHousing.missing_pieces).
var _missing := PackedStringArray()
var _selected_index := 0
var _running := false

var _frame: TerminalScreen
var _plan: StationPlan
var _readout: TerminalLog
var _rows: VBoxContainer
var _log: TerminalLog

func _ready() -> void:
	visible = false
	add_to_group("core_terminal")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()

# --- Layout ------------------------------------------------------------------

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
	_rows = TerminalScreen.column()
	col.add_child(_rows)
	_log = TerminalLog.new()
	col.add_child(TerminalScreen.inset(_log))

## The readout for a station with `missing` pieces still out: each line's text and whether
## it is a fault. Whole, it is STATUS_LINES and nothing is.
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

## `NAME ........ VALUE`, the name dotted out to NAME_WIDTH.
static func status_line(what: String, value: String) -> String:
	var dots := maxi(3, NAME_WIDTH - what.length() - 1)
	return "%s %s %s" % [what, ".".repeat(dots), value]

# --- Open / close ------------------------------------------------------------

## Open on a station with `missing` pieces still out (CoreHousing.missing_pieces): the
## readout lists them and REBOOT CORE can't be taken until there are none.
func open(missing := PackedStringArray()) -> void:
	_running = false
	_missing = missing
	_plan.show_missing(missing)
	_log.clear()
	_show_menu(true)
	var whole := missing.is_empty()
	_menu_items = [
		{"enabled": whole, "action": _on_reboot_pressed, "label": "REBOOT CORE",
			"right": "" if whole else "HULL OPEN"},
		{"enabled": true, "action": rest_requested.emit, "label": "REST", "right": "END DAY"},
		# Always last, and set apart: the way out
		{"enabled": true, "action": close, "label": "DEPART", "right": "UNDOCK", "separator_before": true},
	]
	_selected_index = _first_enabled()
	_refresh_rows()
	_frame.set_aside("DAY %03d" % Calendar.day)
	_frame.set_message("STANDING BY")
	_frame.set_hint(Controls.menu_hint("CONFIRM", "LEAVE"))
	visible = true
	_frame.animate_in()
	var lines := _readout_lines()
	# All its room from the start, so the rows under it hold still as it types
	_readout.custom_minimum_size.y = lines.size() * TerminalScreen.CELL.y
	_readout.type(lines, "core %d" % missing.size())

## The readout as it types, a fault brighter than the rest.
func _readout_lines() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for line in readout(_missing):
		out.append({"text": line["text"], "color": Colors.TERM_HIGH if line["fault"] else Colors.TERM})
	return out

func _first_enabled() -> int:
	for i in _menu_items.size():
		if _menu_items[i]["enabled"]:
			return i
	return 0

## The label of the row under the cursor ("" with none).
func selected_label() -> String:
	if _selected_index < 0 or _selected_index >= _menu_items.size():
		return ""
	return _menu_items[_selected_index]["label"]

## True while the reboot log is typing itself out; the terminal takes no other input.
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
	_rows.visible = shown

func _refresh_rows() -> void:
	_clear(_rows)
	for i in _menu_items.size():
		if _menu_items[i].get("separator_before", false):
			_rows.add_child(TerminalScreen.gap(DEPART_GAP, true))
		var item := _menu_items[i]
		_rows.add_child(TerminalScreen.row(item["label"], item["right"], i == _selected_index and item["enabled"],
			{"dim": not item["enabled"], "right_dim": true}))

# --- Input -------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not event.is_pressed():
		return
	var action := Controls.menu_action(event)

	if _running:
		if TextHurry.is_press(event):
			_log.press()
			get_viewport().set_input_as_handled()
		elif action != &"":
			if action == &"menu_back":
				_log.finish()
			get_viewport().set_input_as_handled()
		return
	if action != &"" and event.is_echo() and action == &"menu_accept":
		return

	match action:
		&"menu_up":
			_move_selection(-1)
			Sfx.play("ui_move")
			get_viewport().set_input_as_handled()
		&"menu_down":
			_move_selection(1)
			Sfx.play("ui_move")
			get_viewport().set_input_as_handled()
		&"menu_accept":
			_activate_selection()
			get_viewport().set_input_as_handled()
		&"menu_back":
			Sfx.play("ui_back")
			close()
			get_viewport().set_input_as_handled()

## Step the cursor, passing over rows that can't be taken.
func _move_selection(direction: int) -> void:
	var n := _menu_items.size()
	if n == 0:
		return
	var i := _selected_index
	for _step in n:
		i = (i + direction + n) % n
		if _menu_items[i]["enabled"]:
			_selected_index = i
			break
	_readout.finish()
	_refresh_rows()

func _activate_selection() -> void:
	if _selected_index < 0 or _selected_index >= _menu_items.size():
		return
	var item := _menu_items[_selected_index]
	var action: Callable = item["action"]
	if item["enabled"] and action.is_valid():
		Sfx.play("ui_select")
		action.call()

# --- Reboot ------------------------------------------------------------------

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

func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
