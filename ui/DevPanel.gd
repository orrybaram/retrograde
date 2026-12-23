extends Control
class_name DevPanel

signal closed

const Staging := preload("res://scripts/Staging.gd")

const WINDOW_SIZE := Vector2(820, 460)
const TEXT_SIZE := TerminalWindow.TEXT_SIZE
const SMALL_SIZE := TerminalWindow.SMALL_SIZE
const ROW_HEIGHT := 22.0
const SECTION_WIDTH := 140.0
const VALUE_WIDTH := 150.0

const GAUGE_STEP := 0.1
const STORES_STEP := 1000
const STORES_JUMP := 25000
const GRAVITY_STEP := 1.25
const GRAVITY_LIMIT := Vector2(0.01, 100.0)
const MINIMAP_STEP := 1.25
const MINIMAP_LIMIT := Vector2(1_000.0, 200_000.0)
const HUD_SCALE_STEP := 0.05
const HUD_SCALE_LIMIT := Vector2(0.5, 2.0)
const DAY_JUMP := 10
const ORBIT_DISTANCE := 1.0
const VOID_OVERSHOOT := 2_000.0
const CHUNK_ORDER: Array[int] = [GateChunks.FLOATER, GateChunks.STONE_1, GateChunks.STONE_2, GateChunks.STONE_3]

var gs: GameState = null
var _staging: Staging = null

var _sections: Array[Dictionary] = []
var _section_index := 0
var _rows: Array[Dictionary] = []
var _selected := 0

var _frame: TerminalWindow
var _section_box: VBoxContainer
var _section_title: Label
var _row_box: VBoxContainer
var _scroll: ScrollContainer
var _note: Label
var _row_nodes: Array[Control] = []
var _chunk_note := ""
var _descent_readout: Label


func _ready() -> void:
	visible = false
	if not OS.is_debug_build():
		queue_free()
		return
	add_to_group("dev_panel")
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	gs = get_tree().get_first_node_in_group("game_state") as GameState
	_staging = Staging.new()
	add_child(_staging)
	_build_ui()
	_build_sections()
	_build_descent_readout.call_deferred()


func _build_ui() -> void:
	_frame = TerminalWindow.new(
		WINDOW_SIZE,
		TerminalWindow.spaced_title("DEV"),
		"[TAB] SECTION   [<>] ADJUST   [ENTER] APPLY   [ESC] CLOSE"
	)
	add_child(_frame)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	_frame.body.add_child(row)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = SECTION_WIDTH
	left.add_theme_constant_override("separation", 10)
	left.add_child(TerminalWindow.header("S E C T I O N"))
	_section_box = VBoxContainer.new()
	_section_box.add_theme_constant_override("separation", 2)
	left.add_child(_section_box)
	left.add_child(TerminalWindow.filler())
	row.add_child(left)
	row.add_child(TerminalWindow.rule(true))

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	_section_title = TerminalWindow.header("")
	right.add_child(_section_title)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row_box = VBoxContainer.new()
	_row_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row_box.add_theme_constant_override("separation", 2)
	_scroll.add_child(_row_box)
	right.add_child(_scroll)

	right.add_child(TerminalWindow.rule())
	_note = TerminalWindow.label("", SMALL_SIZE, Colors.PRIMARY_DIM)
	_note.custom_minimum_size.y = 30
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_note)
	row.add_child(right)


func _make_row(row: Dictionary, selected: bool) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = ROW_HEIGHT
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := TerminalWindow.box(Colors.PRIMARY_GHOST if selected else Color.TRANSPARENT, Colors.PRIMARY_DIM, 0)
	if selected:
		bg.border_width_left = 2
		bg.border_color = Colors.PRIMARY
	bg.content_margin_left = 8
	bg.content_margin_right = 8
	panel.add_theme_stylebox_override("panel", bg)

	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	panel.add_child(line)

	var caret := TerminalWindow.label(">" if selected else " ", TEXT_SIZE, Colors.PRIMARY)
	caret.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(caret)
	var name_label := TerminalWindow.label(row["label"], TEXT_SIZE, Colors.PRIMARY)
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(name_label)
	line.add_child(TerminalWindow.spacer())

	var value: Callable = row.get("value", Callable())
	var text := str(value.call()) if value.is_valid() else ("<>" if row["arrows"] else "RUN")
	var value_label := TerminalWindow.label(text, TEXT_SIZE, Colors.TEXT if value.is_valid() else Colors.PRIMARY_DIM)
	value_label.custom_minimum_size.x = VALUE_WIDTH
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(value_label)
	return panel


func open() -> void:
	gs = get_tree().get_first_node_in_group("game_state") as GameState
	visible = true
	get_tree().paused = true
	_build_sections()
	_frame.animate_in(false)


func close() -> void:
	if not visible:
		return
	visible = false
	# Typed as CanvasItem to avoid a class_name cycle with PauseMenu.
	var pause_menu := get_tree().get_first_node_in_group("pause_menu") as CanvasItem
	var log_ui := get_tree().get_first_node_in_group("log_ui") as CanvasItem
	var held: bool = RobotRadio.is_pausing() or (pause_menu != null and pause_menu.visible) \
		or (log_ui != null and log_ui.visible)
	if not held:
		get_tree().paused = false
	closed.emit()


func can_open() -> bool:
	var main := get_tree().get_first_node_in_group("main")
	return main != null and main.has_method("is_playing") and main.is_playing()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key := (event as InputEventKey).keycode

	if not visible:
		if (key == KEY_F1 or key == KEY_QUOTELEFT) and can_open():
			open()
			get_viewport().set_input_as_handled()
		return

	match key:
		KEY_F1, KEY_QUOTELEFT, KEY_ESCAPE:
			close()
		KEY_TAB:
			_cycle_section(-1 if event.shift_pressed else 1)
		KEY_UP:
			_move_selection(-1)
		KEY_DOWN:
			_move_selection(1)
		KEY_LEFT:
			_activate(-1)
		KEY_RIGHT:
			_activate(1)
		KEY_ENTER, KEY_KP_ENTER:
			_activate(0)
		_:
			return
	get_viewport().set_input_as_handled()


func _cycle_section(direction: int) -> void:
	if _sections.is_empty():
		return
	_section_index = (_section_index + direction + _sections.size()) % _sections.size()
	_selected = 0
	_rebuild_rows()


func _move_selection(direction: int) -> void:
	if _rows.is_empty():
		return
	_selected = (_selected + direction + _rows.size()) % _rows.size()
	_refresh()


func _activate(direction: int) -> void:
	if _selected < 0 or _selected >= _rows.size():
		return
	var row := _rows[_selected]
	if direction != 0 and not row["arrows"]:
		return
	row["act"].call(direction)
	if is_instance_valid(self) and visible:
		_rebuild_rows()


func _build_sections() -> void:
	_sections = [
		{"name": "SHIP", "build": _ship_rows},
		{"name": "GRAVITY", "build": _gravity_rows},
		{"name": "DESCENT", "build": _descent_rows},
		{"name": "PROGRESS", "build": _progress_rows},
		{"name": "DAYS", "build": _day_rows},
		{"name": "STATION", "build": _station_rows},
		{"name": "WARP", "build": _warp_rows},
		{"name": "LOOK", "build": _look_rows},
		{"name": "SAVE", "build": _save_rows},
	]
	_section_index = clampi(_section_index, 0, _sections.size() - 1)
	_rebuild_rows()


