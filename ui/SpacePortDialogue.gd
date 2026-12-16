extends Control
class_name SpacePortDialogue

## Docked at a port, or at MOSS's carrier: a terminal (TerminalScreen) with one page up in it.
##
## A port opens on StationPage: coming aboard, the crew who are about, heading back out and
## turning in, which ends the day (Rest). SRV-7 sells nothing: MOSS does, off his carrier. With
## a Component in its Cradle or on the hull it also offers the ship (ShipPage), where they are
## fitted and taken off; BACK returns to the talk. A port nobody runs (SRV-7 before its core
## starts, SpacePort.is_open) is met by the core's console instead (CoreTerminal, LandedState).
##
## Docked at MOSS's carrier (MossCarrier) it opens as his (open_at_trader), straight onto his page (TraderPage): coming aboard and talking to him as a text
## adventure, his stock (TraderStock) on its own screen inside it. No resting there: only a
## berth at home ends the day. Leaving the talk closes the dialogue; the ship undocks on thrust.
##
## Coming aboard, the view itself turns into the terminal: it drains to amber, bends to the glass
## (AmberView, UIGlow.look_through) and fades behind the first lines, which start once it has
## turned. A trace of it (VIEW_LEFT) stays behind the text the whole time aboard, and leaving
## brings the colour back. ENTER hurries it coming up.

## How long the view takes to turn, then to fade back behind the page, then to settle while the
## first lines type; and leaving, to brighten and to turn back.
const TURN_TIME := 0.65
const FADE_TIME := 0.45
const SETTLE_TIME := 2.2
const BRIGHTEN_TIME := 0.25
const RETURN_TIME := 0.37
## How bright the view is as the text starts, and from then on.
const VIEW_FIRST := 0.3
const VIEW_LEFT := 0.05
## How much faster it comes up for an ENTER.
const HURRY := 5.0

var ship: Ship = null
var spaceport: SpacePort = null
var gs: GameState = null

## The ship page's rows (none with another page up).
var _menu_items: Array[Dictionary]:
	get:
		return _menu.items()
## "station", "ship" or "trader" (MOSS's page): which page is up.
var _page := "station"
## Open aboard MOSS's carrier (open_at_trader), not at a port.
var _trader := false

## How far the terminal is up over the view, 0..1, and how bright the view is behind it.
var _up := 0.0
var _view := 1.0
var _turn: Tween
## Coming up: the page isn't typing yet. Going: closed, with the view still coming back.
var _opening := false
var _closing := false

signal dialogue_closed
## REST: the pilot sleeps on the dock and the day ends (LandedState runs Rest).
signal rest_requested
## Something was bought, traded for or heard (LandedState saves).
signal purchased

# Node references (built in _ready)
var _frame: TerminalScreen = null
var _station_page: StationPage = null
var _ship_page: ShipPage = null
var _menu: TerminalMenu = null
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

	_frame = TerminalScreen.new()
	add_child(_frame)

	_station_page = StationPage.new()
	_station_page.leave_requested.connect(close_dialogue)
	_station_page.rest_requested.connect(rest_requested.emit)
	_station_page.ship_requested.connect(_show_page.bind("ship"))
	_station_page.heard.connect(purchased.emit)
	_station_page.changed.connect(_label_screen)
	_frame.body.add_child(_station_page)

	_ship_page = ShipPage.new()
	_ship_page.visible = false
	_frame.body.add_child(_ship_page)
	_menu = TerminalMenu.new()
	_menu.moved.connect(_preview_selection)
	_menu.back.connect(_show_page.bind("station"))
	_ship_page.rows.add_child(_menu)

	_trader_page = TraderPage.new()
	_trader_page.visible = false
	_trader_page.leave_requested.connect(close_dialogue)
	_trader_page.bought.connect(func(_id: String) -> void: purchased.emit())
	_trader_page.traded.connect(purchased.emit)
	_trader_page.heard.connect(purchased.emit)
	_trader_page.disk_sold.connect(_install_disk)
	_trader_page.changed.connect(_label_screen)
	_frame.body.add_child(_trader_page)

## MOSS's disk goes into the ship, on the Log's SHIP tab; closing that comes back to him.
func _install_disk() -> void:
	var log_ui := get_tree().get_first_node_in_group("log_ui")
	if log_ui == null:
		_trader_page.disk_read()
		return
	log_ui.connect("dialogue_closed", _trader_page.disk_read, CONNECT_ONE_SHOT)
	log_ui.call("install_disk")

## The bar over the page and the foot under it, for the page that is up.
func _label_screen() -> void:
	if _page == "ship":
		_frame.set_place("SHIP")
		_frame.set_aside(_station_page.aside())
		_frame.set_message("READY")
		_frame.set_hint(Controls.menu_hint("CONFIRM", "BACK"))
		return
	var page: Control = _trader_page if _page == "trader" else _station_page
	_frame.set_place(page.place())
	_frame.set_aside(page.aside())
	_frame.set_message(page.message())
	_frame.set_hint(page.hint())

func _input(event: InputEvent) -> void:
	# No other screen over a view half way turned
	if (_opening or _closing) and (event.is_action_pressed(&"open_log") or event.is_action_pressed(&"open_map")):
		get_viewport().set_input_as_handled()
		return
	if not is_open():
		return
	if _opening and _talk().busy() and TextHurry.is_press(event):
		_turn.set_speed_scale(HURRY)
		get_viewport().set_input_as_handled()
		return
	if _page != "ship":
		if (_trader_page if _page == "trader" else _station_page).handle(event):
			get_viewport().set_input_as_handled()
		return

	var taken := _menu.handle(Controls.menu_action(event), event.is_echo())
	if not taken and event.is_action_pressed(&"action"):
		taken = _menu.handle(&"menu_accept")
	if taken:
		get_viewport().set_input_as_handled()

