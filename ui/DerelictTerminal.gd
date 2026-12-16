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
## In the prologue with the storm set to come, before it hits (OddReturn.wake_pending:
## not in plain play, only the dev panel's storm warp), the robot is here,
## dormant: the boot log names it (WAKE_BOOT_LINE) and the menu is only WAKE UNIT and
## DISCONNECT, the last of the aux power going to the unit. WAKE UNIT types its page, closes
## the terminal, and the robot waking is the storm hitting (OddReturn.storm_hits). The logs
## stay unread until the pilot opens the computer again: after the wake its menu is the
## usual one, and reading the NAV LOG then marks it as any read does.
##
## Raised by a ring on a linked lock (GrateLock), it has that lock's door as its first row: let
## go there, the door opens as the terminal closes. Until the storm there is no NAV LOG: UNIT-7 is asleep, and the
## hauler down on Veld stays unheard of. The CREW LOG read to its end goes to the crew as the
## terminal closes (OddReturn.crew_log_read).
##
## UP/DOWN select, ENTER confirms, ESC leaves (or goes back from a log to the menu). A log
## typing itself out (TerminalLog) is hurried by ENTER or the action key, held, and finished by
## a tap of either, or ESC. While it is open the ship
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
const DAYS_SINCE_LOG := "14,903"

## The boot log's extra line while the robot is dormant here (before the storm).
const WAKE_BOOT_LINE := "UNIT IN CRADLE ... DORMANT"
const WAKE_LABEL := "WAKE UNIT"
const OPEN_DOOR := "UNLOCK HOLD DOOR"
const DOOR_OPENED := "HOLD DOOR"
## Seconds the WAKE UNIT page holds on its last line before the terminal closes.
const WAKE_HOLD := 0.8

const MSG_NAV_LOG := preload("res://entities/Robot/radio/messages/derelict_nav_log.tres")

enum Phase { CLOSED, BOOT, MENU, PAGE }

var computer_key := ""
## The lock whose door this is up for, or null.
var _lock: GrateLock = null
## Its door has been let go, and opens as this closes.
var _releasing := false
## The crew log has been read to its end since this opened.
var _crew_log_read := false
var _phase := Phase.CLOSED
## The rows up now.
var _menu_items: Array[Dictionary]:
	get:
		return _menu.items()
## Bumped by every open and every page: a beat waited out for an older one does nothing.
var _gen := 0

var _frame: TerminalScreen
var _headline: Label
var _boot: TerminalLog
var _menu: TerminalMenu
var _page: TerminalLog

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
		"01  THE OLD RING LIT UP. WE SENT THE TOW THROUGH AHEAD OF US. IT CAME OUT SOMEWHERE. WE STILL HAD ITS BEACON.",
		"02  MATE CUT A PIECE OFF THE RING TO TAKE HOME. IT WENT DARK. NO BEACON. NO TOW.",
		"03  HAULER %s CAME ALONGSIDE. TOOK THE CONTAINERS. SAYS SHE'LL MAKE %s." % [HAULER_NAME, HAULER_PLANET],
		"04  %s CALLED ONCE MORE COMING INTO %s. SHE BLEW A STORES POD ON THE WAY IN. IT'S STILL UP THERE, BEACON ON." % [HAULER_NAME, HAULER_PLANET],
		"05  NO WORD FROM %s SINCE. POWERING DOWN TO KEEP THE LOGS." % HAULER_NAME,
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
		"STORES POD 3 ..... ORBITING %s, BEACON" % HAULER_PLANET,
		"SIGNAL LOST ABOVE THE SURFACE",
		">> POSITION SENT TO YOUR SHIP",
	]

## What UNIT-7's line fills its `{hauler}` and `{planet}` with.
static func radio_vars() -> Dictionary:
	return {"hauler": HAULER_NAME, "planet": HAULER_PLANET}

# --- Layout ------------------------------------------------------------------

func _build_ui() -> void:
	_frame = TerminalScreen.new("MV " + SHIP_NAME)
	add_child(_frame)

	var col := TerminalScreen.column()
	_frame.body.add_child(col)
	_headline = TerminalScreen.headline("")
	col.add_child(TerminalScreen.inset(_headline, 20.0, 20.0))
	_boot = TerminalLog.new()
	col.add_child(TerminalScreen.inset(_boot, 0.0, 20.0))
	_menu = TerminalMenu.new()
	_menu.right_dim = true
	_menu.back.connect(close)
	col.add_child(_menu)
	_page = TerminalLog.new(TerminalScreen.READ)
	_page.custom_minimum_size.x = TerminalScreen.READ_WIDTH
	_page.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_page.add_theme_constant_override("separation", 20)
	col.add_child(TerminalScreen.inset(_page))

# --- Open / close ------------------------------------------------------------

