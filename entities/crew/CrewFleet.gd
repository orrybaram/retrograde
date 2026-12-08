extends Node2D
class_name CrewFleet

## SRV-7's crew out on shift in the prologue: one CrewShip per route of the day's roster
## (CrewDays.routes). One in Main, in group GROUP; reach it with CrewFleet.find(tree).
##
## The crew fly only while the story is in its prologue, on DAY_1..DAY_4. The fleet is built
## afresh whenever the game puts the ship in the world (EventBus.ship_respawned: a new game, a
## load, a warp, a relaunch or tow), a day starts (SRV-7 has moved on its orbit) or the stage
## changes; the storm (Progress.STORM_HIT, OddReturn) and POST_STORM clear it. Each ship is placed from SRV-7 as it stands then:
## berths in the station's space, fields in the route frame toward the body it orbits.
##
## For the day's script: ships(), ship(callsign), recall_all() (everyone home and docked,
## e.g. for roll call; `all_home` fires once they are), release_all(), send_all_away(), and
## build(stage, routes) to fly a roster of your own.
##
## Ghosts: no physics, no collision, no harvest (CrewShip). Inside a derelict the fleet is
## frozen and hidden with the rest of the world (WorldFreeze).

## Every ship of a recall_all() is home and docked.
signal all_home
## The fleet was (re)built for `stage`, or cleared (stage -1).
signal built(stage: int)

const GROUP := &"crew_fleet"

## Where the crew berth and what they orbit, and whose pace an escort keeps. Found in the
## tree when left null (SRV-7: the first in "space_stations"; its planet; the "ship").
var station: Node2D = null
var planet: Node2D = null
var pilot: Node2D = null

var _ships: Array[CrewShip] = []
var _stage := -1
var _sync_queued := false
var _recalling := false


static func find(tree: SceneTree) -> CrewFleet:
	return tree.get_first_node_in_group(GROUP) as CrewFleet


func _ready() -> void:
	add_to_group(GROUP)
	EventBus.ship_respawned.connect(queue_sync)
	EventBus.day_started.connect(func(_d: int) -> void: queue_sync())
	EventBus.prologue_stage_changed.connect(func(_s: int) -> void: queue_sync())
	EventBus.progress_marked.connect(_on_marked)


## Bring the fleet in line with the story at the end of this frame (several causes in one
## frame, e.g. a new game's stage change and respawn, build it once).
func queue_sync() -> void:
	if _sync_queued:
		return
	_sync_queued = true
	sync.call_deferred()


## The fleet for the story's stage now: the day's roster in the prologue, none after it.
func sync() -> void:
	_sync_queued = false
	if not is_inside_tree():
		return
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var stage := gs.progress.stage() if gs else Progress.Stage.POST_STORM
	# The storm took the crew: nobody flies after it, even before the stage moves on
	if gs:
		_settle_artifact()
	if flies_on(stage) and not gs.progress.flagged(Progress.STORM_HIT):
		build(stage)
	else:
		clear()


## A buried artifact sits in the ground on the far side from SRV-7, wherever the day has taken it. Whoever
## flies: it is saved, and must never be left loose inside the planet. One is put there if the
## story wants it and there is none (BuriedArtifact.wanted: never, for now).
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


## Day 2's first good scrap went in: once a chapter wants the artifact (BuriedArtifact.wanted),
## a mark like this one puts it into Rook's far side, with nobody there to see it.
func _on_marked(kind: String, _key: String) -> void:
	if kind == Progress.SCRAP_DELIVERED and is_inside_tree():
		_settle_artifact.call_deferred()


## Whether the crew fly on `stage`: every day of the prologue.
static func flies_on(stage: int) -> bool:
	return stage != Progress.Stage.POST_STORM


## Every ship off, and `routes` (CrewDays.routes(stage) when null) flown from their berths.
## Nothing is built with no SRV-7 to berth at.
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


## Every ship gone at once (no flying off).
func clear() -> void:
	for s in _ships:
		if is_instance_valid(s):
			s.free()
	_ships.clear()
	_recalling = false
	if _stage != -1:
		_stage = -1
		built.emit(-1)


## The stage the fleet was built for, or -1 with none flying.
func stage() -> int:
	return _stage


## The crew ships out now.
func ships() -> Array[CrewShip]:
	var out: Array[CrewShip] = []
	for s in _ships:
		if is_instance_valid(s) and not s.is_queued_for_deletion():
			out.append(s)
	return out


## `callsign`'s ship (FOREMAN, DALLA, BEX, OLLO), or null.
func ship(callsign: String) -> CrewShip:
	for s in ships():
		if s.callsign() == callsign.to_upper():
			return s
	return null


## Everyone home and staying docked: `all_home` fires once the last is in (at once if
## they all are already).
func recall_all() -> void:
	_recalling = true
	for s in ships():
		s.recall()
	_check_home()


## Anyone still out is put in their berth.
func put_all_home() -> void:
	for s in ships():
		s.put_home()


## Back to their loops after a recall.
func release_all() -> void:
	_recalling = false
	for s in ships():
		s.release()


## Whether every ship is docked in its berth and staying there.
func are_all_home() -> bool:
	for s in ships():
		if not s.is_home():
			return false
	return true


## Everyone flies off to `world_point` (default: far out past SRV-7, away from its body) and
## is gone.
func send_all_away(world_point: Variant = null) -> void:
	var home := _station()
	var to: Vector2 = world_point if world_point != null else Vector2.ZERO
	if world_point == null and home:
		var body := _planet(home)
		var away := (home.global_position - _body_position(body)).normalized() if body else Vector2.UP
		to = home.global_position + away * 6000.0
	for s in ships():
		s.send_away(to)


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


## Where `body`'s orbit puts it: far below, a Planet is shifted toward the ship by its parallax
## (PlanetDescent), and the crew fly in deep space, laid out against the orbit.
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
