extends Control
class_name SpacePortDialogue

## Docked at a port, or at MOSS's carrier: one window (WINDOW_SIZE) with one page up in it.
##
## A port opens on StationPage: coming aboard, the crew who are about, heading back out and
## turning in, which ends the day (Rest). SRV-7 sells nothing: MOSS does, off his carrier. With
## a Component in its Cradle or on the hull it also offers the ship (ShipPage), where they are
## fitted and taken off; BACK returns to the talk. A port nobody runs (SRV-7 before its core
## starts, SpacePort.is_open) is met by the core's console instead (CoreTerminal, LandedState).
##
## Docked at MOSS's carrier (MossCarrier) it opens as his (open_at_trader), titled for the
## carrier, straight onto his page (TraderPage): coming aboard and talking to him as a text
## adventure, his stock (TraderStock) on its own screen inside it. No resting there: only a
## berth at home ends the day. Leaving the talk closes the dialogue; the ship undocks on thrust.

var ship: Ship = null
var spaceport: SpacePort = null
var gs: GameState = null

var _selected_index: int = 0
## The ship page's rows.
var _menu_items: Array[Dictionary] = []
## "station", "ship" or "trader" (MOSS's page): which page is up.
var _page := "station"
## Open aboard MOSS's carrier (open_at_trader), not at a port.
var _trader := false

const TITLE := "/ S P A C E   P O R T /"
## The title aboard MOSS's carrier.
const TRADER_TITLE := "/ M O S S ' S   C A R R I E R /"
## The gap above BACK.
const DEPART_GAP := CoreTerminal.DEPART_GAP
## The one size, whatever page is up: nothing resizes.
const WINDOW_SIZE := Vector2(800, 480)

signal dialogue_closed
## REST: the pilot sleeps on the dock and the day ends (LandedState runs Rest).
signal rest_requested
## Something was bought, traded for or heard (LandedState saves).
signal purchased

# Node references (built in _ready)
var _frame: TerminalWindow = null
var _page_header: Label = null
var _page_rule: Control = null
## Takes up the space under the ship page's rows; the others fill the window themselves.
var _filler: Control = null
var _station_page: StationPage = null
var _ship_page: ShipPage = null
var _trader_page: TraderPage = null

func _ready() -> void:
	visible = false
	add_to_group("spaceport_dialogue")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ship = get_tree().get_first_node_in_group("ship") as Ship
	gs = get_tree().get_first_node_in_group("game_state") as GameState

	_build_ui()

func _build_ui() -> void:
	for child in get_children():
		child.queue_free()

	_frame = TerminalWindow.new(WINDOW_SIZE, TITLE, "")
	add_child(_frame)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_frame.body.add_child(col)

	_page_header = TerminalWindow.header(TerminalWindow.spaced("SHIP"))
	col.add_child(_page_header)
	_page_rule = TerminalWindow.rule()
	col.add_child(_page_rule)

	_station_page = StationPage.new()
	_station_page.leave_requested.connect(close_dialogue)
	_station_page.rest_requested.connect(rest_requested.emit)
	_station_page.ship_requested.connect(_show_page.bind("ship"))
	_station_page.heard.connect(purchased.emit)
	_station_page.hint_changed.connect(func(text: String) -> void:
		if _page == "station":
			_frame.set_hint(text))
	col.add_child(_station_page)

	_ship_page = ShipPage.new()
	_ship_page.visible = false
	col.add_child(_ship_page)

	_trader_page = TraderPage.new()
	_trader_page.visible = false
	_trader_page.leave_requested.connect(close_dialogue)
	_trader_page.bought.connect(func(_id: String) -> void: purchased.emit())
	_trader_page.traded.connect(purchased.emit)
	_trader_page.hint_changed.connect(func(text: String) -> void:
		if _page == "trader":
			_frame.set_hint(text))
	col.add_child(_trader_page)

	_filler = TerminalWindow.filler()
	col.add_child(_filler)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _page != "ship":
		if (_trader_page if _page == "trader" else _station_page).handle(event):
			get_viewport().set_input_as_handled()
		return

	match Controls.menu_action(event):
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
			_show_page("station")
			get_viewport().set_input_as_handled()
		_:
			if event.is_action_pressed(&"action"):
				_activate_selection()
				get_viewport().set_input_as_handled()

