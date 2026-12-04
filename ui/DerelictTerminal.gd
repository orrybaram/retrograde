extends Control
class_name DerelictTerminal

## The big derelict's own computer, opened by the Interior when the ship parks at the
## console (Interior.console_position()). Not UNIT-7 and not SRV-7: a dead bulk carrier's
## logs, on the last of its aux power. It types a short boot log, then offers CREW LOG,
## NAV LOG and DISCONNECT.
##
## Reading the NAV LOG (read_nav_log) marks Progress.READ_COMPUTERS with the derelict's
## `computer_key` (BigDerelict.computer_key()): the hauler on Veld hears it and pins its
## minimap marker (HaulerWreck), the goal moves on (Objectives), and UNIT-7 says so on the
## radio (MSG_NAV_LOG, show-once). Read again, it marks and says nothing.
##
## On the prologue's DAY_3 with the storm set to come, before it hits (OddReturn.wake_pending:
## not plain day 3 any more, only the dev panel's storm warp), the robot is here,
## dormant: the boot log names it (WAKE_BOOT_LINE) and the menu is only WAKE UNIT and
## DISCONNECT, the last of the aux power going to the unit. WAKE UNIT types its page, closes
## the terminal, and the robot waking is the storm hitting (OddReturn.storm_hits). The logs
## stay unread until the pilot opens the computer again: after the wake its menu is the
## usual one, and reading the NAV LOG then marks it as any read does.
##
## UP/DOWN select, ENTER confirms, ESC leaves (or goes back from a log to the menu). A log
## typing itself out is skipped by ENTER, ESC or the action key. While it is open the ship
## takes no input (FlyingState.ui_blocks_input) and the radio waits (RadioPanel).
##
## Built in code; the scene tree holds only the root (Main.tscn, %DerelictTerminal).

signal terminal_closed

## The names in the logs. Placeholders, all here: the carrier, what it was, the hauler that
## took its containers, and where she was headed. UNIT-7's line reads them through `vars`.
const SHIP_NAME := Names.DERELICT
const SHIP_CLASS := "BULK CARRIER"
const HAULER_NAME := "CALLOW"
const HAULER_PLANET := "VELD"
const DAYS_SINCE_LOG := "2,113"

## The boot log's extra line while the robot is dormant here (DAY_3, before the storm).
const WAKE_BOOT_LINE := "UNIT IN CRADLE ... DORMANT"
const WAKE_LABEL := "WAKE UNIT"
## Seconds the WAKE UNIT page holds on its last line before the terminal closes.
const WAKE_HOLD := 0.8

const MSG_NAV_LOG := preload("res://entities/Robot/radio/messages/derelict_nav_log.tres")

const WINDOW_SIZE := Vector2(560, 320)
const TEXT_SIZE := TerminalWindow.TEXT_SIZE
const ROW_HEIGHT := 26.0
const RIGHT_WIDTH := 130.0

## Log pacing: characters a second, the beat between lines, and the hold at the end.
const LOG_CHARS_PER_SEC := 40.0
const LOG_LINE_GAP := 0.25

enum Phase { CLOSED, BOOT, MENU, PAGE }

var computer_key := ""
var _phase := Phase.CLOSED
var _menu_items: Array[Dictionary] = []
var _selected_index := 0
var _running := false
var _skip := false
## Bumped by every open and every page: a log still typing for an older one stops.
var _gen := 0

var _frame: TerminalWindow
var _status: Label
var _boot: VBoxContainer
var _rows: VBoxContainer
var _page: VBoxContainer

func _ready() -> void:
	visible = false
	add_to_group("derelict_terminal")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()

# --- What it says --------------------------------------------------------------

static func boot_lines() -> Array[String]:
	return [
		"AUX POWER ........ 4%",
		"CORE ............. COLD",
		"MV %s / %s" % [SHIP_NAME, SHIP_CLASS],
		"LAST CREW LOG %s DAYS AGO" % DAYS_SINCE_LOG,
	]