func _rebuild_rows() -> void:
	_rows = _sections[_section_index]["build"].call()
	_selected = clampi(_selected, 0, maxi(_rows.size() - 1, 0))
	_refresh()


func _refresh() -> void:
	_section_title.text = TerminalWindow.spaced(_sections[_section_index]["name"])
	_frame.dim.visible = _sections[_section_index]["name"] != "LOOK"

	for child in _section_box.get_children():
		child.queue_free()
	for i in _sections.size():
		var picked := i == _section_index
		var name_text: String = _sections[i]["name"]
		var label := TerminalWindow.label(
			("> " if picked else "  ") + name_text,
			TEXT_SIZE,
			Colors.PRIMARY if picked else Colors.PRIMARY_DIM
		)
		_section_box.add_child(label)

	for child in _row_box.get_children():
		child.queue_free()
	_row_nodes.clear()
	for i in _rows.size():
		var node := _make_row(_rows[i], i == _selected)
		_row_box.add_child(node)
		_row_nodes.append(node)

	var note: String = _rows[_selected].get("note", "") if not _rows.is_empty() else ""
	_note.text = note
	_scroll_to_selection()


func _scroll_to_selection() -> void:
	if _selected < 0 or _selected >= _row_nodes.size():
		return
	var node := _row_nodes[_selected]
	await get_tree().process_frame
	if is_instance_valid(node) and is_instance_valid(_scroll):
		_scroll.ensure_control_visible(node)


func _value_row(label: String, note: String, value: Callable, act: Callable) -> Dictionary:
	return {"label": label, "note": note, "value": value, "act": act, "arrows": true}


func _action_row(label: String, note: String, act: Callable) -> Dictionary:
	return {"label": label, "note": note, "act": func(_d: int) -> void: act.call(), "arrows": false}


func _toggle_row(label: String, note: String, read: Callable, write: Callable) -> Dictionary:
	return _value_row(
		label,
		note,
		func() -> String: return "ON" if read.call() else "OFF",
		func(direction: int) -> void:
			write.call(not read.call() if direction == 0 else direction > 0)
	)


func _ship() -> Ship:
	return get_tree().get_first_node_in_group("ship") as Ship


func _ship_rows() -> Array[Dictionary]:
	var ship := _ship()
	if ship == null:
		return [] as Array[Dictionary]
	var rows: Array[Dictionary] = []

	rows.append(_value_row(
		"FUEL",
		"Arrows move the tank a tenth at a time, ENTER fills it.",
		func() -> String: return "%d / %d" % [roundi(ship.drive.fuel), roundi(ship.drive.max_fuel)],
		func(direction: int) -> void:
			ship.drive.fuel = ship.drive.max_fuel if direction == 0 \
				else ship.drive.fuel + direction * ship.drive.max_fuel * GAUGE_STEP
	))

	rows.append(_value_row(
		"CREDITS",
		"Arrows move the balance by %d; ENTER adds %d." % [STORES_STEP, STORES_JUMP],
		func() -> String: return str(gs.stores) if gs else "-",
		func(direction: int) -> void:
			if gs:
				gs.stores = maxi(0, gs.stores + (STORES_JUMP if direction == 0 else direction * STORES_STEP))
	))

	for gear in [[Gear.BOOST, "BOOST"], [Gear.CELL, "BIG CELL"]]:
		var id: String = gear[0]
		rows.append(_toggle_row(
			gear[1],
			"Gear, granted free or taken back; BOOST off puts the regulator back. (A save from before the store counts it owned by its stage.)",
			func() -> bool: return gs != null and Gear.owns(gs.progress, id),
			func(on: bool) -> void:
				if gs == null:
					return
				if on:
					Gear.grant(gs.progress, id)
				else:
					gs.progress.unmark(Progress.OWNED_GEAR, id)
		))

	rows.append(_toggle_row(
		"MARKED PAGES",
		"MOSS's copy of the manual's section 5, with a pilot's marks on it. Owning it puts the section in on day 1 too.",
		func() -> bool: return gs != null and gs.progress.flagged(Progress.MANUAL_MARKED),
		func(on: bool) -> void:
			if gs == null:
				return
			if on:
				gs.progress.flag(Progress.MANUAL_MARKED)
			else:
				gs.progress.clear(Progress.MANUAL_MARKED)
				gs.progress.clear(Progress.MARKS_SEEN)
	))

	rows.append(_toggle_row(
		"SERVICE KEY",
		"The Foreman's key in the manual's lock: the regulator page reads clean. Off, and the bay is as it was before anyone looked in.",
		func() -> bool: return gs != null and gs.progress.flagged(Progress.SERVICE_KEY),
		func(on: bool) -> void:
			if gs == null:
				return
			if on:
				gs.progress.flag(Progress.SERVICE_KEY)
			else:
				gs.progress.clear(Progress.SERVICE_KEY)
				gs.progress.clear(Progress.BAY_LOOKED)
	))

	rows.append(_toggle_row(
		"NO DAMAGE",
		"Hits stop costing cell or killing, so a landing can be got wrong on purpose.",
		func() -> bool: return ship.dev_invulnerable,
		func(on: bool) -> void: ship.dev_invulnerable = on
	))

	rows.append(_toggle_row(
		"INFINITE FUEL",
		"The boost stops drawing on the tank. The readout stays where it is.",
		func() -> bool: return ship.drive.infinite,
		func(on: bool) -> void: ship.drive.infinite = on
	))

	rows.append(_action_row(
		"SPAWN FREIGHT",
		"A test piece of Freight with its Lug just ahead of the nose. SPACE clamps it.",
		func() -> void:
			Freight.spawn_ahead_of(ship)
			close()
	))

	rows.append(_action_row(
		"SPAWN SEED DRAWER",
		"The CALLOW's seed drawer with its Lug just ahead of the nose, out of its pod or from wherever it lies: there is only ever one. SPACE clamps it.",
		func() -> void: _spawn_seed_drawer(ship)
	))

	rows.append(_action_row(
		"STRAND SHIP",
		"Empties the tank, which is what puts the abandon-ship call on the radio.",
		func() -> void:
			ship.drive.fuel = 0.0
			ship.drive.depleted.emit()
			close()
	))

	rows.append(_action_row(
		"CRASH",
		"A fatal hit (Ship.FATAL_DAMAGE): the ship comes apart as it would hitting something at speed.",
		func() -> void:
			ship.dev_invulnerable = false
			ship._last_hit_time = -INF
			ship.take_damage(Ship.FATAL_DAMAGE)
			close()
	))

	rows.append(_action_row(
		"DESTROY SHIP",
		"Blows the ship up, straight to the game-over call.",
		func() -> void:
			ship.dev_invulnerable = false
			ship.explode()
			close()
	))
	return rows