func _move_selection(direction: int) -> void:
	if _menu_items.is_empty():
		return

	var new_index = _selected_index
	var attempts = 0
	while attempts < _menu_items.size():
		new_index = (new_index + direction + _menu_items.size()) % _menu_items.size()
		if _menu_items[new_index]["enabled"]:
			break
		attempts += 1
	if _menu_items[new_index]["enabled"]:
		_selected_index = new_index

	_update_menu_display()

## The text of the row or reply under the cursor ("" with none).
func selected_label() -> String:
	if _page == "station":
		var at := _station_page.talk().selected()
		return _station_page.talk().replies()[at] if at >= 0 else ""
	if _selected_index < 0 or _selected_index >= _menu_items.size():
		return ""
	return _menu_items[_selected_index]["label"]

func _activate_selection() -> void:
	if _selected_index >= 0 and _selected_index < _menu_items.size():
		var item = _menu_items[_selected_index]
		if item["enabled"] and item["action"]:
			# A FIT row sounds the fitting
			if not item.has("fit"):
				Sfx.play("ui_select")
			item["action"].call()

func open_dialogue(target_spaceport: SpacePort) -> void:
	spaceport = target_spaceport
	_trader = false
	_frame.set_title(TerminalWindow.spaced_title(Names.STATION) if _is_home() else TITLE)
	_page = "station"
	_station_page.open(gs, _is_home() and _is_open(), _ship_reply)
	_show_page("station")
	visible = true
	_frame.animate_in()
	EventBus.action_message_changed.emit("")

## Opens aboard MOSS's carrier, on his page.
func open_at_trader() -> void:
	spaceport = null
	_trader = true
	_frame.set_title(TRADER_TITLE)
	_show_page("trader")
	visible = true
	_frame.animate_in()
	EventBus.action_message_changed.emit("")

## Whether the dialogue is open (or last opened) aboard MOSS's carrier.
func is_trader() -> bool:
	return _trader

func close_dialogue() -> void:
	visible = false
	spaceport = null
	dialogue_closed.emit()

func _clear_container(container: VBoxContainer) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

## Put `page` up ("station", "ship" or "trader").
func _show_page(page: String) -> void:
	var from := _page
	_page = page
	var ship_up := page == "ship"
	_station_page.visible = page == "station"
	_ship_page.visible = ship_up
	_trader_page.visible = page == "trader"
	_page_header.visible = ship_up
	_page_rule.visible = ship_up
	_filler.visible = ship_up
	if not ship_up:
		_ship_page.schematic.show_ship(null, PackedStringArray())  # stop the ghost blinking
	match page:
		"trader":
			_trader_page.open(gs, aboard)
			_frame.set_hint(_trader_page.hint())
		"station":
			if from == "ship":
				_station_page.resume()
			_frame.set_hint(_station_page.hint())
		"ship":
			_frame.set_hint(Controls.menu_hint("CONFIRM", "BACK"))
	_selected_index = 0
	_update_rows()

## The ship page's rows afresh, the cursor kept where it can be.
func _update_rows() -> void:
	_menu_items.clear()
	if _page == "ship":
		_ship_rows()
	_selected_index = clampi(_selected_index, 0, maxi(0, _menu_items.size() - 1))
	_update_menu_display()

## The station page's reply for the ship: only with a Component waiting in the Cradle, or on the
## hull to take off.
func _ship_reply() -> String:
	var cradle := _cradle() if _is_open() else null
	if cradle == null:
		return ""
	var waiting := cradle.waiting().size()
	if waiting > 0:
		return "%s (%d %s waiting)" % [CrewTalk.SHIP, waiting, "part" if waiting == 1 else "parts"]
	return CrewTalk.SHIP if not _fitted().is_empty() else ""

