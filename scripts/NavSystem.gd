extends Node

const HOME_LABEL := &"NAV_HOME"
const DOCK_LABEL := &"COMMON_DOCK"

var player_tracker: Tracker
var _home: NodeTrackingTarget = null
# Only the automatic dock waypoint, so clearing it never drops the pilot's own.
var _rest_target: TrackingTarget = null

func _ready() -> void:
	player_tracker = Tracker.new()
	player_tracker.name = "PlayerTracker"
	add_child(player_tracker)
	EventBus.cell_level_changed.connect(_on_cell_level)

func _process(_delta: float) -> void:
	if not player_tracker.has_target():
		return
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if ship and (waypoint_reached(player_tracker.target, ship.global_position)
			or derelict_reached(player_tracker.target, ship.global_position)):
		Sfx.play("nav_set")
		clear()

func derelict_reached(target: TrackingTarget, ship_position: Vector2) -> bool:
	for node in get_tree().get_nodes_in_group("big_derelicts"):
		if DerelictApproach.reached(node as BigDerelict, target, ship_position):
			return true
	return false

static func waypoint_reached(target: TrackingTarget, ship_position: Vector2) -> bool:
	return target is PointTrackingTarget \
		and ship_position.distance_to(target.get_position()) <= target.get_arrival_radius()

func docked_at(port: Node2D) -> void:
	var current := get_target()
	if docked_reaches(current, port) \
			or (_rest_target != null and current == _rest_target and Dockable.offers_rest(port)):
		clear()

static func docked_reaches(target: TrackingTarget, port: Node2D) -> bool:
	return port != null and target is NodeTrackingTarget and (target as NodeTrackingTarget).node == port

func get_target() -> TrackingTarget:
	return player_tracker.target if player_tracker.has_target() else null

func track(target: TrackingTarget) -> void:
	if target != _rest_target:
		_rest_target = null
	player_tracker.track(target)

func clear() -> void:
	track(null)

func track_point(world_position: Vector2, label: String = Loc.t(&"NAV_WAYPOINT")) -> void:
	track(PointTrackingTarget.new(world_position, label))

func track_home() -> void:
	track(home_target())

func is_tracking_home() -> bool:
	return player_tracker.target != null and player_tracker.target == _home

func home_target() -> TrackingTarget:
	if _home and _home.is_valid():
		return _home
	var station := get_tree().get_first_node_in_group("space_stations") as Node2D
	_home = NodeTrackingTarget.new(station, Loc.t(HOME_LABEL), 200.0) if station else null
	return _home

func _on_cell_level(level: int) -> void:
	if level == Cell.Level.RESERVE:
		track_nearest_rest_dock()
	elif _rest_target != null and get_target() == _rest_target:
		clear()

func track_nearest_rest_dock() -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if ship == null or _docked_at_rest(ship):
		return
	var dock := nearest_rest_dock(get_tree(), ship.global_position, GameState.of(self))
	if dock == null:
		return
	_rest_target = dock_target(dock)
	track(_rest_target)

static func _docked_at_rest(ship: Node2D) -> bool:
	var machine := ship.get_node_or_null("StateMachine")
	var state: Node = machine.get("current_state") if machine else null
	var anchor: Object = state.call("day_anchor") if state and state.has_method("day_anchor") else null
	return Dockable.offers_rest(anchor)

static func rest_dock_known(node: Node2D, gs: GameState) -> bool:
	if not Dockable.offers_rest(node):
		return false
	if gs == null:
		return true
	if node.is_in_group("gates"):
		var gate := node as Gate
		return gate != null and (gate.is_identified() or gate.is_powered())
	var p: Node = node.get_parent()
	while p and not p is SpaceStation:
		p = p.get_parent()
	var station := p as SpaceStation
	if station == null or station.is_in_group("space_stations") or station.parent_planet == null:
		return true
	return Planet.on_chart(station.parent_planet, gs)

static func nearest_rest_dock(tree: SceneTree, at: Vector2, gs: GameState = null) -> Node2D:
	var best: Node2D = null
	var best_dist := INF
	for node in Dockable.all(tree):
		if not rest_dock_known(node, gs):
			continue
		var dist := at.distance_to(node.get_dock_position())
		if dist < best_dist:
			best_dist = dist
			best = node
	return best

static func dock_target(dock: Node2D) -> NodeTrackingTarget:
	if dock == null:
		return null
	var radius := Gate.RADIUS * 1.5 if dock.is_in_group("gates") else float(dock.get_dock_distance())
	return NodeTrackingTarget.new(dock, Loc.t(DOCK_LABEL), radius)