func _progress_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if gs == null:
		return rows

	rows.append(_value_row(
		"MODULES ONLINE",
		"RIGHT powers the next Gate in order, free; ENTER all of them. This is the number the Titan reads, and a Module never goes back offline (RESET ALL STATE).",
		func() -> String: return "%d / %d" % [gs.titan_influence(), Gate.MODULE_COUNT],
		func(direction: int) -> void:
			if direction >= 0:
				_power_modules(Gate.MODULE_COUNT if direction == 0 else 1)
	))

	rows.append(_action_row(
		Names.STATION + " WHOLE",
		"Seats every Section and pushes the wing true: the station whole and dark, the core listening.",
		func() -> void: _staging.seat_sr7()
	))

	rows.append(_value_row(
		Names.STATION + " CORE",
		"RIGHT or ENTER cold-starts it: the station powered and %s awake, for good (RESET ALL STATE)." % "the robot",
		func() -> String: return "ON" if gs.progress.flagged(Progress.CORE_STARTED) else "OFF",
		func(direction: int) -> void:
			if direction < 0:
				return
			_staging.seat_sr7()
			gs.progress.flag(Progress.CORE_STARTED)
			RobotRadio.guide_awake = true
			get_tree().call_group("core_housing", "refresh")
			get_tree().call_group("station_power", "refresh")
			get_tree().call_group("pilot_pads", "refresh")
	))

	rows.append(_value_row(
		"DERELICT BOARDED",
		"RIGHT or ENTER marks the big derelict short of Veld boarded, for good: it stops pinging and the goal moves on to its computer (RESET ALL STATE).",
		func() -> String: return "ON" if gs.progress.holds(Progress.BOARDED_DERELICTS, BigDerelict.FIRST) else "OFF",
		func(direction: int) -> void:
			if direction >= 0:
				gs.progress.mark(Progress.BOARDED_DERELICTS, BigDerelict.FIRST)
	))

	rows.append(_value_row(
		"DERELICT COMPUTER READ",
		"RIGHT or ENTER marks the derelict's computer read, for good: its NAV LOG puts the hauler on Veld on the minimap (RESET ALL STATE).",
		func() -> String: return "ON" if gs.progress.holds(Progress.READ_COMPUTERS, BigDerelict.FIRST) else "OFF",
		func(direction: int) -> void:
			if direction >= 0:
				gs.progress.mark(Progress.READ_COMPUTERS, BigDerelict.FIRST)
	))

	rows.append(_value_row(
		"GATES NAMED",
		"RIGHT or ENTER names every Gate, for good: a name is never taken back (RESET ALL STATE).",
		func() -> String: return "%d / %d" % [gs.progress.list(Progress.IDENTIFIED_GATES).size(), get_tree().get_nodes_in_group("gates").size()],
		func(direction: int) -> void:
			if direction >= 0:
				for gate in get_tree().get_nodes_in_group("gates"):
					gs.progress.mark(Progress.IDENTIFIED_GATES, (gate as Gate).save_key())
	))

	rows.append(_action_row(
		"CHART ALL",
		"Sights every body and puts the belt and the Void on the chart, as if the ship had seen it all.",
		func() -> void: _chart_all()
	))

	rows.append(_action_row(
		"UNCHART",
		"Forgets every sighting, the belt and the Void: the chart goes black but for the station and Gate regions, and whatever is on screen comes straight back.",
		func() -> void:
			gs.progress.clear(Progress.SIGHTED_BODIES)
			gs.progress.clear(Progress.VOID_CHARTED)
			gs.progress.clear(Progress.BELT_CHARTED)
			var chart := get_tree().get_first_node_in_group("system_map")
			if chart and chart.has_method("_prime_charted"):
				chart._prime_charted()
	))

	rows.append(_value_row(
		"CHART OPENED",
		"Whether the star chart has ever been opened. OFF, the bottom-right cue names its key once a Section is found (ChartCue): LEFT takes it back to replay the cue, RIGHT or ENTER marks it.",
		func() -> String: return "ON" if gs.progress.flagged(Progress.CHART_OPENED) else "OFF",
		func(direction: int) -> void:
			if direction < 0:
				gs.progress.clear(Progress.CHART_OPENED)
			else:
				gs.progress.flag(Progress.CHART_OPENED)
	))

	rows.append(_action_row(
		"REPLAY REVEAL",
		"Plays the first-sighting reveal for the body nearest the ship, once the panel closes and the ship is out flying. Changes nothing on the chart.",
		func() -> void: _replay_reveal()
	))

	rows.append(_value_row(
		"CELL",
		"The Aux cell: arrows take or give back a tenth, ENTER refills it.",
		func() -> String:
			if gs.cell.on_reserve():
				return "RESERVE %d / %d s" % [roundi(gs.cell.reserve), roundi(Cell.RESERVE)]
			return "%d / %d s" % [roundi(gs.cell.left), roundi(gs.cell.capacity)],
		func(direction: int) -> void:
			if direction == 0:
				gs.cell.refill()
			else:
				gs.cell.set_left(gs.cell.left + direction * gs.cell.capacity * GAUGE_STEP)
	))

	rows.append(_action_row(
		"EMPTY CELL",
		"Runs the Aux cell out onto its reserve: exhausted (half thrust, flickering sonar) until a rest.",
		func() -> void: gs.cell.empty()
	))

	rows.append(_value_row(
		"DEATHS",
		"The death counter. Nothing shows it, but the save carries it.",
		func() -> String: return str(gs.death_count),
		func(direction: int) -> void:
			gs.death_count = maxi(0, gs.death_count + (0 if direction == 0 else direction))
	))

	rows.append(_action_row(
		"REFILL ORE SEAMS",
		"Clears every seam's regrow timer, so all of them can be harvested again.",
		func() -> void: gs.spent_ore.clear()
	))

	rows.append(_action_row(
		"RESET RADIO TIPS",
		"Forgets the show-once transmissions, so the tutorial lines play again.",
		func() -> void: RobotRadio.reset()
	))

	rows.append(_action_row(
		"RESET VOID CLOCK",
		"Puts the Void's depth and shroud back to zero.",
		func() -> void: VoidZone.reset()
	))

	rows.append(_toggle_row(
		"SEEDS IN THE BAY",
		"ON puts the CALLOW's seed drawer by in SRV-7's bay from wherever it is, its bumps with it, as if towed there (Kit says nothing). OFF puts it back in its pod, unbumped, and undoes the trade with MOSS.",
		func() -> bool: return gs.progress.flagged(Progress.SEEDS_HELD),
		func(on: bool) -> void: _hold_seeds(on)
	))

	rows.append(_value_row(
		"SEED BUMPS",
		"The hard knocks the seed drawer has taken, in the bay or out of it: arrows change the count, ENTER clears it.",
		func() -> String: return str(_staging.seed_bumps()),
		func(direction: int) -> void: _set_seed_bumps(_staging.seed_bumps() + direction if direction != 0 else 0)
	))

	rows.append(_toggle_row(
		"SEEDS TRADED",
		"ON has MOSS swap his stone for the seeds (put by in the bay first if they aren't), as if said aboard: it hangs off his berth. OFF takes the stone back, unless it is fitted, so he can be asked again.",
		func() -> bool: return gs.progress.flagged(Progress.SEEDS_TRADED),
		func(on: bool) -> void: _trade_seeds(on)
	))

	rows.append(_value_row(
		"CHUNKS FITTED",
		"The Veld Gate's chunks back in its ring: arrows fit or take one out (floater first, then stones 1-3), ENTER all four. At four the Module comes online as a real fourth fit does; below it the ring goes dark again.",
		func() -> String: return "%d / %d" % [_fitted_chunks(), GateChunks.COUNT],
		func(direction: int) -> void:
			_fit_chunks(GateChunks.COUNT if direction == 0 else _fitted_chunks() + direction)
	))

	rows.append(_action_row(
		"SPAWN CHUNK AT VELD GATE",
		"The lowest chunk still out of the ring and nowhere in the world, loose just outside its own hole." + _chunk_note,
		func() -> void: _spawn_chunk()
	))
	return rows


