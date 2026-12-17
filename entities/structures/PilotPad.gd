extends Node2D
class_name PilotPad

signal lit

const LAMP_DELAY := 2.2
const DOCK_LABEL := &"COMMON_DOCK"
const DOCK_ARRIVAL := 60.0

@export var port: NodePath

var _catching := false
var _awaiting_ship := false

func _ready() -> void:
	add_to_group("pilot_pads")
	EventBus.planets_restored.connect(_on_planets_restored)
	EventBus.ship_respawned.connect(_on_ship_respawned)
	EventBus.section_seated.connect(_on_section_seated)
	EventBus.core_started.connect(refresh)
	refresh.call_deferred()

static func should_be_lit(gs: GameState) -> bool:
	return gs != null and (gs.station_whole() or gs.progress.flagged(Progress.CORE_STARTED))

func get_port() -> SpacePort:
	return get_node_or_null(port) as SpacePort

func is_lit() -> bool:
	var p := get_port()
	return p != null and p.is_lit()

func is_catching() -> bool:
	return _catching

func refresh() -> void:
	if _catching:
		return
	var p := get_port()
	if p:
		var gs := get_tree().get_first_node_in_group("game_state") as GameState
		p.set_lit(should_be_lit(gs))

func _on_planets_restored() -> void:
	refresh()
	_awaiting_ship = true

func _on_ship_respawned() -> void:
	if not _awaiting_ship:
		return
	_awaiting_ship = false
	if needs_pointer(get_tree().get_first_node_in_group("game_state") as GameState):
		var ship := get_tree().get_first_node_in_group("ship") as Ship
		if ship == null or not ship.is_carrying():
			point_to_dock()

static func needs_pointer(gs: GameState) -> bool:
	return gs != null and gs.station_whole() and not gs.progress.flagged(Progress.CORE_STARTED)

func _on_section_seated(_id: String) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if not is_lit() and not _catching and should_be_lit(gs):
		catch_lamps()

func catch_lamps() -> void:
	if _catching:
		return
	_catching = true
	await get_tree().create_timer(LAMP_DELAY, false).timeout
	_catching = false
	var p := get_port()
	if p:
		p.set_lit(true)
	lit.emit()
	point_to_dock()

func point_to_dock() -> void:
	var p := get_port()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if p == null or (ship and ship.docked_port() == p):
		return
	NavSystem.track(dock_target())

func dock_target() -> NodeTrackingTarget:
	return NodeTrackingTarget.new(get_port(), Loc.t(DOCK_LABEL), DOCK_ARRIVAL)
