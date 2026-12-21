extends Control
class_name DerelictTerminal

signal terminal_closed

const SHIP_NAME := Names.DERELICT
const SHIP_CLASS := &"DERELICT_BULK_CARRIER"
const HAULER_NAME := "CALLOW"
const HAULER_PLANET := "VELD"
const DAYS_SINCE_LOG := "14,903"

const WAKE_BOOT_LINE := &"DERELICT_UNIT_IN_CRADLE_DORMANT"
const WAKE_LABEL := &"DERELICT_WAKE_UNIT"
const ROW := "%-18s%s"
const WAKE_HOLD := 0.8

const MSG_NAV_LOG := preload("res://entities/Robot/radio/messages/derelict_nav_log.tres")

enum Phase { CLOSED, BOOT, MENU, PAGE }

var computer_key := ""
var _port: DataPort = null
var _releasing := false
var _crew_log_read := false
var _phase := Phase.CLOSED
var _menu_items: Array[Dictionary]:
	get:
		return _menu.items()
var _gen := 0

var _frame: TerminalScreen
var _headline: Label
var _boot: TerminalLog
var _plan: TallowPlan
var _verbs: Array[StringName] = []
var _menu: TerminalMenu
var _page: TerminalLog

func _ready() -> void:
	visible = false
	add_to_group("derelict_terminal")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()


static func boot_lines() -> Array[String]:
	return [
		Loc.t(&"DERELICT_PORT_LINKED"),
		Loc.t(&"DERELICT_AUX_POWER_4"),
		Loc.t(&"DERELICT_CORE_COLD"),
		"MV %s / %s" % [SHIP_NAME, Loc.t(SHIP_CLASS)],
		Loc.t(&"DERELICT_LAST_CREW_LOG_DAYS_AGO") % DAYS_SINCE_LOG,
	]

static func crew_log_lines() -> Array[String]:
	return [
		Loc.t(&"DERELICT_01_THE_OLD_RING_LIT_UP"),
		Loc.t(&"DERELICT_02_MATE_CUT_A_PIECE_OFF"),
		Loc.t(&"DERELICT_03_HAULER_CAME_ALONGSIDE_TOOK_THE") % [HAULER_NAME, HAULER_PLANET],
		Loc.t(&"DERELICT_04_CALLED_ONCE_MORE_COMING_INTO") % [HAULER_NAME, HAULER_PLANET],
		Loc.t(&"DERELICT_05_NO_WORD_FROM_SINCE_POWERING") % HAULER_NAME,
	]

static func wake_lines() -> Array[String]:
	return [
		Loc.t(&"DERELICT_ROUTING_AUX_POWER_TO_UNIT"),
		Loc.t(&"DERELICT_UNIT_WARM"),
		Loc.t(&"DERELICT_UNIT_AWAKE"),
	]

static func nav_log_lines() -> Array[String]:
	return [
		Loc.t(&"DERELICT_LAST_CONTACT_HAULER") % HAULER_NAME,
		Loc.t(&"DERELICT_HEADING_DESCENDING") % HAULER_PLANET,
		Loc.t(&"DERELICT_STORES_POD_3_ORBITING_BEACON") % HAULER_PLANET,
		Loc.t(&"DERELICT_SIGNAL_LOST_ABOVE_THE_SURFACE"),
		Loc.t(&"DERELICT_POSITION_SENT_TO_YOUR_SHIP"),
	]

static func radio_vars() -> Dictionary:
	return {"hauler": HAULER_NAME, "planet": HAULER_PLANET}


func _build_ui() -> void:
	_frame = TerminalScreen.new("MV " + SHIP_NAME)
	add_child(_frame)

	var col := TerminalScreen.column()
	_frame.body.add_child(col)
	_headline = TerminalScreen.headline("")
	col.add_child(TerminalScreen.inset(_headline, 20.0, 20.0))
	_boot = TerminalLog.new()
	col.add_child(TerminalScreen.inset(_boot, 0.0, 20.0))
	_plan = TallowPlan.new()
	col.add_child(_plan)
	_menu = TerminalMenu.new()
	_menu.rests_on_disabled = true
	_menu.clickable = true
	_menu.moved.connect(_show_pick)
	_menu.back.connect(close)
	col.add_child(_menu)
	_page = TerminalLog.new(TerminalScreen.READ)
	_page.custom_minimum_size.x = TerminalScreen.READ_WIDTH
	_page.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_page.add_theme_constant_override("separation", 20)
	col.add_child(TerminalScreen.inset(_page))