func _hold_seeds(on: bool) -> void:
	if on == gs.progress.flagged(Progress.SEEDS_HELD):
		return
	if on:
		gs.progress.flag(Progress.SEEDS_FOUND)
		gs.progress.hold_seeds(_staging.seed_bumps())
		CallowPod.clear_drawers(get_tree())
		return
	_trade_seeds(false)
	gs.progress.clear(Progress.SEEDS_HELD)
	var pod := CallowPod.find(get_tree())
	if pod:
		pod.ensure_drawer()


func _trade_seeds(on: bool) -> void:
	if on == gs.progress.flagged(Progress.SEEDS_TRADED):
		return
	if on:
		_hold_seeds(true)
		gs.progress.flag(Progress.SEEDS_TRADED)
		var carrier := MossCarrier.find(get_tree())
		if carrier:
			carrier.ensure_stone()
		return
	gs.progress.clear(Progress.SEEDS_TRADED)
	var stone := MossCarrier.find_stone(get_tree())
	if stone == null:
		return
	var ship := _ship()
	if ship and ship.freight == stone:
		ship.discard_freight()
	stone.remove_from_group("freight")
	stone.queue_free()


func _set_seed_bumps(n: int) -> void:
	if gs.progress.flagged(Progress.SEEDS_HELD):
		gs.progress.hold_seeds(n)
		return
	var drawer := CallowPod.find_drawer(get_tree())
	if drawer:
		drawer.bumps = maxi(n, 0)


func _spawn_seed_drawer(ship: Ship) -> void:
	var drawer := CallowPod.find_drawer(get_tree())
	if drawer == null:
		drawer = ScrapBlock.make_seeds()
		drawer.bumps = gs.progress.seed_bumps() if gs else 0
		if gs:
			_trade_seeds(false)
			gs.progress.clear(Progress.SEEDS_HELD)
		ship.get_parent().add_child(drawer)
	if drawer.is_loose():
		drawer.place_ahead_of(ship)
	close()


func _module_gates() -> Array[Gate]:
	var gates: Array[Gate] = []
	for node in get_tree().get_nodes_in_group("gates"):
		var gate := node as Gate
		if gate and not gate.is_core:
			gates.append(gate)
	gates.sort_custom(func(a: Gate, b: Gate) -> bool: return a.save_key() < b.save_key())
	return gates


func _power_modules(count: int) -> void:
	for gate in _module_gates():
		if count <= 0:
			return
		if gs.progress.holds(Progress.POWERED_GATES, gate.save_key()):
			continue
		if gate.broken:
			for id in GateChunks.COUNT:
				gs.progress.mark(Progress.FITTED_STONES, str(id))
			gate.ensure_floater()
		gs.progress.mark(Progress.POWERED_GATES, gate.save_key())
		count -= 1


func _broken_gate() -> Gate:
	for node in get_tree().get_nodes_in_group("gates"):
		var gate := node as Gate
		if gate and gate.broken:
			return gate
	return null


func _fitted_chunks() -> int:
	var n := 0
	for id in GateChunks.COUNT:
		if gs.progress.holds(Progress.FITTED_STONES, str(id)):
			n += 1
	return n


func _fit_chunks(n: int) -> void:
	n = clampi(n, 0, GateChunks.COUNT)
	for i in CHUNK_ORDER.size():
		if i < n:
			gs.progress.mark(Progress.FITTED_STONES, str(CHUNK_ORDER[i]))
		else:
			gs.progress.unmark(Progress.FITTED_STONES, str(CHUNK_ORDER[i]))
	var gate := _broken_gate()
	if gate == null:
		return
	if n < GateChunks.COUNT:
		gs.progress.unmark(Progress.POWERED_GATES, gate.save_key())
	gate.ensure_floater()
	if n == GateChunks.COUNT:
		gate.chunk_home(-1)


func _spawn_chunk() -> void:
	var gate := _broken_gate()
	if gate == null:
		_chunk_note = " (No broken Gate in this world.)"
		return
	for id in gate.unfitted_chunks():
		if id == GateChunks.STONE_1 and gs.progress.count(Progress.ARTIFACT_OUT) == 0:
			continue
		if id == GateChunks.STONE_2:
			continue
		if gate.find_chunk(id) == null:
			_chunk_note = ""
			gate.spawn_loose_chunk(id)
			close()
			return
	if gate.unfitted_chunks().is_empty():
		_chunk_note = " (Nothing spawned: all four are fitted.)"
	elif gate.unfitted_chunks() == [GateChunks.STONE_1] and gs.progress.count(Progress.ARTIFACT_OUT) == 0:
		_chunk_note = " (Nothing spawned: stone 1 is still in the TALLOW.)"
	else:
		_chunk_note = " (Nothing spawned: every chunk out of the ring is already loose, in its rock (stone 2) or still in the TALLOW.)"


func _chart_all() -> void:
	for node in get_tree().get_nodes_in_group("planets"):
		var planet := node as Planet
		if planet:
			gs.progress.mark(Progress.SIGHTED_BODIES, planet.save_key())
	gs.progress.flag(Progress.VOID_CHARTED)
	gs.progress.flag(Progress.BELT_CHARTED)


func _replay_reveal() -> void:
	var reveal := get_tree().get_first_node_in_group("discovery_reveal") as DiscoveryReveal
	var ship := _ship()
	if reveal == null or ship == null:
		return
	var nearest: Planet = null
	var best := INF
	for node in get_tree().get_nodes_in_group("planets"):
		var planet := node as Planet
		if planet == null:
			continue
		var gap := ship.global_position.distance_to(planet.global_position) - planet.radius
		if gap < best:
			best = gap
			nearest = planet
	reveal.queue_body(nearest)


func _orbit_planets() -> Array[Planet]:
	var planets: Array[Planet] = []
	for node in get_tree().get_nodes_in_group("planets"):
		var planet := node as Planet
		if planet and planet.planet_type != Planet.PlanetType.SUN:
			planets.append(planet)
	return planets


func _day_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	rows.append(_value_row(
		"DAY",
		"Arrows go a day on or back, re-placing every orbit; ENTER goes back to day one.",
		func() -> String: return str(Calendar.day),
		func(direction: int) -> void:
			Calendar.set_day(Calendar.FIRST_DAY if direction == 0 else Calendar.day + direction)
	))

	rows.append(_value_row(
		"DAY +%d" % DAY_JUMP,
		"Arrows jump %d days on or back, for finding a layout." % DAY_JUMP,
		func() -> String: return str(Calendar.day),
		func(direction: int) -> void:
			Calendar.set_day(Calendar.day + (DAY_JUMP if direction >= 0 else -DAY_JUMP))
	))

	rows.append(_value_row(
		"MOSS",
		"MOSS's carrier over SRV-7: arrows force it IN or OUT whatever the day, ENTER goes back to its schedule (day 2, then every 3rd, MossCarrier.in_on). Forcing isn't saved.",
		func() -> String:
			var carrier := MossCarrier.find(get_tree())
			var shown := "IN" if carrier and carrier.present else "OUT"
			return shown if MossCarrier.force == MossCarrier.Force.AUTO else "%s (FORCED)" % shown,
		func(direction: int) -> void:
			if direction == 0:
				MossCarrier.force = MossCarrier.Force.AUTO
			else:
				MossCarrier.force = MossCarrier.Force.IN if direction > 0 else MossCarrier.Force.OUT
			var carrier := MossCarrier.find(get_tree())
			if carrier:
				carrier.refresh()
	))

	var cycle: int = Almanac.cycle_length()
	if cycle > 1:
		rows.append(_value_row(
			"DAY +%d" % cycle,
			"Arrows jump a whole sky cycle on or back: every orbit lands exactly where it is now. The value is today's place in the cycle.",
			func() -> String: return "SKY %d / %d" % [posmod(Calendar.day - 1, cycle) + 1, cycle],
			func(direction: int) -> void:
				Calendar.set_day(Calendar.day + (cycle if direction >= 0 else -cycle))
		))

	for event in Almanac.Event.values():
		rows.append(_value_row(
			Almanac.event_name(event).replace("_", " "),
			"The next day this happens in the sky (Almanac). RIGHT or ENTER jumps to the one after today.",
			func() -> String:
				if Almanac.happens_on(event):
					return "TODAY"
				var next := Almanac.next_day(event)
				return "-" if next < 0 else "DAY %d" % next,
			func(direction: int) -> void:
				if direction < 0:
					return
				var next := Almanac.next_day(event, Calendar.day + 1)
				if next > 0:
					Calendar.set_day(next)
		))

	return rows


