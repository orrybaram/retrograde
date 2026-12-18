extends Control
class_name SpacePortDialogue

const TURN_TIME := 0.65
const FADE_TIME := 0.45
const SETTLE_TIME := 2.2
const BRIGHTEN_TIME := 0.25
const RETURN_TIME := 0.37
const VIEW_FIRST := 0.3
const VIEW_LEFT := 0.05
const HURRY := 5.0

var ship: Ship = null
var spaceport: SpacePort = null
var gs: GameState = null

var _menu_items: Array[Dictionary]:
	get:
		return _menu.items()
var _page := "station"
var _trader := false

var _up := 0.0
var _view := 1.0
var _turn: Tween
var _opening := false
var _closing := false

signal dialogue_closed
signal rest_requested
signal purchased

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

func _install_disk() -> void:
	var log_ui := get_tree().get_first_node_in_group("log_ui")
	if log_ui == null:
		_trader_page.disk_read()
		return
	log_ui.connect("dialogue_closed", _trader_page.disk_read, CONNECT_ONE_SHOT)
	log_ui.call("install_disk")

func _label_screen() -> void:
	_frame.show_maker(_page != "trader")
	if _page == "ship":
		_frame.set_place(Loc.t(&"SHIP_SHIP"))
		_frame.set_aside(_station_page.aside())
		_frame.set_message(Loc.t(&"COMMON_READY"))
		_frame.set_hint(Controls.menu_hint(Loc.t(&"COMMON_CONFIRM"), Loc.t(&"COMMON_BACK")))
		return
	var page: Control = _trader_page if _page == "trader" else _station_page
	_frame.set_place(page.place())
	_frame.set_aside(page.aside())
	_frame.set_message(page.message())
	_frame.set_hint(page.hint())

func _input(event: InputEvent) -> void:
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

func open_at_trader() -> void:
	spaceport = null
	_trader = true
	_show_page("trader")
	_come_up()
	EventBus.action_message_changed.emit("")

func is_trader() -> bool:
	return _trader

func close_dialogue() -> void:
	if not is_open():
		return
	spaceport = null
	_go_down()
	dialogue_closed.emit()

func is_open() -> bool:
	return visible and not _closing

func is_opening() -> bool:
	return _opening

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

func _talk() -> TalkLog:
	return _trader_page.talk() if _trader else _station_page.talk()

func _show_page(page: String) -> void:
	var from := _page
	_page = page
	var ship_up := page == "ship"
	_station_page.visible = page == "station"
	_ship_page.visible = ship_up
	_trader_page.visible = page == "trader"
	if not ship_up:
		_ship_page.schematic.show_ship(null, PackedStringArray())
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

func _update_rows() -> void:
	_menu.show_items(_ship_rows())
	_preview_selection()

func _ship_reply() -> String:
	var cradle := _cradle() if _is_open() else null
	if cradle == null:
		return ""
	var waiting := cradle.waiting().size()
	if waiting > 0:
		return (Loc.t(&"SHIP_PART_WAITING") if waiting == 1 else Loc.t(&"SHIP_PARTS_WAITING")) % [Loc.t(CrewTalk.SHIP), waiting]
	return Loc.t(CrewTalk.SHIP) if not _fitted().is_empty() else ""

func _ship_rows() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	var cradle := _cradle()
	if cradle:
		for id in cradle.waiting():
			items.append({
				"enabled": true,
				"action": _fit.bind(id),
				"label": Loc.t(&"SHIP_FIT") % Components.label(id),
				"fit": id,
				"quiet": true,
			})
		for id in _fitted():
			items.append({
				"enabled": true,
				"action": _stow.bind(id),
				"label": Loc.t(&"SHIP_STOW") % Components.label(id),
				"stow": id,
			})
	items.append({
		"enabled": true,
		"action": _show_page.bind("station"),
		"label": Loc.t(&"COMMON_BACK"),
		"separator_before": not items.is_empty(),
	})
	return items

func aboard() -> bool:
	if not _trader:
		return false
	var on := ship if is_instance_valid(ship) else (get_tree().get_first_node_in_group("ship") as Ship if is_inside_tree() else null)
	var port := on.docked_port() if on else null
	return port != null and port.is_in_group(MossCarrier.BERTH_GROUP)

func _fitted() -> PackedStringArray:
	return gs.fitted() if gs else PackedStringArray()

func _is_home() -> bool:
	var node: Node = spaceport
	while node:
		if node is SpaceStation:
			return true
		node = node.get_parent()
	return false

func _is_open() -> bool:
	return spaceport == null or spaceport.is_open()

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

func station_page() -> StationPage:
	return _station_page


func trader_page() -> TraderPage:
	return _trader_page
