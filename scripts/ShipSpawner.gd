extends Node
class_name ShipSpawner

signal spawn_complete()

@onready var ship: Ship = get_node("../Ship")

func _ready() -> void:
	pass

func spawn_at_dock(dockable: Node2D, instant: bool = true) -> void:
	if not ship or not is_instance_valid(ship):
		push_error("ShipSpawner: No valid ship reference")
		return

	if not Dockable.is_dockable(dockable):
		push_error("ShipSpawner: No valid dockable provided")
		return

	await get_tree().process_frame

	var dock_pos: Vector2 = dockable.get_dock_position()
	var dock_rotation: float = dockable.get_dock_rotation()
	var dock_velocity: Vector2 = dockable.get_dock_velocity()

	var ship_rotation := Dockable.ship_rotation(dockable)

	var spawn_offset = Vector2.ZERO
	var ship_spawn = dockable.get_node_or_null("ShipSpawn") as ShipSpawn
	if ship_spawn:
		spawn_offset = ship_spawn.spawn_offset.rotated(dock_rotation)

	var spawn_pos = dock_pos + spawn_offset

	var was_paused = get_tree().paused
	if was_paused:
		get_tree().paused = false
		await get_tree().physics_frame
		get_tree().paused = true

	if not is_instance_valid(ship):
		return

	ship.global_position = spawn_pos
	ship.rotation = ship_rotation
	ship.linear_velocity = dock_velocity
	ship.angular_velocity = 0.0

	ship.dock_at(dockable, instant)

	print("Ship spawned at dock: ", dockable.name, " position: ", spawn_pos)
	spawn_complete.emit()

const ADRIFT_OFFSET := Vector2(700, 950)
const ADRIFT_ROTATION := 2.3
const ADRIFT_SPIN := 0.32
const ADRIFT_VELOCITY := Vector2(3.0, 2.0)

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

func spawn_home(saved: SaveSnapshot) -> void:
	var dock: Node2D = await find_saved_dock(saved)
	if not dock:
		dock = await find_default_dock()
	if not dock:
		push_warning("ShipSpawner: No dock to come home to")
		return
	await spawn_at_dock(dock)

func find_home_station() -> Node2D:
	await get_tree().process_frame
	return get_tree().get_first_node_in_group("space_stations") as Node2D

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

func find_default_dock() -> Node2D:
	await get_tree().process_frame

	var dockables := Dockable.all(get_tree())
	if dockables.is_empty():
		push_warning("ShipSpawner: No dockable entities found in scene")
		return null

	for dockable in dockables:
		if dockable is SpaceStation:
			return dockable

	for dockable in dockables:
		if dockable is SpacePort:
			return dockable

	return dockables[0]

func find_saved_dock(saved: SaveSnapshot) -> Node2D:
	var dockable_key := saved.dockable_key()
	if dockable_key == "":
		return null

	await get_tree().physics_frame

	var dockable = Save.find_dockable_by_key(get_tree(), dockable_key)
	if dockable and is_instance_valid(dockable) and Dockable.accepts(dockable):
		await get_tree().physics_frame
		return dockable

	return null
