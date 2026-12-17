extends Node

## Player navigation. Owns the player's Tracker (one target at a time).
##
## **Nothing is tracked until the player asks for it.** There is no fallback to home base:
## a tracker that always points somewhere is a marker the player never chose, and it parks
## a label over whatever it is aimed at (it sat on SRV-7's core). Reaching a waypoint clears
## it (a derelict: getting up to its hull), and so does dropping it from the chart. Home is still a target the player can pick -
## it is just never the one they get by default.
##
##   NavSystem.track_point(pos, "WAYPOINT")
##   NavSystem.track(NodeTrackingTarget.new(planet))
##   NavSystem.track_home()
##   NavSystem.clear()

const HOME_LABEL := "HOME"
const DOCK_LABEL := "DOCK"

var player_tracker: Tracker
var _home: NodeTrackingTarget = null
## The dock waypoint set automatically when the Aux cell runs onto its reserve, kept so
## docking at any rest berth or refilling the cell lets it go without touching a manual mark.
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

## A waypoint on a big derelict is done with once the ship is up close to its hull
## (DerelictApproach.reached): the ship never gets to the middle of a hull, nor onto a
## point on it.
func derelict_reached(target: TrackingTarget, ship_position: Vector2) -> bool:
	for node in get_tree().get_nodes_in_group("big_derelicts"):
		if DerelictApproach.reached(node as BigDerelict, target, ship_position):
			return true
	return false

## A waypoint (a bare point in space, not a body) is done with once the ship is inside
## its arrival radius. Bodies, stations and Freight stay tracked until something else is.
static func waypoint_reached(target: TrackingTarget, ship_position: Vector2) -> bool:
	return target is PointTrackingTarget \
		and ship_position.distance_to(target.get_position()) <= target.get_arrival_radius()

## The ship has docked at `port`: if that is what was tracked (SRV-7's dock once the station
## is whole, PilotPad, or a reserve rest berth), it has been reached, and the tracker lets it go.
func docked_at(port: Node2D) -> void:
	var current := get_target()
	if docked_reaches(current, port) \
			or (_rest_target != null and current == _rest_target and Dockable.offers_rest(port)):
		clear()

## Whether docking at `port` reaches `target`: it tracks that very port.
static func docked_reaches(target: TrackingTarget, port: Node2D) -> bool:
	return port != null and target is NodeTrackingTarget and (target as NodeTrackingTarget).node == port

func get_target() -> TrackingTarget:
	return player_tracker.target if player_tracker.has_target() else null

## Track something new. Passing null stops tracking.
func track(target: TrackingTarget) -> void:
	if target != _rest_target:
		_rest_target = null
	player_tracker.track(target)

## Stop tracking. The indicator goes away until the player picks something.
func clear() -> void:
	track(null)

## Track a fixed world position (player waypoint, map selection).
func track_point(world_position: Vector2, label: String = "WAYPOINT") -> void:
	track(PointTrackingTarget.new(world_position, label))

func track_home() -> void:
	track(home_target())

func is_tracking_home() -> bool:
	return player_tracker.target != null and player_tracker.target == _home

## Home base: the first space station in the scene. Null when none exists.
func home_target() -> TrackingTarget:
	if _home and _home.is_valid():
		return _home
	var station := get_tree().get_first_node_in_group("space_stations") as Node2D
	_home = NodeTrackingTarget.new(station, HOME_LABEL, 200.0) if station else null
	return _home

## The Aux cell stepped: running onto the reserve points the pilot at the nearest known dock
## offering REST; a refill clears that pointer if the pilot hasn't replaced it.
func _on_cell_level(level: int) -> void:
	if level == Cell.Level.RESERVE:
		track_nearest_rest_dock()
	elif _rest_target != null and get_target() == _rest_target:
		clear()

## Point the tracker at the nearest known dock offering REST, unless the ship is already
## docked at one. Replaces any active waypoint.
func track_nearest_rest_dock() -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if ship == null or _docked_at_rest(ship):
		return
	var dock := nearest_rest_dock(get_tree(), ship.global_position, GameState.of(self))
	if dock == null:
		return
	_rest_target = dock_target(dock)
	track(_rest_target)

## Whether `ship` is already clamped into a dock that offers REST.
static func _docked_at_rest(ship: Node2D) -> bool:
	var machine := ship.get_node_or_null("StateMachine")
	var state: Node = machine.get("current_state") if machine else null
	var anchor: Object = state.call("day_anchor") if state and state.has_method("day_anchor") else null
	return Dockable.offers_rest(anchor)

## Whether `node` (a dockable) offers REST and is somewhere the pilot already knows about:
## SRV-7 always, a Gate once identified (or powered), and any other station (the Sun Station)
## once its body is on the chart. With no GameState (a bare scene) nothing is held back.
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

## The closest known dockable offering REST to `at`, or null when none exists.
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

## `dock` as a navigation target: a Gate clears its ring at Gate.RADIUS * 1.5 (matching the
## chart), and a port uses its docking reach (matching PilotPad).
static func dock_target(dock: Node2D) -> NodeTrackingTarget:
	if dock == null:
		return null
	var radius := Gate.RADIUS * 1.5 if dock.is_in_group("gates") else float(dock.get_dock_distance())
	return NodeTrackingTarget.new(dock, DOCK_LABEL, radius)