## Open on the computer read under `key` (BigDerelict.computer_key()). The boot log types
## out the first time; a computer already read comes straight up on its menu.
func open(key: String, lock: GrateLock = null) -> void:
	computer_key = key
	_lock = lock
	_releasing = false
	_crew_log_read = false
	_gen += 1
	_page.clear()
	_menu.clear()
	_boot.get_parent().visible = true
	_headline.text = "COMPUTER"
	_frame.set_aside("AUX 4%")
	visible = true
	_frame.animate_in()
	var lines := _boot_lines()
	var out: Array[Dictionary] = []
	for i in lines.size():
		out.append({"text": lines[i], "color": Colors.TERM_HIGH if i == 2 or lines[i] == WAKE_BOOT_LINE else Colors.TERM})
	if (is_read() or (lock and lock.is_heard())) and not wake_pending():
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
	if _releasing and is_instance_valid(_lock):
		_lock.unlock()
	_lock = null
	_releasing = false
	terminal_closed.emit()
	if _crew_log_read:
		get_tree().call_group(OddReturn.GROUP, "crew_log_read")

func is_open() -> bool:
	return visible

## True while a log is typing itself out.
func is_running() -> bool:
	return _boot.is_typing() or _page.is_typing()

## All of a log typing itself out, now.
func finish() -> void:
	_boot.finish()
	_page.finish()

func phase() -> Phase:
	return _phase

## The boot log as it types now: with the dormant unit while it waits to be woken.
func _boot_lines() -> Array[String]:
	var lines := boot_lines()
	if wake_pending():
		lines.append(WAKE_BOOT_LINE)
	return lines

## Whether the robot here is still to be woken (OddReturn.wake_pending): the prologue's
## before the storm.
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
	_headline.text = "COMPUTER"
	_page.clear()
	_boot.get_parent().visible = true
	_menu.visible = true
	var rows: Array[Dictionary] = []
	if _lock:
		var opened := _lock.is_heard() or _releasing
		rows.append({"action": _open_door, "label": DOOR_OPENED if opened else OPEN_DOOR,
			"right": "UNLOCKED" if opened else "LOCKED", "enabled": not opened})
	if wake_pending():
		rows.append({"action": _wake_unit, "label": WAKE_LABEL, "right": "AUX 4%"})
	else:
		rows.append({"action": _show_crew_log, "label": "CREW LOG", "right": "%d ENTRIES" % crew_log_lines().size()})
		if _has_nav_log():
			rows.append({"action": _show_nav_log, "label": "NAV LOG", "right": "SENT" if is_read() else "1 ENTRY"})
	rows.append({"action": close, "label": "DISCONNECT", "right": ""})
	_menu.show_items(rows)
	_frame.set_message("READY")
	_frame.set_hint(Controls.menu_hint("CONFIRM" if _lock else "READ", "DISCONNECT"))

## Not in the prologue (see the top).
func _has_nav_log() -> bool:
	var gs := _game_state()
	return gs == null or not gs.progress.in_prologue() or gs.progress.flagged(Progress.STORM_HIT)

## The door opens as the terminal closes, where it can be seen; the terminal stays up for the logs.
func _open_door() -> void:
	_releasing = true
	_show_menu()
	_frame.set_message("HOLD DOOR UNLOCKED")

# --- Pages ---------------------------------------------------------------------

func _show_crew_log() -> void:
	if await _show_page("CREW LOG", crew_log_lines(), -1):
		_crew_log_read = true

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

## A log's page in place of the menu, typed out line by line (`bright` brighter). Returns
## whether it got to the end with the page still up.
func _show_page(title: String, lines: Array[String], bright: int) -> bool:
	_gen += 1
	_phase = Phase.PAGE
	_headline.text = title
	_boot.get_parent().visible = false
	_menu.visible = false
	_frame.turn_page()
	_frame.set_message("")
	_frame.set_hint(TextHurry.hint())
	var out: Array[Dictionary] = []
	for i in lines.size():
		out.append({"text": lines[i], "color": Colors.TERM_HIGH if i == bright else Colors.TERM})
	_page.type(out, "derelict " + title)
	if not await _page.finished or not visible:
		return false
	_frame.set_message("END OF LOG")
	_frame.set_hint("%s BACK" % Controls.label(&"menu_back"))
	return true

# --- Input -------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed():
		return
	if is_running():
		if (_boot if _boot.is_typing() else _page).handle(event):
			get_viewport().set_input_as_handled()
		return

	var action := Controls.menu_action(event)
	if action == &"" and event.is_action_pressed(&"action"):
		action = &"menu_accept"  # SPACE picks, as it opens
	var taken := false
	match _phase:
		Phase.PAGE:
			taken = _leave_page(action, event.is_echo())
		Phase.MENU:
			taken = _menu.handle(action, event.is_echo())
	if taken:
		get_viewport().set_input_as_handled()

## ENTER or ESC on a log read to its end: back to the menu.
func _leave_page(action: StringName, echo: bool) -> bool:
	if not action in [&"menu_accept", &"menu_back"]:
		return false
	if action == &"menu_accept" and echo:
		return true  # held since the log was typing
	Sfx.play("ui_select" if action == &"menu_accept" else "ui_back")
	_show_menu()
	return true

## Picks the menu row labelled `label` and runs it (for scenarios and tests).
func choose(label: String) -> void:
	_menu.choose(label)

## Every line showing, top to bottom (for scenarios and tests).
func shown_text() -> String:
	var out := PackedStringArray()
	if _boot.get_parent().visible:
		out.append_array(_boot.lines())
	out.append_array(_page.lines())
	return "\n".join(out)

func _game_state() -> GameState:
	return get_tree().get_first_node_in_group("game_state") as GameState if is_inside_tree() else null