static func crew_log_lines() -> Array[String]:
	return [
		"01  THE GATE WENT DARK BEHIND US AND OUR TOW WENT WITH IT. NO WAY ON.",
		"02  HAULER %s CAME ALONGSIDE. TOOK THE CONTAINERS. SAYS SHE'LL MAKE %s." % [HAULER_NAME, HAULER_PLANET],
		"03  NO WORD FROM %s SINCE. POWERING DOWN TO KEEP THE LOGS." % HAULER_NAME,
	]

## The WAKE UNIT page, typed before the robot wakes.
static func wake_lines() -> Array[String]:
	return [
		"ROUTING AUX POWER TO UNIT ...",
		"UNIT ............. WARM",
		"UNIT ............. AWAKE",
	]

static func nav_log_lines() -> Array[String]:
	return [
		"LAST CONTACT ..... HAULER %s" % HAULER_NAME,
		"HEADING .......... %s, DESCENDING" % HAULER_PLANET,
		"SIGNAL LOST ABOVE THE SURFACE",
		">> POSITION SENT TO YOUR SHIP",
	]

## What UNIT-7's line fills its `{hauler}` and `{planet}` with.
static func radio_vars() -> Dictionary:
	return {"hauler": HAULER_NAME, "planet": HAULER_PLANET}

# --- Layout ------------------------------------------------------------------

func _build_ui() -> void:
	_frame = TerminalWindow.new(WINDOW_SIZE, TerminalWindow.spaced_title("MV " + SHIP_NAME), "")
	add_child(_frame)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_frame.body.add_child(col)

	_status = TerminalWindow.header("")
	col.add_child(_status)
	col.add_child(TerminalWindow.rule())

	_boot = VBoxContainer.new()
	_boot.add_theme_constant_override("separation", 4)
	col.add_child(_boot)

	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 2)
	col.add_child(_rows)

	_page = VBoxContainer.new()
	_page.add_theme_constant_override("separation", 8)
	_page.visible = false
	col.add_child(_page)

	col.add_child(TerminalWindow.filler())

## One selectable row: `> LABEL            right`.
func _make_row(item: Dictionary, selected: bool) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = ROW_HEIGHT
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := TerminalWindow.box(Colors.PRIMARY_GHOST if selected else Color.TRANSPARENT, Colors.PRIMARY_DIM, 0)
	if selected:
		bg.border_width_left = 2
		bg.border_color = Colors.PRIMARY
	bg.content_margin_left = 10
	bg.content_margin_right = 10
	panel.add_theme_stylebox_override("panel", bg)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)

	var caret := TerminalWindow.label(">" if selected else " ", TEXT_SIZE, Colors.PRIMARY)
	caret.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caret)
	var name_label := TerminalWindow.label(item["label"], TEXT_SIZE, Colors.PRIMARY)
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_label)
	row.add_child(TerminalWindow.spacer())
	var right := TerminalWindow.label(item["right"], TEXT_SIZE, Colors.PRIMARY_DIM)
	right.custom_minimum_size.x = RIGHT_WIDTH
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(right)
	return panel

# --- Open / close ------------------------------------------------------------

## Open on the computer read under `key` (BigDerelict.computer_key()). The boot log types
## out the first time; a computer already read comes straight up on its menu.
func open(key: String) -> void:
	computer_key = key
	_gen += 1
	var gen := _gen
	_running = false
	_skip = false
	_selected_index = 0
	_clear(_boot)
	_clear(_page)
	_clear(_rows)
	_page.visible = false
	_boot.visible = true
	_status.text = TerminalWindow.spaced("COMPUTER")
	visible = true
	_frame.animate_in()
	if is_read() and not wake_pending():
		var lines := _boot_lines()
		for i in lines.size():
			_boot.add_child(_line_label(lines[i], Colors.CREAM if i == 2 else Colors.PRIMARY, TEXT_SIZE))
		_show_menu()
		return
	_phase = Phase.BOOT
	_running = true
	_frame.set_hint(EventBus.inline_key_prompt("action", "SKIP"))
	var lines := _boot_lines()
	for i in lines.size():
		if not visible or gen != _gen:
			return
		await _type_line(_boot, lines[i], Colors.CREAM if i == 2 or lines[i] == WAKE_BOOT_LINE else Colors.PRIMARY, TEXT_SIZE)
		if not _skip and visible:
			await get_tree().create_timer(LOG_LINE_GAP).timeout
	if gen != _gen:
		return
	_running = false
	if visible and _phase == Phase.BOOT:
		_show_menu()

