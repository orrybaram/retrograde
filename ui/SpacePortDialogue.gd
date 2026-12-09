extends Control
class_name SpacePortDialogue

## Space Port hub menu: the dock's terminal, the same centered window as SRV-7's cold-core
## console (CoreTerminal), listing what the dock offers. SRV-7 sells nothing: MOSS does, off
## his carrier. At SRV-7, whose
## Cradle is where Components wait, the hub offers SHIP (with a count of what is waiting,
## and none when nothing is), then REST, which ends the day (Rest), then DEPART: always
## the last row, set apart. SHIP grows the window into ShipPage, where Components are
## fitted and taken off; BACK returns to the hub. Elsewhere the rows are REST and DEPART.
## A port nobody runs (SRV-7 before its core starts, SpacePort.is_open) is met by the
## core's console instead (CoreTerminal, LandedState); this dialogue only ever shows it
## REST and DEPART.
##
## Docked at MOSS's carrier (MossCarrier) it opens as his (open_at_trader), titled for the
## carrier: TRADER, then DEPART. No REST: only a berth at home ends the day. TRADER grows the
## window into TraderPage, MOSS talking beside his stock (TraderStock): a row per item, which
## buys it, then BACK to the hub. An item that can't be bought now is drawn dim but can still
## be put under the cursor, so MOSS has his word on it.

var ship: Ship = null
var spaceport: SpacePort = null
var gs: GameState = null

var _selected_index: int = 0
var _menu_items: Array[Dictionary] = []
## "hub", "ship" or "trader": which page is up.
var _page := "hub"
## Open aboard MOSS's carrier (open_at_trader), not at a port.
var _trader := false

const TITLE := "/ S P A C E   P O R T /"
## The title aboard MOSS's carrier.
const TRADER_TITLE := "/ M O S S ' S   C A R R I E R /"
## The gap above DEPART.
const DEPART_GAP := CoreTerminal.DEPART_GAP

## The hub's window matches the cold-core console's (CoreTerminal); SHIP grows it to fit
## the hull's drawing and STATUS above its rows.
const HUB_SIZE := CoreTerminal.WINDOW_SIZE
const SHIP_SIZE := Vector2(560, 500)
## TRADER grows it to fit MOSS's talk beside the stock's rows.
const TRADER_SIZE := Vector2(640, 350)
## The price column on TRADER's rows: wide enough for the stone's "99,999 CR".
const TRADER_RIGHT_WIDTH := 70.0
const ROW_HEIGHT := CoreTerminal.ROW_HEIGHT
const RIGHT_WIDTH := CoreTerminal.RIGHT_WIDTH

signal dialogue_closed
## REST: the pilot sleeps on the dock and the day ends (LandedState runs Rest).
signal rest_requested
## Something was bought (LandedState saves).
signal purchased

# Node references (built in _ready)
var _frame: TerminalWindow = null
var _page_header: Label = null
var _hub_items_container: VBoxContainer = null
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

	_frame = TerminalWindow.new(HUB_SIZE, TITLE, "")
	add_child(_frame)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_frame.body.add_child(col)

	_page_header = TerminalWindow.header(TerminalWindow.spaced("DOCKED"))
	col.add_child(_page_header)
	col.add_child(TerminalWindow.rule())

	_hub_items_container = VBoxContainer.new()
	_hub_items_container.add_theme_constant_override("separation", 2)
	col.add_child(_hub_items_container)

	_ship_page = ShipPage.new()
	_ship_page.visible = false
	col.add_child(_ship_page)

	_trader_page = TraderPage.new()
	_trader_page.visible = false
	col.add_child(_trader_page)

	col.add_child(TerminalWindow.filler())

func _input(event: InputEvent) -> void:
	if not visible:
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
			if _page != "hub":
				_show_page("hub")
			else:
				close_dialogue()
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
		_trader_page.say("")

	_update_menu_display()

## The label of the row under the cursor ("" with none).
func selected_label() -> String:
	if _selected_index < 0 or _selected_index >= _menu_items.size():
		return ""
	return _menu_items[_selected_index]["label"]

