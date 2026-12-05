extends Control
class_name CoreTerminal

## SRV-7's dock terminal while the core is cold, opened by LandedState
## when the ship docks at a port nobody is awake to run. Not UNIT-7 and not the hub: the
## station's own maintenance console, on the core's standby battery, reporting what it can
## see and offering the one thing it can do.
##
## Until every piece of SRV-7 is home the readout lists what is missing and REBOOT CORE is
## there but grayed out: the cursor passes over it. REST sits below it, and DEPART is
## always the last row, set apart.
##
## UP/DOWN select, ENTER confirms, ESC leaves. REBOOT CORE types a short log the launch key
## skips, then closes and asks for the reboot (`reboot_requested`); LandedState hands that
## to the core (CoreHousing.reboot) and the wake plays out on the station itself.
##
## Built in code; the scene tree holds only the root.

signal terminal_closed
## The player chose to reboot the core; the log has finished.
signal reboot_requested
## REST: the pilot sleeps on the dock and the day ends (LandedState runs Rest).
signal rest_requested

const WINDOW_SIZE := Vector2(560, 300)
## Each readout line past STATUS_LINES' four grows the window by this much.
const LINE_HEIGHT := 18.0
## The gap above DEPART.
const DEPART_GAP := 12.0
const TEXT_SIZE := TerminalWindow.TEXT_SIZE
const SMALL_SIZE := TerminalWindow.SMALL_SIZE
const ROW_HEIGHT := 26.0
const RIGHT_WIDTH := 130.0

## Log pacing: characters a second, the beat between lines, and the hold at the end.
const LOG_CHARS_PER_SEC := 27.0
const LOG_LINE_GAP := 0.32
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
var _skip := false

var _frame: TerminalWindow
var _status: Label
var _readout: VBoxContainer
var _rows: VBoxContainer
var _log: VBoxContainer

func _ready() -> void:
	visible = false
	add_to_group("core_terminal")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()

# --- Layout ------------------------------------------------------------------

func _build_ui() -> void:
	_frame = TerminalWindow.new(WINDOW_SIZE, TerminalWindow.spaced_title(Names.STATION_FULL), "")
	add_child(_frame)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_frame.body.add_child(col)

	_status = TerminalWindow.header(TerminalWindow.spaced("CORE OFFLINE"))
	col.add_child(_status)
	col.add_child(TerminalWindow.rule())

	_readout = VBoxContainer.new()
	_readout.add_theme_constant_override("separation", 2)
	col.add_child(_readout)

	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 2)
	col.add_child(_rows)

	_log = VBoxContainer.new()
	_log.add_theme_constant_override("separation", 4)
	_log.visible = false
	col.add_child(_log)

	col.add_child(TerminalWindow.filler())

## One selectable row: `> LABEL            right`, dim when it can't be taken.
func _make_row(item: Dictionary, selected: bool) -> Control:
	var enabled: bool = item["enabled"]
	return TerminalWindow.menu_row(item["label"], item["right"], selected and enabled,
		ROW_HEIGHT, RIGHT_WIDTH, enabled)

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
	_skip = false
	_missing = missing
	_clear(_log)
	_log.visible = false
	_fill_readout()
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
	var lines := _readout.get_child_count()
	_frame.resize(WINDOW_SIZE + Vector2(0, DEPART_GAP + LINE_HEIGHT * maxi(0, lines - STATUS_LINES.size())))
	_frame.set_hint(Controls.menu_hint("CONFIRM", "LEAVE"))
	visible = true
	_frame.animate_in()

func _fill_readout() -> void:
	_clear(_readout)
	for line in readout(_missing):
		_readout.add_child(TerminalWindow.label(line["text"], SMALL_SIZE,
			Colors.DANGER if line["fault"] else Colors.PRIMARY_DIM))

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
	_clear(_log)
	terminal_closed.emit()

func _show_menu(shown: bool) -> void:
	_readout.visible = shown
	_rows.visible = shown

func _refresh_rows() -> void:
	_clear(_rows)
	for i in _menu_items.size():
		if _menu_items[i].get("separator_before", false):
			_rows.add_child(TerminalWindow.gap(DEPART_GAP))
		_rows.add_child(_make_row(_menu_items[i], i == _selected_index))

# --- Input -------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not event.is_pressed():
		return
	var action := Controls.menu_action(event)

	if _running:
		if action in [&"menu_accept", &"menu_back"] or event.is_action_pressed(&"action"):
			_skip = true
			get_viewport().set_input_as_handled()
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
	await _run_log()
	if not visible:
		return
	close()
	reboot_requested.emit()

func _run_log() -> void:
	_running = true
	_show_menu(false)
	_clear(_log)
	_log.visible = true
	_frame.set_hint(EventBus.inline_key_prompt("action", "SKIP"))
	for i in REBOOT_LINES.size():
		if not visible:
			break
		var last := i == REBOOT_LINES.size() - 1
		await _type_line(REBOOT_LINES[i], Colors.CREAM if last else Colors.PRIMARY)
		if not _skip and visible:
			await get_tree().create_timer(LOG_LINE_GAP).timeout
	if visible and not _skip:
		await get_tree().create_timer(LOG_HOLD).timeout
	_running = false

func _type_line(text: String, color: Color) -> void:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("normal_font_size", TEXT_SIZE)
	label.add_theme_color_override("default_color", color)
	_log.add_child(label)

	var typer := Typewriter.new()
	typer.chars_per_second = LOG_CHARS_PER_SEC
	label.add_child(typer)
	typer.setup(label)
	if _skip:
		typer.show_immediate(text)
		return
	typer.type_text(text)
	while typer.is_typing():
		if _skip or not visible:
			typer.skip()
			break
		await get_tree().process_frame

func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