func _gravity_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	rows.append(_value_row(
		"DEBRIS MASS",
		"Arrows scale debris mass by %.2fx a step (base %.4f/px², cap %.1f; ship is 3.0); ENTER puts it back to 1.00." \
			% [GRAVITY_STEP, DebrisNode.DENSITY, DebrisNode.MASS_CAP],
		func() -> String: return "x%.2f" % DebrisNode.dev_mass_scale,
		func(direction: int) -> void:
			DebrisNode.dev_mass_scale = 1.0 if direction == 0 \
				else _gravity_step(DebrisNode.dev_mass_scale, direction)
			for node in get_tree().get_nodes_in_group("debris_nodes"):
				(node as DebrisNode).refresh_mass()
	))

	var bodies := _bodies_by_size()
	if bodies.is_empty():
		return rows

	rows.append(_value_row(
		"ALL BODIES",
		"Arrows scale every Body's pull by %.2fx a step; ENTER puts it back to 1.00." % GRAVITY_STEP,
		func() -> String: return "x%.2f" % Planet.dev_gravity_scale,
		func(direction: int) -> void:
			Planet.dev_gravity_scale = 1.0 if direction == 0 \
				else _gravity_step(Planet.dev_gravity_scale, direction)
			for body in _bodies_by_size():
				body.refresh_mass()
	))

	for node in bodies:
		var planet := node
		rows.append(_value_row(
			planet.planet_name.to_upper(),
			"%s, %d px across. Arrows move this Body alone; ENTER puts it back to its class weight. Trim x%.2f." % [
				PlanetScan.type_name(planet.planet_type), roundi(planet.radius), planet.density_trim],
			func() -> String: return "%s  %d%%" % [PlanetScan.gravity(planet), roundi(_surface_pull_percent(planet))],
			func(direction: int) -> void:
				planet.density_trim = 1.0 if direction == 0 \
					else _gravity_step(planet.density_trim, direction)
				planet.refresh_mass()
		))

	rows.append(_action_row(
		"RESET ALL",
		"Puts the scale and every Body back to the weight the scene ships with.",
		func() -> void:
			Planet.dev_gravity_scale = 1.0
			for body in _bodies_by_size():
				body.density_trim = 1.0
				body.refresh_mass()
	))
	return rows


func _gravity_step(value: float, direction: int) -> float:
	var moved := value * (GRAVITY_STEP if direction > 0 else 1.0 / GRAVITY_STEP)
	return clampf(moved, GRAVITY_LIMIT.x, GRAVITY_LIMIT.y)


func _bodies_by_size() -> Array[Planet]:
	var bodies: Array[Planet] = []
	for node in get_tree().get_nodes_in_group("planets"):
		var planet := node as Planet
		if planet:
			bodies.append(planet)
	bodies.sort_custom(func(a: Planet, b: Planet) -> bool: return a.radius > b.radius)
	return bodies


func _surface_pull_percent(planet: Planet) -> float:
	var ship := _ship()
	if ship == null or ship.thrust_power <= 0.0:
		return 0.0
	var pull: float = planet._get_gravity_strength() / (planet.radius * planet.radius)
	return 100.0 * pull / ship.thrust_power

const DESCENT_STEP := 0.05
const DESCENT_DEFAULTS := {"tolerance": 0.6, "band_inner": 1.1, "band_outer": 2.0, "far_pull": 0.0}

func _descent_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	rows.append(_toggle_row(
		"READOUT",
		"Shows the in-step check on screen while flying (top right): layer, depth, distance against the band, speed against the dust, miss against the tolerance.",
		func() -> bool: return _descent_readout != null and _descent_readout.visible,
		func(on: bool) -> void:
			if _descent_readout:
				_descent_readout.visible = on
	))
	rows.append(_descent_row("TOLERANCE", "tolerance",
		"How far off the dust's velocity still counts as in step, as a share of the dust's speed.",
		func(v: float) -> String: return _percent(v), Vector2(0.05, 2.0)))
	rows.append(_descent_row("BAND INNER", "band_inner",
		"Inner edge of the dust band, in body radii.",
		func(v: float) -> String: return "%.2fR" % v, Vector2(1.0, 3.0)))
	rows.append(_descent_row("BAND OUTER", "band_outer",
		"Outer edge of the dust band, in body radii. An orbit rises %.2fR past it. Bodies with their own band (Rook) ignore this." % PlanetDescent.RISE_PAD,
		func(v: float) -> String: return "%.2fR" % v, Vector2(1.0, 3.0)))
	rows.append(_descent_row("FAR PULL", "far_pull",
		"A body's pull far below, as a share of its whole pull; it eases to whole with the depth.",
		func(v: float) -> String: return _percent(v), Vector2(0.0, 1.0)))
	return rows


func _descent_row(label: String, key: String, note: String, show: Callable, limit: Vector2) -> Dictionary:
	var default: float = DESCENT_DEFAULTS[key]
	return _value_row(
		label,
		"%s ENTER puts it back to %s." % [note, show.call(default)],
		func() -> String: return show.call(_descent_get(key)),
		func(direction: int) -> void:
			var moved := snappedf(_descent_get(key) + direction * DESCENT_STEP, DESCENT_STEP)
			_descent_set(key, default if direction == 0 else clampf(moved, limit.x, limit.y))
	)


static func _descent_get(key: String) -> float:
	match key:
		"tolerance": return PlanetDescent.tolerance
		"band_inner": return PlanetDescent.band_inner
		"band_outer": return PlanetDescent.band_outer
		_: return PlanetDescent.far_pull


static func _descent_set(key: String, v: float) -> void:
	match key:
		"tolerance": PlanetDescent.tolerance = v
		"band_inner": PlanetDescent.band_inner = minf(v, PlanetDescent.band_outer)
		"band_outer": PlanetDescent.band_outer = maxf(v, PlanetDescent.band_inner)
		_: PlanetDescent.far_pull = v


func _build_descent_readout() -> void:
	_descent_readout = TerminalWindow.label("", SMALL_SIZE, Colors.PRIMARY)
	_descent_readout.visible = false
	_descent_readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_descent_readout.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_descent_readout.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_descent_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_descent_readout.position += Vector2(-16, 16)
	get_parent().add_child(_descent_readout)


func _process(_dt: float) -> void:
	if _descent_readout and _descent_readout.visible:
		_descent_readout.text = descent_readout_text(get_tree())