func close() -> void:
	if not visible:
		return
	_gen += 1
	visible = false
	_running = false
	_phase = Phase.CLOSED
	_clear(_page)
	terminal_closed.emit()

func is_open() -> bool:
	return visible

## True while a log is typing itself out.
func is_running() -> bool:
	return _running

func phase() -> Phase:
	return _phase

## The boot log as it types now: with the dormant unit while it waits to be woken.
func _boot_lines() -> Array[String]:
	var lines := boot_lines()
	if wake_pending():
		lines.append(WAKE_BOOT_LINE)
	return lines

## Whether the robot here is still to be woken (OddReturn.wake_pending): the prologue's
## DAY_3, before the storm.
func wake_pending() -> bool:
	var gs := _game_state()
	return gs != null and OddReturn.wake_pending(gs.progress)

## Whether this computer's NAV LOG has been read (Progress.READ_COMPUTERS).
func is_read() -> bool:
	var gs := _game_state()
	return gs != null and computer_key != "" and gs.progress.holds(Progress.READ_COMPUTERS, computer_key)

## The NAV LOG has been read: marks it (Progress.READ_COMPUTERS, `computer_key`) and puts
## UNIT-7 on the radio. Returns true only for the read that marked it; after that it marks
## and says nothing.
func read_nav_log() -> bool:
	var gs := _game_state()
	if gs == null or computer_key == "":
		return false
	if not gs.progress.mark(Progress.READ_COMPUTERS, computer_key):
		return false
	EventBus.radio_message_requested.emit(MSG_NAV_LOG.with_vars(radio_vars()))
	return true

func _show_menu() -> void:
	_phase = Phase.MENU
	_status.text = TerminalWindow.spaced("COMPUTER")
	_page.visible = false
	_clear(_page)
	_boot.visible = true
	_rows.visible = true
	if wake_pending():
		_menu_items = [
			{"action": _wake_unit, "label": WAKE_LABEL, "right": "AUX 4%"},
			{"action": close, "label": "DISCONNECT", "right": ""},
		]
	else:
		_menu_items = [
			{"action": _show_crew_log, "label": "CREW LOG", "right": "%d ENTRIES" % crew_log_lines().size()},
			{"action": _show_nav_log, "label": "NAV LOG", "right": "SENT" if is_read() else "1 ENTRY"},
			{"action": close, "label": "DISCONNECT", "right": ""},
		]
	_selected_index = clampi(_selected_index, 0, _menu_items.size() - 1)
	_refresh_rows()
	_frame.set_hint(Controls.menu_hint("READ", "DISCONNECT"))

func _refresh_rows() -> void:
	_clear(_rows)
	for i in _menu_items.size():
		_rows.add_child(_make_row(_menu_items[i], i == _selected_index))

# --- Pages ---------------------------------------------------------------------

func _show_crew_log() -> void:
	await _show_page("CREW LOG", crew_log_lines(), -1)

## WAKE UNIT: the page types out, the terminal closes, and the robot wakes as the storm
## hits (OddReturn.storm_hits).
func _wake_unit() -> void:
	if not await _show_page(WAKE_LABEL, wake_lines(), wake_lines().size() - 1):
		return
	# A beat on AWAKE before the robot's face takes over
	var gen := _gen
	await get_tree().create_timer(WAKE_HOLD).timeout
	if visible and gen == _gen:
		wake_unit()

