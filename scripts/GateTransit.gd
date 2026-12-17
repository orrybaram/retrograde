extends RefCounted
class_name GateTransit

const BLACK_HOLD := 0.9

static func destinations(from: Gate, tree: SceneTree) -> Array[Gate]:
	var linked: Array[Gate] = []
	if from == null or tree == null:
		return linked
	for node in tree.get_nodes_in_group("gates"):
		var gate := node as Gate
		if gate == null or gate == from or not gate.is_powered():
			continue
		linked.append(gate)
	linked.sort_custom(func(a: Gate, b: Gate) -> bool:
		return _orbit_distance(a) < _orbit_distance(b))
	return linked

static func _orbit_distance(gate: Gate) -> float:
	return gate.parent_planet.orbital_distance if gate.parent_planet else 0.0

static func label_for(gate: Gate) -> String:
	if gate == null or gate.parent_planet == null:
		return Loc.t(&"GATE_UNIDENTIFIED")
	return gate.parent_planet.planet_name.to_upper()

static func can_transit(from: Gate, to: Gate) -> bool:
	if from == null or to == null or from == to:
		return false
	return from.is_powered() and to.is_powered()

static func arrive(ship: Ship, destination: Gate) -> void:
	if ship == null or not is_instance_valid(destination):
		return
	var dock := destination.get_dock_transform()
	ship.global_position = dock.origin
	ship.rotation = dock.get_rotation() + PI / -2.0
	ship.linear_velocity = destination.get_dock_velocity()
	ship.angular_velocity = 0.0
	ship.dock_at(destination, true)

static func run(ship: Ship, destination: Gate) -> void:
	if ship == null or not ship.is_inside_tree() or not is_instance_valid(destination):
		return
	var tree := ship.get_tree()
	var main := tree.get_first_node_in_group("main")
	Sfx.play(&"gate_transit")
	if main and main.has_method("_black_out"):
		main._black_out()
	await tree.create_timer(BLACK_HOLD, true, false, true).timeout
	if not is_instance_valid(ship) or not is_instance_valid(destination):
		return
	arrive(ship, destination)
	_persist(ship)
	if main and main.has_method("_wake_from_black"):
		await main._wake_from_black()
	RobotRadio.request(RobotRadio.MSG_FIRST_TRANSIT)

static func _persist(ship: Ship) -> void:
	var gs := ship.get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		Save.save(gs, ship)