static func descent_readout_text(tree: SceneTree) -> String:
	var tune := "TOL %s  BAND %.2f-%.2fR  FAR PULL %s" % [
		_percent(PlanetDescent.tolerance), PlanetDescent.band_inner, PlanetDescent.band_outer,
		_percent(PlanetDescent.far_pull)]
	var lead: PlanetDescent = null
	for n in tree.get_nodes_in_group(&"planet_descents"):
		var d := n as PlanetDescent
		if d and d.leading:
			lead = d
	if lead == null:
		return "DESCENT  (no field)\n" + tune
	var dust_speed := lead.dust_v.length()
	var miss := lead.rel_v.distance_to(lead.dust_v) / maxf(dust_speed, 0.001)
	var band := PlanetDescent.in_band(lead.dist_ratio * lead.planet.radius, lead.planet.radius, lead.planet.descent_band)
	var along := lead.dust_v.normalized() if dust_speed > 0.0 else Vector2.ZERO
	var lines := PackedStringArray([
		"DESCENT  %s  %s" % [lead.planet.planet_name.to_upper(), PlanetDescent.Layer.keys()[lead.layer]],
		"depth %.2f   pull %s   parallax %.2f" % [lead.depth, _percent(lead.planet.pull_scale), lead.planet.parallax],
		"dist %.2fR   %s" % [lead.dist_ratio, "IN BAND" if band else "out of band"],
		"dust %d   with it %d   across %d" % [
			roundi(dust_speed), roundi(lead.rel_v.dot(along)), roundi(absf(lead.rel_v.cross(along)))],
		"miss %s / tol %s   %s" % [_percent(miss), _percent(PlanetDescent.tolerance), "IN STEP" if lead.in_step else "-"],
		"fins %s" % ("OUT" if lead.fins else "in"),
		tune,
	])
	return "\n".join(lines)


func _settle_parts() -> void:
	var parts := MallowParts.find(get_tree())
	if parts:
		parts.settle()


func _part_state(id: String) -> String:
	if not gs:
		return "-"
	if gs.progress.holds(Progress.GLOBE_PARTS_UP, id) or StationGoods.owns(gs.progress, StationGoods.OBSERVATORY):
		return "UP"
	if gs.progress.holds(Progress.GLOBE_PARTS_IN, id):
		return "IN THE BAY"
	var piece := MallowParts.find_part(get_tree(), id)
	if piece == null:
		return "GONE"
	return "ADRIFT" if piece.is_loose() else "IN TOW"


func _step_part(id: String, direction: int) -> void:
	if not gs or StationGoods.owns(gs.progress, StationGoods.OBSERVATORY):
		return
	if direction < 0:
		MallowParts.clear_part(get_tree(), id)
		gs.progress.unmark(Progress.GLOBE_PARTS_IN, id)
		gs.progress.unmark(Progress.GLOBE_PARTS_UP, id)
		_settle_parts()
		return
	var piece := MallowParts.find_part(get_tree(), id)
	if piece == null:
		return
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if piece.is_loose() and ship and ship.freight == null and ship.carry(piece, true):
		return
	gs.progress.mark(Progress.GLOBE_PARTS_IN, id)
	_settle_parts()


func _station_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	rows.append(_value_row(
		"GLOBE",
		"Arrows or ENTER grant the whole observatory as up from today, or take it back off the ledger, its three parts too: they are adrift round the scrap at Rook again. Without it the plants don't show.",
		func() -> String:
			if not gs or not StationGoods.owns(gs.progress, StationGoods.OBSERVATORY):
				return "OUT"
			return "UP (DAY %d)" % StationGoods.day_bought(gs.progress, StationGoods.OBSERVATORY),
		func(_direction: int) -> void:
			if not gs:
				return
			var bought := StationGoods.day_bought(gs.progress, StationGoods.OBSERVATORY)
			if bought < 0:
				StationGoods.record(gs.progress, StationGoods.OBSERVATORY, Calendar.day)
				return
			gs.progress.unmark(Progress.STATION_GOODS, "%s%s%d" % [StationGoods.OBSERVATORY, StationGoods.SEP, bought])
			gs.progress.clear(Progress.GLOBE_PARTS_IN)
			gs.progress.clear(Progress.GLOBE_PARTS_UP)
			_settle_parts()
	))
	for id in GlobeParts.ALL:
		rows.append(_value_row(
			"PART: " + id.to_upper(),
			"This part of the MALLOW's deck. RIGHT or ENTER steps it on: adrift, to the ship's nose, in the bay (up in the frame the next day). LEFT puts it back adrift at its spot.",
			func() -> String: return _part_state(id),
			func(direction: int) -> void: _step_part(id, direction)
		))
	for id in StationGoods.PLANTS:
		rows.append(_value_row(
			id.to_upper(),
			"Arrows or ENTER grant it as bought today (a sprout; step DAYS to grow it) or take it back off the ledger. Shows the stage it is at in the globe, or OUT.",
			func() -> String:
				if not gs or not StationGoods.owns(gs.progress, id):
					return "OUT"
				var garden := Garden.find(get_tree())
				var shown: String = Garden.STAGE_NAMES[garden.stage(id)] if garden else "?"
				return "%s (DAY %d)" % [shown.to_upper(), StationGoods.day_bought(gs.progress, id)],
			func(_direction: int) -> void:
				if not gs:
					return
				var bought := StationGoods.day_bought(gs.progress, id)
				if bought < 0:
					StationGoods.record(gs.progress, id, Calendar.day)
					return
				gs.progress.unmark(Progress.STATION_GOODS, "%s%s%d" % [id, StationGoods.SEP, bought])
				var garden := Garden.find(get_tree())
				if garden:
					garden.refresh()
		))
	for id in [StationGoods.LIGHTS]:
		rows.append(_value_row(
			"LIGHTS",
			"Arrows or ENTER grant it as bought today or take it back off the ledger. Shows whether it is up on the station (SHOWN, or HIDDEN on the wreck), or OUT.",
			func() -> String:
				if not gs or not StationGoods.owns(gs.progress, id):
					return "OUT"
				var look := StationGoodLook.find(get_tree(), id)
				var shown := "?" if not look else ("SHOWN" if look.shown() else "HIDDEN")
				return "%s (DAY %d)" % [shown, StationGoods.day_bought(gs.progress, id)],
			func(_direction: int) -> void:
				if not gs:
					return
				var bought := StationGoods.day_bought(gs.progress, id)
				if bought < 0:
					StationGoods.record(gs.progress, id, Calendar.day)
					return
				gs.progress.unmark(Progress.STATION_GOODS, "%s%s%d" % [id, StationGoods.SEP, bought])
				var look := StationGoodLook.find(get_tree(), id)
				if look:
					look.refresh()
		))
	return rows


