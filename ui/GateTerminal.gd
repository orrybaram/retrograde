extends Control
class_name GateTerminal

## The Gate's own terminal, opened by GateDockedState while the ship sits in the berth.
## No robot, no shopfront: the Titan's hardware talking to itself, and one row asking
## for the Stores to bring this planet's Module online.
##
## REST ends the day with the ship asleep in the berth (Rest); DEPART is always the last
## row, set apart.
##
## UP/DOWN select, ENTER confirms, ESC leaves. Powering types a short boot log
## (TerminalLog), and then the hub comes back showing the Module online. Once it is,
## the hub carries what a link is good for: transit to another powered Gate. A Gate
## gives no fuel; that is SRV-7's.
##
## The Core's Gate at the Sun Station reads the same terminal, but its row asks for
## Modules instead of Stores and does nothing yet: see `_core_row()`.
##
## The broken Veld Gate (Gate.broken) takes no Stores either: until its chunks are all back
## in the ring, its row only counts them (`_stones_row()`).
##
## Built in code; the scene tree holds only the root.

signal terminal_closed
signal gate_powered(gate: Gate)
## A destination was chosen off the transit list; GateDockedState flies it.
signal transit_requested(destination: Gate)
## REST: the pilot sleeps in the berth and the day ends (GateDockedState runs Rest).
signal rest_requested

## The gap above DEPART.
const DEPART_GAP := 20.0
## The beat on the boot log's last line.
const BOOT_HOLD := 0.5

## The hub, or the list of Gates this one is linked to.
enum View {HUB, TRANSIT}

var gate: Gate = null
var gs: GameState = null

var _view := View.HUB
var _menu_items: Array[Dictionary] = []
var _selected_index := 0
var _booting := false

var _frame: TerminalScreen
var _headline: Label
var _subhead: Control
var _rows: VBoxContainer
var _log: TerminalLog

func _ready() -> void:
	visible = false
	add_to_group("gate_terminal")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	gs = get_tree().get_first_node_in_group("game_state") as GameState
	_build_ui()

# --- Layout ------------------------------------------------------------------

func _build_ui() -> void:
	_frame = TerminalScreen.new(Names.GATE_SHOWN)
	add_child(_frame)

	var col := TerminalScreen.column()
	_frame.body.add_child(col)
	_headline = TerminalScreen.headline("")
	col.add_child(TerminalScreen.inset(_headline, 20.0, 20.0))
	## Only the transit list heads itself; the hub's rows carry their own right column.
	_subhead = TerminalScreen.inset(TerminalScreen.text("LINKED GATES", Colors.TERM_DIM))
	_subhead.visible = false
	col.add_child(_subhead)
	_rows = TerminalScreen.column()
	col.add_child(_rows)
	_log = TerminalLog.new()
	col.add_child(TerminalScreen.inset(_log, 20.0))

# --- Open / close ------------------------------------------------------------

func open(target: Gate) -> void:
	gate = target
	if not gs:
		gs = get_tree().get_first_node_in_group("game_state") as GameState
	_booting = false
	_view = View.HUB
	_log.clear()
	_show_hub(true)
	_selected_index = 0
	visible = true
	_frame.set_aside("DAY %03d" % Calendar.day)
	_refresh_hub()
	_frame.animate_in()

## True while the boot log is still typing itself out; the terminal takes no other
## input until it is done.
func is_booting() -> bool:
	return _booting

func close() -> void:
	if not visible:
		return
	visible = false
	_booting = false
	_view = View.HUB
	gate = null
	_log.clear()
	terminal_closed.emit()

# --- Hub ---------------------------------------------------------------------

func _refresh_hub() -> void:
	var core := gate != null and gate.is_core
	var powered := gate != null and gate.is_powered()
	_headline.text = _status_line(core, powered)
	# The HUD already carries the Stores balance; the terminal doesn't repeat it.
	_subhead.visible = false
	_frame.set_hint(Controls.menu_hint("CONFIRM", "LEAVE"))

	_menu_items.clear()
	if core:
		_menu_items.append(_core_row())
	elif gate != null and gate.broken and not powered:
		_menu_items.append(_stones_row())
	elif powered:
		_menu_items.append({
			"enabled": true,
			"action": _open_transit,
			"label": "TRANSIT",
			"right": "%d LINKED" % _linked_count(),
		})
	else:
		var affordable := gate != null and gs != null and gate.can_afford(gs)
		_menu_items.append({
			"enabled": affordable,
			"action": _on_power_pressed,
			"label": "POWER GATE",
			"right": "%d CR" % (gate.power_cost if gate else 0),
			"short": 0 if affordable or gs == null or gate == null else gate.power_cost - gs.stores,
		})
	_menu_items.append({"enabled": true, "action": _on_rest_pressed, "label": "REST", "right": "END DAY"})
	# Always last, and set apart: the way out
	_menu_items.append({"enabled": true, "action": close, "label": "DEPART", "right": "UNDOCK", "separator_before": true})
	_selected_index = clampi(_selected_index, 0, _menu_items.size() - 1)
	_refresh_rows()

func _on_rest_pressed() -> void:
	rest_requested.emit()

func _linked_count() -> int:
	return GateTransit.destinations(gate, get_tree()).size() if gate else 0

# --- Transit -----------------------------------------------------------------