func _activate_selection() -> void:
	if _selected_index >= 0 and _selected_index < _menu_items.size():
		var item = _menu_items[_selected_index]
		if item["enabled"] and item["action"]:
			# A stock row sounds its buy (or the refusal), a FIT row the fitting
			if not item.has("stock") and not item.has("fit"):
				Sfx.play("ui_select")
			item["action"].call()

func open_dialogue(target_spaceport: SpacePort) -> void:
	spaceport = target_spaceport
	_trader = false
	_frame.set_title(TITLE)
	_show_page("hub")
	visible = true
	_frame.animate_in()
	EventBus.action_message_changed.emit("")

## Opens aboard MOSS's carrier: its hub is TRADER and DEPART.
func open_at_trader() -> void:
	spaceport = null
	_trader = true
	_frame.set_title(TRADER_TITLE)
	_show_page("hub")
	visible = true
	_frame.animate_in()
	EventBus.action_message_changed.emit("")

## Whether the dialogue is open (or last opened) aboard MOSS's carrier.
func is_trader() -> bool:
	return _trader

func close_dialogue() -> void:
	if _page != "hub":
		_show_page("hub")
	visible = false
	spaceport = null
	dialogue_closed.emit()

func _clear_container(container: VBoxContainer) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

## Put `page` up ("hub", "ship" or "trader"), with the cursor on its first row.
func _show_page(page: String) -> void:
	_page = page
	var ship_up := page == "ship"
	var trader_up := page == "trader"
	_hub_items_container.visible = page == "hub"
	_ship_page.visible = ship_up
	_trader_page.visible = trader_up
	_trader_page.say("")
	if trader_up:
		_trader_page.greet(MossCarrier.visit(Calendar.day))
	if not ship_up:
		_ship_page.schematic.show_ship(null, PackedStringArray())  # stop the ghost blinking
	_page_header.text = TerminalWindow.spaced("SHIP" if ship_up else ("TRADER" if trader_up else ("ABOARD" if _trader else "DOCKED")))
	_frame.resize(SHIP_SIZE if ship_up else (TRADER_SIZE if trader_up else HUB_SIZE))
	_frame.set_hint(Controls.menu_hint("BUY" if trader_up else "CONFIRM", "LEAVE" if page == "hub" else "BACK"))
	_selected_index = 0
	_update_hub_display()

func _update_hub_display() -> void:
	_menu_items.clear()
	var container := _rows()
	_clear_container(container)

	if _page == "ship":
		_ship_rows()
	elif _page == "trader":
		_stock_rows()
	else:
		_hub_rows()

	if _selected_index >= _menu_items.size():
		_selected_index = 0
	while _selected_index < _menu_items.size() - 1 and not _menu_items[_selected_index]["enabled"]:
		_selected_index += 1

	_update_menu_display()

func _rows() -> VBoxContainer:
	if _page == "trader":
		return _trader_page.rows
	return _ship_page.rows if _page == "ship" else _hub_items_container

func _hub_rows() -> void:
	if _trader:
		_trader_rows()
		return
	# Nobody runs a closed port: nothing waits for the ship there but sleep
	var cradle := _cradle() if _is_open() else null
	if cradle:
		var waiting := cradle.waiting().size()
		_menu_items.append({
			"enabled": true,
			"action": _show_page.bind("ship"),
			"label": "SHIP",
			"aside": str(waiting) if waiting > 0 else "",
			"right": "%d WAITING" % waiting if waiting > 0 else "",
		})
	_menu_items.append({
		"enabled": can_rest(),
		"action": rest_requested.emit,
		"label": "REST",
		"right": "END DAY" if can_rest() else "BATTERY FULL",
	})
	# Always last, and set apart: the way out
	_menu_items.append({
		"enabled": true,
		"action": close_dialogue,
		"label": "DEPART",
		"right": "UNDOCK",
		"separator_before": true,
	})