func open(key: String, port: DataPort = null, stowed: Array[Array] = []) -> void:
	computer_key = key
	_port = port
	_plan.stowed = stowed
	_releasing = false
	_crew_log_read = false
	_gen += 1
	_page.clear()
	_menu.clear()
	_show_parts(true, false)
	_frame.set_aside(Loc.t(&"DERELICT_AUX"))
	visible = true
	_frame.animate_in()
	var lines := _boot_lines()
	var out: Array[Dictionary] = []
	for i in lines.size():
		out.append({"text": lines[i], "color": Colors.TERM_HIGH if i == 3 or lines[i] == Loc.t(WAKE_BOOT_LINE) else Colors.TERM})
	if (is_read() or is_unlocked()) and not wake_pending():
		_boot.show_all(out)
		_show_menu()
		return
	_phase = Phase.BOOT
	_frame.set_message("")
	_frame.set_hint(TextHurry.hint())
	_boot.type(out, "derelict boot %d" % out.size())
	if await _boot.finished and visible and _phase == Phase.BOOT:
		_show_menu()

func close() -> void:
	if not visible:
		return
	_gen += 1
	visible = false
	_phase = Phase.CLOSED
	_boot.clear()
	_page.clear()
	if _releasing and is_instance_valid(_port):
		_port.unlock()
	_port = null
	_releasing = false
	terminal_closed.emit()
	if _crew_log_read:
		get_tree().call_group(OddReturn.GROUP, "crew_log_read")

func is_unlocked() -> bool:
	return _releasing or (is_instance_valid(_port) and _port.is_unlocked())

func is_open() -> bool:
	return visible

func is_running() -> bool:
	return _boot.is_typing() or _page.is_typing()

func finish() -> void:
	_boot.finish()
	_page.finish()

func phase() -> Phase:
	return _phase

func _boot_lines() -> Array[String]:
	var lines := boot_lines()
	if wake_pending():
		lines.append(Loc.t(WAKE_BOOT_LINE))
	return lines

func wake_pending() -> bool:
	var gs := _game_state()
	return gs != null and OddReturn.wake_pending(gs.progress)

func is_read() -> bool:
	var gs := _game_state()
	return gs != null and computer_key != "" and gs.progress.holds(Progress.READ_COMPUTERS, computer_key)

func read_nav_log() -> bool:
	var gs := _game_state()
	if gs == null or computer_key == "":
		return false
	if not gs.progress.mark(Progress.READ_COMPUTERS, computer_key):
		return false
	EventBus.radio_message_requested.emit(MSG_NAV_LOG.with_vars(radio_vars()))
	return true

func _show_parts(boot: bool, plan: bool) -> void:
	_headline.get_parent().visible = false
	_boot.get_parent().visible = boot
	_plan.visible = plan
	_menu.visible = plan

func _show_menu() -> void:
	_phase = Phase.MENU
	_page.clear()
	_show_parts(false, true)
	var open := is_unlocked()
	var rows: Array[Dictionary] = []
	_verbs.clear()
	_add_row(rows, Loc.t(&"DERELICT_HOLD") % 1, Loc.t(&"DERELICT_DOOR_UNLOCKED") if open else Loc.t(&"DERELICT_DOOR_LOCKED"),
		&"" if open else &"DERELICT_UNLOCK", _open_door)
	_add_row(rows, Loc.t(&"DERELICT_HOLD") % 2, Loc.t(&"DERELICT_CARGO_DOORS_OPEN"))
	_add_row(rows, Loc.t(&"DERELICT_HOLD") % 3, Loc.t(&"DERELICT_YOU_ARE_HERE"))
	if wake_pending():
		_add_row(rows, Loc.t(&"DERELICT_CREW_CABIN"), Loc.t(WAKE_BOOT_LINE), WAKE_LABEL, _wake_unit)
	else:
		_add_row(rows, Loc.t(&"DERELICT_CREW_CABIN"), Loc.t(&"DERELICT_LOG_ENTRIES") % crew_log_lines().size(), &"DERELICT_READ", _show_crew_log)
		if _has_nav_log():
			_add_row(rows, Loc.t(&"DERELICT_NAV_LOG"), Loc.t(&"DERELICT_SENT") if is_read() else Loc.t(&"DERELICT_1_ENTRY"), &"DERELICT_READ", _show_nav_log)
	_menu.show_items(rows)
	_frame.set_message(Loc.t(&"DERELICT_HOLD_DOOR_UNLOCKED") if open else Loc.t(&"COMMON_READY"))
	_show_pick()

