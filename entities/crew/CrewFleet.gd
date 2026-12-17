extends Node2D
class_name CrewFleet

signal all_home
signal built(stage: int)

const GROUP := &"crew_fleet"
const RECALL_DOCKED_CHANCE := 0.4
const RECALL_APPROACH := Vector2(0.0, 0.6)

var station: Node2D = null
var planet: Node2D = null
var pilot: Node2D = null

var _ships: Array[CrewShip] = []
var _stage := -1
var _sync_queued := false
var _recalling := false
var _fx := RandomNumberGenerator.new()


static func find(tree: SceneTree) -> CrewFleet:
	return tree.get_first_node_in_group(GROUP) as CrewFleet


func _ready() -> void:
	add_to_group(GROUP)
	EventBus.ship_respawned.connect(queue_sync)
	EventBus.day_started.connect(func(_d: int) -> void: queue_sync())
	EventBus.prologue_stage_changed.connect(func(_s: int) -> void: queue_sync())


func queue_sync() -> void:
	if _sync_queued:
		return
	_sync_queued = true
	sync.call_deferred()


func sync() -> void:
	_sync_queued = false
	if not is_inside_tree():
		return
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var stage := gs.progress.stage() if gs else Progress.Stage.POST_STORM
	if gs:
		_settle_artifact()
	if flies_on(stage) and not gs.progress.flagged(Progress.STORM_HIT):
		build(stage)
	else:
		clear()


func _settle_artifact() -> void:
	var home := _station()
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if home == null or gs == null:
		return
	var body := _planet(home) as Planet
	if BuriedArtifact.wanted(gs.progress):
		var p := _pilot()
		var world: Node = p.get_parent() if p and p.get_parent() else get_parent()
		BuriedArtifact.ensure(get_tree(), world, body, home.global_position)
	else:
		BuriedArtifact.settle(BuriedArtifact.find(get_tree()), body, home.global_position)


static func flies_on(stage: int) -> bool:
	return stage != Progress.Stage.POST_STORM


func build(stage: int, routes: Variant = null) -> void:
	clear()
	var home := _station()
	if home == null:
		return
	var body := _planet(home)
	var frame := CrewRoute.frame_for(home.global_position, _body_position(body) if body else home.global_position + Vector2.RIGHT)
	var roster: Array = routes if routes != null else CrewDays.routes(stage)
	for r in roster:
		var route := r as CrewRoute
		var s := CrewShip.make(route, home.to_global(route.berth), home.global_rotation + route.berth_facing, frame)
		s.pilot = _pilot()
		s.docked_home.connect(_on_docked_home)
		_ships.append(s)
		add_child(s)
	_stage = stage
	built.emit(stage)


func clear() -> void:
	for s in _ships:
		if is_instance_valid(s):
			s.free()
	_ships.clear()
	_recalling = false
	if _stage != -1:
		_stage = -1
		built.emit(-1)


func stage() -> int:
	return _stage


func ships() -> Array[CrewShip]:
	var out: Array[CrewShip] = []
	for s in _ships:
		if is_instance_valid(s) and not s.is_queued_for_deletion():
			out.append(s)
	return out


func ship(callsign: String) -> CrewShip:
	for s in ships():
		if s.callsign() == callsign.to_upper():
			return s
	return null


func recall_all() -> void:
	_recalling = true
	for s in ships():
		s.recall()
		if _fx.randf() < RECALL_DOCKED_CHANCE and not s.is_at_berth():
			s.put_home()
		else:
			s.put_on_approach(_fx.randf_range(RECALL_APPROACH.x, RECALL_APPROACH.y))
	_check_home()


func put_all_home() -> void:
	for s in ships():
		s.put_home()


func release_all() -> void:
	_recalling = false
	for s in ships():
		s.release()


func are_all_home() -> bool:
	for s in ships():
		if not s.is_home():
			return false
	return true


func _on_docked_home() -> void:
	_check_home()


func _check_home() -> void:
	if _recalling and are_all_home():
		_recalling = false
		all_home.emit()


func _station() -> Node2D:
	if station and is_instance_valid(station):
		return station
	return get_tree().get_first_node_in_group("space_stations") as Node2D


static func _body_position(body: Node2D) -> Vector2:
	var planet := body as Planet
	return planet.orbit_position() if planet else body.global_position


func _planet(home: Node2D) -> Node2D:
	if planet and is_instance_valid(planet):
		return planet
	var p: Variant = home.get("parent_planet")
	if p is Node2D:
		return p
	return home.get_parent() as Node2D


func _pilot() -> Node2D:
	if pilot and is_instance_valid(pilot):
		return pilot
	return get_tree().get_first_node_in_group("ship") as Node2D