## FIT for each Component waiting, STOW for each one on the hull, BACK.
func _ship_rows() -> void:
	var cradle := _cradle()
	if cradle:
		for id in cradle.waiting():
			_menu_items.append({
				"enabled": true,
				"action": _fit.bind(id),
				"label": "FIT %s" % Components.label(id),
				"fit": id,
			})
		for id in _fitted():
			_menu_items.append({
				"enabled": true,
				"action": _stow.bind(id),
				"label": "STOW %s" % Components.label(id),
				"stow": id,
			})
	_menu_items.append({
		"enabled": true,
		"action": _show_page.bind("station"),
		"label": "BACK",
		"separator_before": not _menu_items.is_empty(),
	})

## Whether the ship is docked at MOSS's carrier now: the dialogue opened as his, on a ship
## locked to the carrier's berth. Buying needs it (TraderStock.is_open).
func aboard() -> bool:
	if not _trader:
		return false
	var on := ship if is_instance_valid(ship) else (get_tree().get_first_node_in_group("ship") as Ship if is_inside_tree() else null)
	var port := on.docked_port() if on else null
	return port != null and port.is_in_group(MossCarrier.BERTH_GROUP)

func _fitted() -> PackedStringArray:
	return gs.fitted() if gs else PackedStringArray()

## Whether the port is SRV-7's.
func _is_home() -> bool:
	var node: Node = spaceport
	while node:
		if node is SpaceStation:
			return true
		node = node.get_parent()
	return false

## Whether someone runs the port the dialogue is open on.
func _is_open() -> bool:
	return spaceport == null or spaceport.is_open()

## SRV-7's Cradle, when the ship is docked at SRV-7.
func _cradle() -> Cradle:
	if gs == null or not is_inside_tree():
		return null
	var cradle := Cradle.find(get_tree())
	return cradle if cradle and cradle.serves(spaceport) else null

func _fit(id: String) -> void:
	var cradle := _cradle()
	if cradle and cradle.fit(id) != "":
		Sfx.play("fit")
	_update_rows()

func _stow(id: String) -> void:
	var cradle := _cradle()
	if cradle:
		cradle.stow(id)
	_update_rows()

## SHIP's drawing and STATUS for the row under the cursor: what the hull wears now, and
## what it would wear if the row were taken.
func _preview_selection() -> void:
	if _page != "ship":
		return
	var now := _fitted()
	var then := now.duplicate()
	var ghost := ""
	var leaving := ""
	var item: Dictionary = _menu_items[_selected_index] if _selected_index < _menu_items.size() else {}
	var cradle := _cradle()
	if item.has("fit") and cradle:
		ghost = item["fit"]
		leaving = cradle.displaces(ghost)
		if leaving != "":
			then.remove_at(then.find(leaving))
		then.append(ghost)
	elif item.has("stow"):
		leaving = item["stow"]
		then.remove_at(then.find(leaving))
	var on := ship if is_instance_valid(ship) else get_tree().get_first_node_in_group("ship") as Ship
	_ship_page.show_ship(on, now, then, ghost, leaving)

## Rebuild the rows for the cursor where it is, and preview SHIP's row under it.
func _update_menu_display() -> void:
	var container := _ship_page.rows
	_clear_container(container)
	for i in range(_menu_items.size()):
		var item: Dictionary = _menu_items[i]
		if item.get("separator_before", false):
			container.add_child(TerminalWindow.gap(DEPART_GAP))
		container.add_child(TerminalWindow.pick_row(item["label"], item.get("right", ""), i == _selected_index, TerminalWindow.HEADER_SIZE))
	_preview_selection()


## The port's page (its talk), for asking what it shows.
func station_page() -> StationPage:
	return _station_page


## MOSS's page (its talk and stock), for asking what it shows.
func trader_page() -> TraderPage:
	return _trader_page