## Aboard MOSS's carrier: TRADER (his page), then DEPART.
func _trader_rows() -> void:
	_menu_items.append({
		"enabled": true,
		"action": _show_page.bind("trader"),
		"label": "TRADER",
	})
	_menu_items.append({
		"enabled": true,
		"action": close_dialogue,
		"label": "DEPART",
		"right": "UNDOCK",
		"separator_before": true,
	})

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
		"action": _show_page.bind("hub"),
		"label": "BACK",
		"separator_before": not _menu_items.is_empty(),
	})

## TRADER's rows: every item in MOSS's stock with its price (OWNED once it is, GONE for the
## day's case of beer once bought), then BACK. One that can't be bought now (too dear, owned,
## a plant before the globe, the stone) is drawn dim but can still be selected.
func _stock_rows() -> void:
	for it in TraderStock.ITEMS:
		var id: String = it["id"]
		var owned := TraderStock.owns(gs, id)
		_menu_items.append({
			"enabled": true,
			"action": _buy.bind(id),
			"label": it["label"],
			"right": "OWNED" if owned else ("GONE" if _sold_out(id) else "%s CR" % TraderPage.thousands(it["cost"])),
			"stock": id,
			"dim": TraderStock.refusal(gs, id, aboard()) != "",
		})
	_menu_items.append({
		"enabled": true,
		"action": _show_page.bind("hub"),
		"label": "BACK",
		"separator_before": true,
	})

## Whether the ship is docked at MOSS's carrier now: the dialogue opened as his, on a ship
## locked to the carrier's berth. Buying needs it (TraderStock.is_open).
func aboard() -> bool:
	if not _trader:
		return false
	var on := ship if is_instance_valid(ship) else (get_tree().get_first_node_in_group("ship") as Ship if is_inside_tree() else null)
	var port := on.docked_port() if on else null
	return port != null and port.is_in_group(MossCarrier.BERTH_GROUP)

## Buy `id` from MOSS: he answers in his column, whether it was bought or not.
func _buy(id: String) -> void:
	var why := TraderStock.buy(gs, id, aboard(), Calendar.day)
	if why != "":
		Sfx.play("ui_deny")
		_trader_page.say(why)
		return
	Sfx.play("buy")
	purchased.emit()
	_update_hub_display()
	_trader_page.say(TraderStock.says(gs, id))

## Whether `id` is sold out for this visit (the one case of beer).
func _sold_out(id: String) -> bool:
	return id == TraderStock.BEER and gs != null and TraderStock.bought_on(gs.progress, id, Calendar.day) > 0

## MOSS's word on the row under the cursor, as his page shows it ("" off TRADER).
func trader_remark() -> String:
	return _trader_page.remark() if _page == "trader" else ""

func _fitted() -> PackedStringArray:
	return gs.fitted() if gs else PackedStringArray()

## REST is only offered once some of the battery is spent, so a fresh pilot can't end the day
## by accident.
func can_rest() -> bool:
	return gs == null or gs.cell.left < gs.cell.capacity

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
	_update_hub_display()

func _stow(id: String) -> void:
	var cradle := _cradle()
	if cradle:
		cradle.stow(id)
	_update_hub_display()

## SHIP's drawing and STATUS for the row under the cursor: what the hull wears now, and
## what it would wear if the row were taken.
func _preview_selection() -> void:
	if _page == "trader":
		var id: String = _menu_items[_selected_index].get("stock", "")
		_trader_page.show_item(id, gs.stores)
		return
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
	var container := _rows()
	_clear_container(container)
	for i in range(_menu_items.size()):
		var item: Dictionary = _menu_items[i]
		if item.get("separator_before", false):
			container.add_child(TerminalWindow.gap(DEPART_GAP))
		container.add_child(TerminalWindow.menu_row(
			item["label"], item.get("right", ""), i == _selected_index and item["enabled"],
			ROW_HEIGHT, TRADER_RIGHT_WIDTH if _page == "trader" else RIGHT_WIDTH,
			item["enabled"] and not item.get("dim", false)))
	_preview_selection()