func _add_row(rows: Array[Dictionary], part: String, state: String, verb := &"", action := Callable()) -> void:
	_verbs.append(verb)
	rows.append({"label": ROW % [part, state], "right": Loc.t(verb) if verb != &"" else "", "enabled": verb != &"", "action": action})

func _show_pick() -> void:
	var at := _menu_items.find(_menu.selected_item())
	_plan.show_state(at, is_unlocked())
	var verb := _verbs[at] if at >= 0 else &""
	var leave := Loc.t(&"DERELICT_DISCONNECT")
	_frame.set_hint(Controls.menu_hint(Loc.t(verb), leave) if verb != &"" \
		else Loc.t(&"DERELICT_HINT_LOOK") % [Controls.nav_label(), Controls.label(&"menu_back"), leave])

func _has_nav_log() -> bool:
	var gs := _game_state()
	return gs == null or not gs.progress.in_prologue() or gs.progress.flagged(Progress.STORM_HIT)

func _open_door() -> void:
	_releasing = true
	_show_menu()


func _show_crew_log() -> void:
	if await _show_page(Loc.t(&"DERELICT_CREW_LOG"), crew_log_lines(), -1):
		_crew_log_read = true

func _wake_unit() -> void:
	if not await _show_page(Loc.t(WAKE_LABEL), wake_lines(), wake_lines().size() - 1):
		return
	var gen := _gen
	await get_tree().create_timer(WAKE_HOLD).timeout
	if visible and gen == _gen:
		wake_unit()

func wake_unit() -> bool:
	if not wake_pending():
		return false
	close()
	get_tree().call_group(OddReturn.GROUP, "storm_hits")
	return not wake_pending()

func _show_nav_log() -> void:
	var lines := nav_log_lines()
	if await _show_page(Loc.t(&"DERELICT_NAV_LOG"), lines, lines.size() - 1):
		read_nav_log()

func _show_page(title: String, lines: Array[String], bright: int) -> bool:
	_gen += 1
	_phase = Phase.PAGE
	_headline.text = title
	_show_parts(false, false)
	_headline.get_parent().visible = true
	_frame.turn_page()
	_frame.set_message("")
	_frame.set_hint(TextHurry.hint())
	var out: Array[Dictionary] = []
	for i in lines.size():
		out.append({"text": lines[i], "color": Colors.TERM_HIGH if i == bright else Colors.TERM})
	_page.type(out, "derelict " + title)
	if not await _page.finished or not visible:
		return false
	_frame.set_message(Loc.t(&"DERELICT_END_OF_LOG"))
	_frame.set_hint(Loc.t(&"DERELICT_BACK") % Controls.label(&"menu_back"))
	return true


func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed():
		return
	if is_running():
		if (_boot if _boot.is_typing() else _page).handle(event):
			get_viewport().set_input_as_handled()
		return

	var action := Controls.menu_action(event)
	if action == &"" and event.is_action_pressed(&"action"):
		action = &"menu_accept"
	var taken := false
	match _phase:
		Phase.PAGE:
			taken = _leave_page(action, event.is_echo())
		Phase.MENU:
			taken = _menu.handle(action, event.is_echo())
	if taken:
		get_viewport().set_input_as_handled()

func _leave_page(action: StringName, echo: bool) -> bool:
	if not action in [&"menu_accept", &"menu_back"]:
		return false
	if action == &"menu_accept" and echo:
		return true
	Sfx.play("ui_select" if action == &"menu_accept" else "ui_back")
	_show_menu()
	return true

func choose(part: String) -> void:
	for item in _menu_items:
		if (item["label"] as String).begins_with(part):
			_menu.choose(item["label"])
			return

func shown_text() -> String:
	var out := PackedStringArray()
	if _boot.get_parent().visible:
		out.append_array(_boot.lines())
	out.append_array(_page.lines())
	if _menu.visible:
		for item in _menu_items:
			out.append("%s  %s" % [item["label"], item["right"]])
	return "\n".join(out)

func _game_state() -> GameState:
	return get_tree().get_first_node_in_group("game_state") as GameState if is_inside_tree() else null