func _warp_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for stage in STORY_WARPS:
		rows.append(_action_row(
			STORY_WARPS[stage][0], STORY_WARPS[stage][1],
			func() -> void: _warp_to_stage(stage)
		))
	rows.append(_action_row(
		STORM_WARP[0], STORM_WARP[1],
		func() -> void: _warp_to_storm()
	))
	rows.append(_action_row(STORM_HITS[0], STORM_HITS[1], _storm_hits))
	if _ship() == null:
		return rows

	rows.append(_action_row(
		"HOME PORT (DOCK)",
		"Warps to Rook's port and docks, as if the ship had flown in and landed.",
		func() -> void: _warp(func() -> void: _staging.redock())
	))

	if BigDerelict.find(get_tree()):
		rows.append(_action_row(
			"DERELICT (BREACH)",
			"Parks off the big derelict short of Veld, still, facing its breach.",
			func() -> void: _warp(func() -> void: _staging.park_at_derelict())
		))
		rows.append(_action_row(
			"DERELICT (RESET)",
			"Resets the big derelict (doors shut, not boarded or seen, computer unread) and parks off its breach, nose in, ready to fly in.",
			func() -> void: _warp(func() -> void: _staging.reset_derelict())
		))
		rows.append(_action_row(
			"DERELICT (BOARD)",
			"Parks at the big derelict's breach and boards it: the ship inside, the world outside frozen.",
			func() -> void: _warp(func() -> void: _staging.board_derelict())
		))

	for node in get_tree().get_nodes_in_group("gates"):
		var gate := node as Gate
		if gate == null or gate.parent_planet == null:
			continue
		var planet_name := gate.parent_planet.name
		rows.append(_action_row(
			"CORE GATE" if gate.is_core else "GATE: %s" % planet_name.to_upper(),
			"Parks on the approach to that Gate's berth, lined up and matched to its orbit.",
			func() -> void: _warp(func() -> void: _staging.park_at_gate(planet_name))
		))

	if _broken_gate() and _broken_gate().rock and not _broken_gate().is_chunk_fitted(GateChunks.STONE_2):
		rows.append(_action_row(
			"GATE ROCK (STONE 2)",
			"Parks off the boulder past the Veld Gate, still, nose on stone 2's Lug (in the rock or not).",
			func() -> void: _warp(func() -> void: _staging.park_at_rock())
		))

	if CallowPod.find(get_tree()) and CallowPod.find_drawer(get_tree()):
		rows.append(_action_row(
			"CALLOW POD (SEED DRAWER)",
			"Parks off the CALLOW's stores pod over Veld, still, nose on the seed drawer's Lug (in the pod or not).",
			func() -> void: _warp(func() -> void: _staging.park_at_drawer())
		))

	for planet in _orbit_planets():
		var planet_name := planet.name
		var distance := planet.scan_radius() * ORBIT_DISTANCE
		rows.append(_action_row(
			"ORBIT: %s" % planet_name.to_upper(),
			"Drops the ship into a circular orbit just clear of the surface.",
			func() -> void: _warp(func() -> void: _staging.park_near_planet(planet_name, distance, 180.0, true))
		))

	for stop: Array in [["EDGE", 0.02], ["QUARTER", 0.25], ["MIDDLE", 0.5]]:
		rows.append(_action_row(
			"BELT: %s" % stop[0],
			"Parks in the asteroid belt on Veld's bearing, still, nose toward the Sun.",
			func() -> void: _warp(func() -> void: _staging.park_in_belt(stop[1]))
		))

	rows.append(_action_row(
		"VOID EDGE",
		"Warps just past the last orbit, where the Void starts its clock.",
		func() -> void: _warp(_warp_to_void)
	))
	return rows

const STORY_WARPS := {
	Progress.Stage.DAY_1: ["STORY: DAY 1", "A new game on the prologue's first day: SRV-7 whole and lit, the ship docked, %s asleep. Everything earned is lost." % "the robot"],
	Progress.Stage.JOB: ["STORY: JOB DAY", "A new game on the morning the Foreman says he has a job but the pilot needs a bigger cell (calendar day 4, the day before Moss comes back). Every morning from here on is picked from what the pilot has (Mornings). Everything earned is lost."],
	Progress.Stage.ORDINARY: ["STORY: ORDINARY SHIFT", "A new game on an ordinary shift before the job is told (calendar day 2): the Foreman keeps it until day 4. Everything earned is lost."],
	Progress.Stage.HEADING: ["STORY: HEADING", "A new game on the day the big cell brings the heading (calendar day 4), both rigs owned: the unknown signal (the derelict short of Veld) comes up with the morning's lines. No storm. Everything earned is lost."],
	Progress.Stage.REMIND: ["STORY: REMINDER", "A new game with the heading given and the TALLOW's stone still aboard her (calendar day 4). Everything earned is lost."],
	Progress.Stage.STONE_OUT: ["STORY: STONE OUT", "A new game with the TALLOW's stone out and not fitted (calendar day 4): it is loose by its hole at the Veld Gate. Everything earned is lost."],
	Progress.Stage.OPEN: ["STORY: OPEN SHIFT", "A new game with the TALLOW's stone fitted in the Veld Gate (calendar day 4): open shifts from here on. Everything earned is lost."],
	Progress.Stage.POST_STORM: ["STORY: POST-STORM", "A new game after the storm, the restore loop: SRV-7 wrecked and dark, the ship adrift beside it. Everything earned is lost."],
}

const STORM_WARP := ["STORY: HEADING + STORM", "A new game on the heading's day with the storm set to come (Progress.STORM_ARMED): the shower builds on the way out to the derelict and the crew's storm lines play inside. The TALLOW has no console now: STORM HITS (below) is the wake. Coming out after it runs the aftermath. Everything earned is lost."]
const STORM_HITS := ["STORM HITS", "With the storm set to come (STORY: HEADING + STORM), the storm hits now, as WAKE UNIT at the old console did (OddReturn.storm_hits): the robot wakes, the crew channel cuts for good, the crew are gone. Use it aboard the derelict: flying out then runs the aftermath. Does nothing without the storm armed."]

func _warp_to_stage(stage: Progress.Stage) -> void:
	close()
	var main := get_tree().get_first_node_in_group("main")
	if main and main.has_method("start_game"):
		await main.start_game(stage, false)
		if stage == Progress.Stage.STONE_OUT:
			_put_stone_out()


func _put_stone_out() -> void:
	var d := BigDerelict.find(get_tree())
	var state := get_tree().get_first_node_in_group("game_state") as GameState
	if state == null or d == null:
		return
	state.progress.mark(Progress.ARTIFACT_OUT, d.key)
	var gate := _broken_gate()
	if gate and gate.find_chunk(GateChunks.STONE_1) == null:
		gate.spawn_loose_chunk(GateChunks.STONE_1)


func _warp_to_storm() -> void:
	await _warp_to_stage(Progress.Stage.HEADING)
	var state := get_tree().get_first_node_in_group("game_state") as GameState
	if state:
		state.progress.flag(Progress.STORM_ARMED)


func _storm_hits() -> bool:
	close()
	var odd := OddReturn.find(get_tree())
	return odd != null and odd.storm_hits()


func _warp(move: Callable) -> void:
	close()
	get_tree().call_group("interior_host", "leave")
	move.call()


func _warp_to_void() -> void:
	var sun: Node2D = null
	for node in get_tree().get_nodes_in_group("planets"):
		var planet := node as Planet
		if planet and planet.planet_type == Planet.PlanetType.SUN:
			sun = planet
			break
	var origin := sun.global_position if sun else Vector2.ZERO
	var ship := _ship()
	var direction := (ship.global_position - origin).normalized() if ship else Vector2.RIGHT
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	_staging.warp_to(origin + direction * (VoidZone.EDGE_RADIUS + VOID_OVERSHOOT))


