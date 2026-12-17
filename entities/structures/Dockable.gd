extends RefCounted
class_name Dockable

const GROUP := "dockable"
const METHODS: Array[StringName] = [
	&"get_dock_position", &"get_dock_rotation", &"get_dock_distance",
	&"get_dock_velocity", &"accepts_docking",
]

static func is_dockable(node: Object) -> bool:
	if node == null or not is_instance_valid(node) or not node is Node2D:
		return false
	for method in METHODS:
		if not node.has_method(method):
			return false
	return true

static func accepts(node: Object) -> bool:
	return is_dockable(node) and node.accepts_docking()

static func offers_rest(node: Object) -> bool:
	return accepts(node) and ((node as Node).is_in_group("space_ports") or (node as Node).is_in_group("gates"))

static func all(tree: SceneTree) -> Array[Node2D]:
	var found: Array[Node2D] = []
	for node in tree.get_nodes_in_group(GROUP):
		if is_dockable(node):
			found.append(node as Node2D)
	return found

static func nearest(tree: SceneTree, at: Vector2) -> Node2D:
	var best: Node2D = null
	var best_dist := INF
	for node in all(tree):
		if not node.accepts_docking():
			continue
		var dist: float = at.distance_to(node.get_dock_position())
		if dist < node.get_dock_distance() and dist < best_dist:
			best_dist = dist
			best = node
	return best

static func ship_rotation(node: Node2D) -> float:
	return node.get_dock_rotation() + PI / -2.0

static func approach_ok(node: Node2D, rotation: float, velocity: Vector2, max_angle: float) -> bool:
	var slow: bool = (velocity - node.get_dock_velocity()).length() < 50.0
	var angle := absf(wrapf(rotation - ship_rotation(node), -PI, PI))
	return slow and angle <= max_angle

static func docked_state_for(node: Node2D) -> String:
	return "GateDockedState" if node.is_in_group("gates") else "LandedState"
