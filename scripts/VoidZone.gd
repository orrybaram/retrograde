extends Node

signal entered()
signal exited()
signal consumed()

const EDGE_RADIUS := 340_000.0
const DEEP_RADIUS := 360_000.0
const RE_ENTRY_MARGIN := 4_000.0

var depth: float = 0.0
var shroud: float = 0.0

var _inside := false
var _taken := false
var _ship: Ship = null
var _sun: Node2D = null
# Loaded lazily, not preloaded, to avoid a parse-time preload cycle with RobotRadio.
var _edge_warning: Resource = null

func _ready() -> void:
	EventBus.ship_respawned.connect(reset)

static func depth_at(distance_from_sun: float) -> float:
	return clampf(inverse_lerp(EDGE_RADIUS, DEEP_RADIUS, distance_from_sun), 0.0, 1.0)

static func inside_at(distance_from_sun: float, was_inside: bool) -> bool:
	var threshold := EDGE_RADIUS - RE_ENTRY_MARGIN if was_inside else EDGE_RADIUS
	return distance_from_sun >= threshold

static func consumes_at(at_depth: float) -> bool:
	return at_depth >= 1.0

func is_inside() -> bool:
	return _inside

func distance_left() -> float:
	if not _inside or _ship == null or not is_instance_valid(_ship):
		return INF
	return maxf(DEEP_RADIUS - _distance_from_sun(), 0.0)

func clear_now() -> void:
	reset()

func reset() -> void:
	depth = 0.0
	shroud = 0.0
	_taken = false
	if _inside:
		_inside = false
		exited.emit()

func _process(delta: float) -> void:
	_ship = _ship if is_instance_valid(_ship) else get_tree().get_first_node_in_group("ship") as Ship
	if _ship != null and _is_boarded():
		return
	if _ship == null or not _playing() or not _is_flying():
		_relax(delta)
		return

	var distance := _distance_from_sun()
	depth = depth_at(distance)
	shroud = depth
	var was_inside := _inside
	_inside = inside_at(distance, was_inside)

	if _inside:
		Sfx.hold(&"void_drone", depth)
	if _inside != was_inside:
		Sfx.play(&"void_edge")
	if _inside and not was_inside:
		entered.emit()
		if _edge_warning == null:
			_edge_warning = load("res://entities/Robot/radio/messages/void_edge.tres")
		EventBus.radio_message_requested.emit(_edge_warning)
	elif was_inside and not _inside:
		exited.emit()

	if not _taken and consumes_at(depth):
		_taken = true
		consumed.emit()

func _relax(_delta: float) -> void:
	if _taken:
		depth = 1.0
		shroud = 1.0
		return
	depth = 0.0
	shroud = 0.0
	if _inside:
		_inside = false
		exited.emit()

func _playing() -> bool:
	return Gameplay.is_playing(self, false)

func _is_flying() -> bool:
	var sm: StateMachine = _ship.state_machine
	return sm != null and (sm.current_state is FlyingState or sm.current_state is HarvestingState)

func _is_boarded() -> bool:
	var sm: StateMachine = _ship.state_machine
	return sm != null and sm.current_state is BoardedState

func _distance_from_sun() -> float:
	return _ship.global_position.distance_to(sun_position())

func sun_position() -> Vector2:
	if not is_instance_valid(_sun):
		_sun = null
		for node in get_tree().get_nodes_in_group("planets"):
			var planet := node as Planet
			if planet and planet.planet_type == Planet.PlanetType.SUN:
				_sun = planet
				break
	return _sun.global_position if _sun else Vector2.ZERO