## The Gates this one is linked to, sun outwards. A Gate with its Module online but
## nothing else online to reach says so rather than showing an empty list.
func _refresh_transit() -> void:
	_headline.text = "TRANSIT"
	_subhead.visible = true
	_frame.set_hint(Controls.menu_hint("TRANSIT", "BACK"))

	_menu_items.clear()
	for destination in GateTransit.destinations(gate, get_tree()):
		_menu_items.append({
			"enabled": true,
			"action": _on_destination_pressed.bind(destination),
			"label": GateTransit.label_for(destination),
			"right": "",
		})
	if _menu_items.is_empty():
		_menu_items.append({
			"enabled": false,
			"action": Callable(),
			"label": "NO LINKED GATES",
			"right": "",
		})
	_selected_index = 0
	_refresh_rows()

func _open_transit() -> void:
	_view = View.TRANSIT
	_frame.turn_page()
	_refresh_transit()

func _back_to_hub() -> void:
	_view = View.HUB
	_frame.turn_page()
	_selected_index = 0
	_refresh_hub()

func _on_destination_pressed(destination: Gate) -> void:
	if not GateTransit.can_transit(gate, destination):
		return
	transit_requested.emit(destination)

## The Core is the Titan's sixth part, not a Module, so it gets its own headline.
func _status_line(core: bool, powered: bool) -> String:
	if core:
		return "CORE OFFLINE"
	return "MODULE ONLINE" if powered else "MODULE OFFLINE"

## The Core's Gate asks for Modules, not Stores. Until all five are online the row is
## dim and says only that; the player counts the Modules from the Gates themselves, not
## from a tally here. At five it offers the Core. Taking it does nothing yet — what
## happens when the Core comes online is a later endgame issue — so the row logs a
## placeholder and leaves every bit of state alone.
func _core_row() -> Dictionary:
	if gate != null and gate.modules_ready(gs):
		return {
			"enabled": true,
			"action": _on_core_power_pressed,
			"label": "POWER CORE",
			"right": "",
		}
	return {
		"enabled": false,
		"action": Callable(),
		"label": "POWER INSUFFICIENT",
		"right": "MODULES OFFLINE",
	}

## A broken Gate's row: how many of its chunks are back in the ring. Nothing to choose: the
## Gate powers itself with the last one.
func _stones_row() -> Dictionary:
	return {
		"enabled": false,
		"action": Callable(),
		"label": "STONES",
		"right": "%d/%d" % [gate.fitted_count(), GateChunks.COUNT],
	}

func _on_core_power_pressed() -> void:
	print("[GateTerminal] POWER CORE: the Core's Gate is inert until the endgame lands.")

## The boot log speaks for itself: the hub's readouts step aside while it runs rather
## than sit above it saying the Module is still offline.
func _show_hub(shown: bool) -> void:
	_headline.visible = shown
	_rows.visible = shown

func _refresh_rows() -> void:
	_clear(_rows)
	for i in _menu_items.size():
		if _menu_items[i].get("separator_before", false):
			_rows.add_child(TerminalScreen.gap(DEPART_GAP, true))
		var item := _menu_items[i]
		_rows.add_child(TerminalScreen.row(item["label"], item.get("right", ""), i == _selected_index,
			{"dim": not item["enabled"]}))
	var short: int = _menu_items[_selected_index].get("short", 0) if not _menu_items.is_empty() else 0
	_frame.set_message("%d CR SHORT" % short if short > 0 else "STANDING BY")

# --- Input -------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not event.is_pressed():
		return
	var action := Controls.menu_action(event)

	if _booting:
		# The launch key hurries the log too: nothing undocks from in here.
		if TextHurry.is_press(event):
			_log.press()
			get_viewport().set_input_as_handled()
		elif action != &"":
			if action == &"menu_back":
				_log.finish()
			get_viewport().set_input_as_handled()
		return
	if action == &"menu_accept" and event.is_echo():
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
			if _view == View.TRANSIT:
				_back_to_hub()
			else:
				close()
			get_viewport().set_input_as_handled()

## Rows the player can't take stay selectable, so the cost of a Gate they can't
## afford yet can still be read off the terminal.
func _move_selection(direction: int) -> void:
	if _menu_items.is_empty():
		return
	var n := _menu_items.size()
	_selected_index = (_selected_index + direction + n) % n
	_refresh_rows()

func _activate_selection() -> void:
	if _selected_index < 0 or _selected_index >= _menu_items.size():
		return
	var item := _menu_items[_selected_index]
	if item["enabled"] and item["action"]:
		Sfx.play("ui_select")
		item["action"].call()
	else:
		Sfx.play("ui_deny")  # a Gate it can't afford, a Core short of Modules

# --- Powering ----------------------------------------------------------------

func _on_power_pressed() -> void:
	if not gate or not gs or not gate.power(gs):
		return
	var powered_gate := gate
	gate_powered.emit(powered_gate)
	await _run_boot_log()
	if visible and gate == powered_gate:
		_log.clear()
		_show_hub(true)
		_view = View.HUB
		_selected_index = 0
		_refresh_hub()

## What the Gate says to itself as the Module wakes: three lines, typed.
func _run_boot_log() -> void:
	_booting = true
	_show_hub(false)
	_frame.set_message("")
	_frame.set_hint(TextHurry.hint())
	_log.type([
		{"text": "POWER ........ OK"},
		{"text": "LINK ......... OK"},
		{"text": "MODULE ....... ONLINE", "color": Colors.TERM_HIGH},
	])
	if not await _log.finished:
		return
	await get_tree().create_timer(BOOT_HOLD).timeout
	_booting = false

func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
