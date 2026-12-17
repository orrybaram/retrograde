extends Control
class_name GateTerminal

signal terminal_closed
signal gate_powered(gate: Gate)
signal transit_requested(destination: Gate)
signal rest_requested

const BOOT_HOLD := 0.5

enum View {HUB, TRANSIT}

var gate: Gate = null
var gs: GameState = null

var _view := View.HUB
var _menu_items: Array[Dictionary]:
	get:
		return _menu.items()
var _booting := false

var _frame: TerminalScreen
var _headline: Label
var _subhead: Control
var _menu: TerminalMenu
var _log: TerminalLog

func _ready() -> void:
	visible = false
	add_to_group("gate_terminal")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	gs = get_tree().get_first_node_in_group("game_state") as GameState
	_build_ui()


func _build_ui() -> void:
	_frame = TerminalScreen.new(Names.GATE_SHOWN)
	add_child(_frame)

	var col := TerminalScreen.column()
	_frame.body.add_child(col)
	_headline = TerminalScreen.headline("")
	col.add_child(TerminalScreen.inset(_headline, 20.0, 20.0))
	_subhead = TerminalScreen.inset(TerminalScreen.text("LINKED GATES", Colors.TERM_DIM))
	_subhead.visible = false
	col.add_child(_subhead)
	_menu = TerminalMenu.new()
	_menu.rests_on_disabled = true
	_menu.moved.connect(_say_short)
	_menu.back.connect(_on_back)
	col.add_child(_menu)
	_log = TerminalLog.new()
	col.add_child(TerminalScreen.inset(_log, 20.0))


func open(target: Gate) -> void:
	gate = target
	if not gs:
		gs = get_tree().get_first_node_in_group("game_state") as GameState
	_booting = false
	_view = View.HUB
	_log.clear()
	_show_hub(true)
	_menu.clear()
	visible = true
	_frame.set_aside("DAY %03d" % Calendar.day)
	_refresh_hub()
	_frame.animate_in()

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


func _refresh_hub() -> void:
	var core := gate != null and gate.is_core
	var powered := gate != null and gate.is_powered()
	_headline.text = _status_line(core, powered)
	_subhead.visible = false
	_frame.set_hint(Controls.menu_hint("CONFIRM", "LEAVE"))

	var items: Array[Dictionary] = []
	if core:
		items.append(_core_row())
	elif gate != null and gate.broken and not powered:
		items.append(_stones_row())
	elif powered:
		items.append({
			"enabled": true,
			"action": _open_transit,
			"label": "TRANSIT",
			"right": "%d LINKED" % _linked_count(),
		})
	else:
		var affordable := gate != null and gs != null and gate.can_afford(gs)
		items.append({
			"enabled": affordable,
			"action": _on_power_pressed,
			"label": "POWER GATE",
			"right": "%d CR" % (gate.power_cost if gate else 0),
			"short": 0 if affordable or gs == null or gate == null else gate.power_cost - gs.stores,
		})
	items.append({"enabled": true, "action": _on_rest_pressed, "label": "REST", "right": "END DAY"})
	items.append({"enabled": true, "action": close, "label": "DEPART", "right": "UNDOCK", "separator_before": true})
	_menu.show_items(items)
	_say_short()

func _say_short() -> void:
	var short: int = _menu.selected_item().get("short", 0)
	_frame.set_message("%d CR SHORT" % short if short > 0 else "STANDING BY")

func _on_rest_pressed() -> void:
	rest_requested.emit()

func _linked_count() -> int:
	return GateTransit.destinations(gate, get_tree()).size() if gate else 0


func _refresh_transit() -> void:
	_headline.text = "TRANSIT"
	_subhead.visible = true
	_frame.set_hint(Controls.menu_hint("TRANSIT", "BACK"))

	var items: Array[Dictionary] = []
	for destination in GateTransit.destinations(gate, get_tree()):
		items.append({
			"enabled": true,
			"action": _on_destination_pressed.bind(destination),
			"label": GateTransit.label_for(destination),
			"right": "",
		})
	if items.is_empty():
		items.append({
			"enabled": false,
			"action": Callable(),
			"label": "NO LINKED GATES",
			"right": "",
		})
	_menu.clear()
	_menu.show_items(items)
	_say_short()

func _open_transit() -> void:
	_view = View.TRANSIT
	_frame.turn_page()
	_refresh_transit()

func _back_to_hub() -> void:
	_view = View.HUB
	_frame.turn_page()
	_menu.clear()
	_refresh_hub()

func _on_back() -> void:
	if _view == View.TRANSIT:
		_back_to_hub()
	else:
		close()

func _on_destination_pressed(destination: Gate) -> void:
	if not GateTransit.can_transit(gate, destination):
		return
	transit_requested.emit(destination)

func _status_line(core: bool, powered: bool) -> String:
	if core:
		return "CORE OFFLINE"
	return "MODULE ONLINE" if powered else "MODULE OFFLINE"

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

func _stones_row() -> Dictionary:
	return {
		"enabled": false,
		"action": Callable(),
		"label": "STONES",
		"right": "%d/%d" % [gate.fitted_count(), GateChunks.COUNT],
	}

func _on_core_power_pressed() -> void:
	print("[GateTerminal] POWER CORE: the Core's Gate is inert until the endgame lands.")

func _show_hub(shown: bool) -> void:
	_headline.visible = shown
	_menu.visible = shown


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var taken := _log.handle(event) if _booting else _menu.handle(Controls.menu_action(event), event.is_echo())
	if taken:
		get_viewport().set_input_as_handled()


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
		_menu.clear()
		_refresh_hub()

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
