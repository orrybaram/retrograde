extends Node
class_name ShipSpawner

## Handles ship spawning - unified system for all spawn scenarios.
## All spawns go through spawn_at_dock() for consistent behavior.

signal spawn_complete()

@onready var ship: Ship = get_node("../Ship")

func _ready() -> void:
	pass

## Primary spawn method - spawns ship docked at a dockable entity.
## This is the single entry point for all spawn scenarios.
## @param dockable: The dockable entity to spawn at
## @param instant: If true, skip docking animation (default for spawning)
func spawn_at_dock(dockable: Node2D, instant: bool = true) -> void:
	if not ship or not is_instance_valid(ship):
		push_error("ShipSpawner: No valid ship reference")
		return
	
	if not Dockable.is_dockable(dockable):
		push_error("ShipSpawner: No valid dockable provided")
		return
	
	# Wait a frame to ensure everything is initialized
	await get_tree().process_frame
	
	# Get dock properties
	var dock_pos: Vector2 = dockable.get_dock_position()
	var dock_rotation: float = dockable.get_dock_rotation()
	var dock_velocity: Vector2 = dockable.get_dock_velocity()
	
	# Calculate ship rotation (perpendicular to dock surface)
	var ship_rotation := Dockable.ship_rotation(dockable)
	
	# Get spawn offset if dockable has a ShipSpawn child
	var spawn_offset = Vector2.ZERO
	var ship_spawn = dockable.get_node_or_null("ShipSpawn") as ShipSpawn
	if ship_spawn:
		# Use ShipSpawn's rotated offset
		spawn_offset = ship_spawn.spawn_offset.rotated(dock_rotation)
	
	# Calculate final spawn position
	var spawn_pos = dock_pos + spawn_offset
	
	# Temporarily unpause for physics if needed
	var was_paused = get_tree().paused
	if was_paused:
		get_tree().paused = false
		await get_tree().physics_frame
		get_tree().paused = true
	
	if not is_instance_valid(ship):
		return
	
	# Set ship transform and velocity to match dock
	ship.global_position = spawn_pos
	ship.rotation = ship_rotation
	ship.linear_velocity = dock_velocity
	ship.angular_velocity = 0.0
	
	# Dock the way flying in would have: a Gate has its own state
	ship.dock_at(dockable, instant)
	
	print("Ship spawned at dock: ", dockable.name, " position: ", spawn_pos)
	spawn_complete.emit()

## Where the ship wakes adrift beside SRV-7, in the station's space:
## below and out past the belly, far enough that the station (which reaches down to y 341,
## more with its wing hanging) sits just off the top of the screen, and the FUEL TANK is in
## view ahead - with Rook's debris ring (2400 px off the station at its nearest) out of view.
const ADRIFT_OFFSET := Vector2(700, 950)
## Its heading and slow tumble, rad and rad/s, and how it drifts off the station, px/s.
const ADRIFT_ROTATION := 2.3
const ADRIFT_SPIN := 0.32
const ADRIFT_VELOCITY := Vector2(3.0, 2.0)

## A new game, or no dock to come back to: the ship adrift outside `station`, turning slowly
## over among the fine debris it woke in (WakeDrift). `with_drift` false leaves the debris
## out (a respawn: the player has seen it).
func spawn_adrift(station: Node2D, with_drift := true) -> void:
	if not station or not is_instance_valid(station):
		push_error("ShipSpawner: No station to wake beside")
		return
	await get_tree().process_frame
	if not is_instance_valid(station):
		return
	var velocity := Vector2.ZERO
	if station is RigidBody2D:
		velocity = (station as RigidBody2D).linear_velocity
	var pos := station.to_global(ADRIFT_OFFSET)
	await spawn_in_flight(pos, ADRIFT_ROTATION, velocity + ADRIFT_VELOCITY)
	if is_instance_valid(ship):
		ship.drift_spin = ADRIFT_SPIN
	if with_drift:
		for old in station.get_children():
			if old is WakeDrift:
				old.queue_free()
		var drift := WakeDrift.new()
		drift.position = ADRIFT_OFFSET
		station.add_child(drift)

## Docked at `station`'s own port (the first space port it holds), or the default dock if
## it has none: where the prologue's new game comes up.
func spawn_docked_at(station: Node2D) -> void:
	var dock: Node2D = null
	for node in get_tree().get_nodes_in_group("space_ports"):
		if station.is_ancestor_of(node) and Dockable.is_dockable(node):
			dock = node as Node2D
			break
	if not dock:
		dock = await find_default_dock()
	if not dock:
		push_warning("ShipSpawner: No dock at the station")
		return
	await spawn_at_dock(dock)

## Home: the saved dock, or the default if that one is gone.
## `path` is the save whose dock is home (the game save when empty).
func spawn_home(_gs: GameState, path: String = "") -> void:
	var dock: Node2D = await find_saved_dock(path)
	if not dock:
		dock = await find_default_dock()
	if not dock:
		push_warning("ShipSpawner: No dock to come home to")
		return
	await spawn_at_dock(dock)

## The station a new game wakes beside: the player's home (group "space_stations").
func find_home_station() -> Node2D:
	await get_tree().process_frame
	return get_tree().get_first_node_in_group("space_stations") as Node2D

## Put the ship back in open flight at `pos`, turned to `rot`, moving at `velocity`:
## a save made away from any dock (with Freight clamped, which no dock takes).
func spawn_in_flight(pos: Vector2, rot: float, velocity: Vector2) -> void:
	if not ship or not is_instance_valid(ship):
		push_error("ShipSpawner: No valid ship reference")
		return
	await get_tree().process_frame
	if not is_instance_valid(ship):
		return
	var state_machine = ship.get_node_or_null("StateMachine") as StateMachine
	if state_machine and state_machine.has_state("FlyingState"):
		state_machine.change_state("FlyingState")
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(rot, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, velocity)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	ship.global_position = pos
	ship.rotation = rot
	ship.linear_velocity = velocity
	ship.angular_velocity = 0.0
	spawn_complete.emit()

## Find the default dock for new games.
## Priority: SpaceStation > SpacePort > First dockable
func find_default_dock() -> Node2D:
	# Wait for scene to be ready
	await get_tree().process_frame
	
	var dockables := Dockable.all(get_tree())
	if dockables.is_empty():
		push_warning("ShipSpawner: No dockable entities found in scene")
		return null
	
	# First priority: SpaceStation
	for dockable in dockables:
		if dockable is SpaceStation:
			return dockable
	
	# Second priority: SpacePort
	for dockable in dockables:
		if dockable is SpacePort:
			return dockable
	
	# Fallback: first dockable
	return dockables[0]

## Find the saved dock from the save file.
## Returns null if no save exists or dock not found.
func find_saved_dock(path: String = "") -> Node2D:
	var dockable_key = Save.load_dockable_key(path)
	if dockable_key == "":
		return null
	
	# Need to wait for planets to update their positions after restore
	await get_tree().physics_frame
	
	var dockable = Save.find_dockable_by_key(get_tree(), dockable_key)
	# A berth that isn't there today (MOSS's carrier, gone) isn't home: the default is
	if dockable and is_instance_valid(dockable) and Dockable.accepts(dockable):
		# Wait one more frame to ensure dockable's transform is fully updated
		await get_tree().physics_frame
		return dockable
	
	return null