## The robot here wakes, now: the terminal closes and the storm hits (OddReturn). Returns
## whether it did (only while wake_pending).
func wake_unit() -> bool:
	if not wake_pending():
		return false
	close()
	get_tree().call_group(OddReturn.GROUP, "storm_hits")
	return not wake_pending()

func _show_nav_log() -> void:
	var lines := nav_log_lines()
	if await _show_page("NAV LOG", lines, lines.size() - 1):
		read_nav_log()

## A log's page in place of the menu, typed out line by line (`bright` in cream). Returns
## whether it got to the end with the page still up.
func _show_page(title: String, lines: Array[String], bright: int) -> bool:
	_gen += 1
	var gen := _gen
	_phase = Phase.PAGE
	_status.text = TerminalWindow.spaced(title)
	_boot.visible = false
	_rows.visible = false
	_clear(_page)
	_page.visible = true
	_running = true
	_skip = false
	_frame.set_hint(EventBus.inline_key_prompt("action", "SKIP"))
	for i in lines.size():
		if not visible or gen != _gen:
			return false
		await _type_line(_page, lines[i], Colors.CREAM if i == bright else Colors.PRIMARY, TEXT_SIZE)
		if not _skip and visible:
			await get_tree().create_timer(LOG_LINE_GAP).timeout
	if not visible or gen != _gen:
		return false
	_running = false
	_frame.set_hint("%s BACK" % Controls.label(&"menu_back"))
	return true

# --- Input -------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed():
		return
	var action := Controls.menu_action(event)

	if _running:
		if action in [&"menu_accept", &"menu_back"] or event.is_action_pressed(&"action"):
			_skip = true
			get_viewport().set_input_as_handled()
		return

	if action == &"" and event.is_action_pressed(&"action"):
		action = &"menu_accept"  # SPACE picks, as it opens

	match _phase:
		Phase.PAGE:
			if action in [&"menu_accept", &"menu_back"]:
				Sfx.play("ui_select" if action == &"menu_accept" else "ui_back")
				_show_menu()
				get_viewport().set_input_as_handled()
		Phase.MENU:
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

func _move_selection(direction: int) -> void:
	var n := _menu_items.size()
	if n == 0:
		return
	_selected_index = (_selected_index + direction + n) % n
	_refresh_rows()

func _activate_selection() -> void:
	if _selected_index < 0 or _selected_index >= _menu_items.size():
		return
	var action: Callable = _menu_items[_selected_index]["action"]
	if action.is_valid():
		Sfx.play("ui_select")
		action.call()

## Picks the menu row labelled `label` and runs it (for scenarios and tests).
func choose(label: String) -> void:
	for i in _menu_items.size():
		if _menu_items[i]["label"] == label:
			_selected_index = i
			_refresh_rows()
			_activate_selection()
			return

## Every line showing, top to bottom (for scenarios and tests).
func shown_text() -> String:
	var out: Array[String] = []
	for box in [_boot, _page]:
		if not box.visible:
			continue
		for child in box.get_children():
			if child is RichTextLabel:
				out.append((child as RichTextLabel).get_parsed_text())
			elif child is Label:
				out.append((child as Label).text)
	return "\n".join(out)

# --- Typing --------------------------------------------------------------------

func _line_label(text: String, color: Color, font_size: int) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = false
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("normal_font_size", font_size)
	label.add_theme_color_override("default_color", color)
	label.add_theme_constant_override("line_separation", 3)
	label.text = text
	return label

func _type_line(into: VBoxContainer, text: String, color: Color, font_size: int) -> void:
	var label := _line_label("", color, font_size)
	into.add_child(label)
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

func _game_state() -> GameState:
	return get_tree().get_first_node_in_group("game_state") as GameState if is_inside_tree() else null