func _look_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var pixel := get_tree().get_first_node_in_group("pixel_pass") as PixelPass
	var crt := get_tree().get_first_node_in_group("crt") as CRT
	var ui := get_tree().get_first_node_in_group("ui_glow") as UIGlow
	var minimap := get_tree().get_first_node_in_group("minimap") as Minimap
	var hud = get_tree().get_first_node_in_group("hud")

	if ui:
		rows.append(_tune_row("HUD GLOW", "Halo round the flight display's text and meters. 0 is none.", ui, &"hud_glow", 0.05, _percent))
		rows.append(_tune_row("SCOPE GLOW", "Halo on the dial alone: the minimap and its gauges. 0 is none.", ui, &"scope_glow", 0.05, _percent))
	if hud:
		rows.append(_value_row(
			"HUD SIZE",
			"Scales the dashboard - minimap, boost gauge and readouts - from the bottom-left corner, %.2fx a step. ENTER puts it back to %.2fx." % [
				HUD_SCALE_STEP, hud.DEFAULT_DASHBOARD_SCALE],
			func() -> String: return "%.2fx" % hud.dashboard_scale,
			func(direction: int) -> void:
				var moved := snappedf(hud.dashboard_scale + direction * HUD_SCALE_STEP, HUD_SCALE_STEP)
				hud.dashboard_scale = hud.DEFAULT_DASHBOARD_SCALE if direction == 0 \
					else clampf(moved, HUD_SCALE_LIMIT.x, HUD_SCALE_LIMIT.y)
		))

	var boot_log := get_tree().get_first_node_in_group("boot_log") as BootLog
	if boot_log:
		rows.append(_value_row(
			"DIAGNOSTIC SIZE",
			"Font size of the opening's manual diagnostic log, 1pt a step (%d-%d). ENTER puts it back to %d." % [
				BootLog.SIZE_LIMIT.x, BootLog.SIZE_LIMIT.y, BootLog.DEFAULT_SIZE],
			func() -> String: return "%dpt" % boot_log.text_size,
			func(direction: int) -> void:
				boot_log.text_size = BootLog.DEFAULT_SIZE if direction == 0 else boot_log.text_size + direction
		))

	var crew_log := get_tree().get_first_node_in_group("crew_log") as CrewLog
	if crew_log:
		rows.append(_value_row(
			"CHAT SIZE",
			"Font size of the crew's chat, 1pt a step (%d-%d). ENTER puts it back to %d." % [
				CrewLog.SIZE_LIMIT.x, CrewLog.SIZE_LIMIT.y, CrewLog.DEFAULT_SIZE],
			func() -> String: return "%dpt" % crew_log.text_size,
			func(direction: int) -> void:
				crew_log.text_size = CrewLog.DEFAULT_SIZE if direction == 0 else crew_log.text_size + direction
		))

	if minimap:
		rows.append(_value_row(
			"MINIMAP RANGE",
			"World units from the minimap's centre to its rim. RIGHT zooms out, LEFT in, %.2fx a step; ENTER puts it back to %d." % [
				MINIMAP_STEP, roundi(Minimap.DEFAULT_WORLD_RANGE)],
			func() -> String: return "%d" % roundi(minimap.world_range),
			func(direction: int) -> void:
				var moved := minimap.world_range * (MINIMAP_STEP if direction > 0 else 1.0 / MINIMAP_STEP)
				minimap.world_range = Minimap.DEFAULT_WORLD_RANGE if direction == 0 \
					else clampf(moved, MINIMAP_LIMIT.x, MINIMAP_LIMIT.y)
		))

	if pixel == null or crt == null or ui == null:
		return rows

	rows.append(_toggle_row(
		"PIXEL PASS",
		"Re-draws the world as low-res pixel art. The UI stays sharp.",
		func() -> bool: return pixel.enabled,
		func(on: bool) -> void: pixel.enabled = on
	))
	rows.append(_value_row(
		"PIXEL SIZE",
		"Screen px per art pixel. 1 is full res; 2 is 640x360; 4 is Animal Well's 320x180. ENTER puts it back to %dx." % PixelPass.DEFAULTS.pixel_size,
		func() -> String:
			return "%dx  %dx%d" % [pixel.pixel_size, 1280 / int(pixel.pixel_size), 720 / int(pixel.pixel_size)],
		func(direction: int) -> void:
			var sizes := PixelPass.PIXEL_SIZES
			var i := sizes.find(pixel.pixel_size)
			pixel.pixel_size = PixelPass.DEFAULTS.pixel_size if direction == 0 else sizes[clampi(i + direction, 0, sizes.size() - 1)]
	))
	rows.append(_toggle_row(
		"PALETTE",
		"Snaps every world pixel to the nearest Violet Signal color.",
		func() -> bool: return pixel.quantize,
		func(on: bool) -> void: pixel.quantize = on
	))
	rows.append(_tune_row("DITHER", "Ordered dithering under the palette snap, so gradients band less.", pixel, &"dither", 0.1, _percent))

	rows.append(_toggle_row(
		"CRT",
		"Scanlines and bloom over the whole picture, the UI included.",
		func() -> bool: return crt.enabled,
		func(on: bool) -> void: crt.enabled = on
	))
	rows.append(_tune_row("SCANLINES", "How dark the gap between lines runs.", crt, &"scanlines", 0.01, _percent))
	rows.append(_tune_row("LINE HEIGHT", "Screen px per scanline, beam and gap together.", crt, &"line_height", 1.0,
		func(v: float) -> String: return "%dpx" % v))
	rows.append(_toggle_row(
		"GLOW",
		"Bloom off the bright spots: windows, stars, engines, text.",
		func() -> bool: return crt.glow,
		func(on: bool) -> void: crt.glow = on
	))
	rows.append(_tune_row("GLOW STRENGTH", "How hard the bloom pushes.", crt, &"glow_strength", 0.1,
		func(v: float) -> String: return "%.1f" % v))
	rows.append(_tune_row("GLOW THRESHOLD", "How bright a pixel must be before it blooms. Lower spreads it to hulls.", crt, &"glow_threshold", 0.05,
		func(v: float) -> String: return "%.2f" % v))

	rows.append(_tune_row("TEXT GLOW", "Bloom on the terminals alone, on top of the CRT's.", ui, &"text_glow", 0.1,
		func(v: float) -> String: return "%.1f" % v))
	rows.append(_tune_row("GLOW SIZE", "How far the bloom on the terminals and the flight display reaches; each step doubles it.", ui, &"text_glow_size", 1,
		func(v: int) -> String: return "%d" % v))
	rows.append(_tune_row("UI GLITCH", "How often a strip of the UI slips sideways.", ui, &"glitch", 0.05, _percent))
	return rows


func _tune_row(label: String, note: String, target: Node, property: StringName, step: Variant, show: Callable) -> Dictionary:
	var default: Variant = target.get("DEFAULTS")[property]
	return _value_row(
		label,
		"%s ENTER puts it back to %s." % [note, show.call(default)],
		func() -> String: return show.call(target.get(property)),
		func(direction: int) -> void:
			target.set(property, default if direction == 0 else target.get(property) + direction * step)
	)


static func _percent(v: float) -> String:
	return "%d%%" % roundi(v * 100.0)


func _save_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	rows.append(_action_row(
		"SAVE NOW",
		"Writes the full save, the same one docking writes.",
		func() -> void:
			if gs:
				Save.save(gs, _ship())
	))
	rows.append(_action_row(
		"RELOAD SAVE",
		"Reloads the world from the save, as CONTINUE does from the start menu.",
		func() -> void:
			close()
			var main := get_tree().get_first_node_in_group("main")
			if main and main.has_method("load_game") and Save.save_exists():
				main.load_game()
	))
	rows.append(_action_row(
		"DELETE SAVE",
		"Removes the save file. The run in front of you keeps going.",
		func() -> void: DirAccess.remove_absolute(Pilots.save_path())
	))
	rows.append(_action_row(
		"RESET ALL STATE",
		"Stores and every flag back to a fresh run.",
		func() -> void:
			if gs:
				gs.reset_all_state()
			var ship := _ship()
			if ship:
				ship.reset_to_initial_state()
			RobotRadio.reset()
			VoidZone.reset()
	))
	return rows