## The text of the row or reply under the cursor ("" with none).
func selected_label() -> String:
	if _page == "station":
		var at := _station_page.talk().selected()
		return _station_page.talk().replies()[at] if at >= 0 else ""
	return _menu.selected_label()

func open_dialogue(target_spaceport: SpacePort) -> void:
	spaceport = target_spaceport
	_trader = false
	_page = "station"
	_station_page.open(gs, _is_home() and _is_open(), _ship_reply)
	_show_page("station")
	_come_up()
	EventBus.action_message_changed.emit("")

## Opens aboard MOSS's carrier, on his page.
func open_at_trader() -> void:
	spaceport = null
	_trader = true
	_show_page("trader")
	_come_up()
	EventBus.action_message_changed.emit("")

## Whether the dialogue is open (or last opened) aboard MOSS's carrier.
func is_trader() -> bool:
	return _trader

func close_dialogue() -> void:
	if not is_open():
		return
	spaceport = null
	_go_down()
	dialogue_closed.emit()

## Whether it is up and has the keys: not while the view is coming back after it has closed.
func is_open() -> bool:
	return visible and not _closing

## Whether the view is still turning into the terminal, its text yet to start.
func is_opening() -> bool:
	return _opening

## The view turns into the terminal, from however far back it had got, and the talk starts.
func _come_up() -> void:
	visible = true
	_closing = false
	_opening = true
	_talk().held = true
	_start_turn()
	_look(_up, _view)
	Sfx.play("relay")
	_turn.tween_method(_set_up, _up, 1.0, TURN_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_turn.parallel().tween_method(_set_view, _view, 1.0, TURN_TIME)
	_turn.tween_callback(Sfx.play.bind("panel_in"))
	_turn.tween_method(_set_view, 1.0, VIEW_FIRST, FADE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_turn.tween_callback(func() -> void:
		_opening = false
		_turn.set_speed_scale(1.0)
		_talk().held = false)
	_turn.tween_method(_set_view, VIEW_FIRST, VIEW_LEFT, SETTLE_TIME)

## The view brightens behind the page, then is itself again. At once where there is no view.
func _go_down() -> void:
	_opening = false
	_talk().held = true
	_closing = true
	_start_turn()
	if get_tree().get_first_node_in_group("amber_view") == null:
		_turn.kill()
		_gone()
		return
	_turn.tween_method(_set_view, _view, 1.0, BRIGHTEN_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_turn.tween_callback(Sfx.play.bind("relay"))
	_turn.tween_method(_set_up, _up, 0.0, RETURN_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_turn.tween_callback(_gone)

func _gone() -> void:
	_look(0.0, 1.0)
	_closing = false
	visible = false

func _start_turn() -> void:
	if _turn and _turn.is_valid():
		_turn.kill()
	_turn = create_tween()

func _set_up(amount: float) -> void:
	_look(amount, _view)

func _set_view(light: float) -> void:
	_look(_up, light)

func _look(amount: float, light: float) -> void:
	_up = amount
	_view = light
	_frame.modulate.a = amount
	get_tree().call_group("ui_glow", "look_through", amount)
	get_tree().call_group("amber_view", "look", amount, light)

## The talk of the page it opened on.
func _talk() -> TalkLog:
	return _trader_page.talk() if _trader else _station_page.talk()

## Put `page` up ("station", "ship" or "trader").
func _show_page(page: String) -> void:
	var from := _page
	_page = page
	var ship_up := page == "ship"
	_station_page.visible = page == "station"
	_ship_page.visible = ship_up
	_trader_page.visible = page == "trader"
	if not ship_up:
		_ship_page.schematic.show_ship(null, PackedStringArray())  # stop the ghost blinking
	match page:
		"trader":
			_trader_page.open(gs, aboard)
		"station":
			if from == "ship":
				_station_page.resume()
	if page != from:
		_frame.turn_page()
	_label_screen()
	_menu.clear()
	if ship_up:
		_update_rows()

## The ship page's rows afresh, the cursor kept where it can be, and the row under it previewed.
func _update_rows() -> void:
	_menu.show_items(_ship_rows())
	_preview_selection()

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
func _ship_rows() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	var cradle := _cradle()
	if cradle:
		for id in cradle.waiting():
			items.append({
				"enabled": true,
				"action": _fit.bind(id),
				"label": "FIT %s" % Components.label(id),
				"fit": id,
				"quiet": true,  # it sounds the fitting
			})
		for id in _fitted():
			items.append({
				"enabled": true,
				"action": _stow.bind(id),
				"label": "STOW %s" % Components.label(id),
				"stow": id,
			})
	items.append({
		"enabled": true,
		"action": _show_page.bind("station"),
		"label": "BACK",
		"separator_before": not items.is_empty(),
	})
	return items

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
	var now := _fitted()
	var then := now.duplicate()
	var ghost := ""
	var leaving := ""
	var item := _menu.selected_item()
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

## The port's page (its talk), for asking what it shows.
func station_page() -> StationPage:
	return _station_page


## MOSS's page (its talk and stock), for asking what it shows.
func trader_page() -> TraderPage:
	return _trader_page
