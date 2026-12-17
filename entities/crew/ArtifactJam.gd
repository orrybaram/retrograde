extends RefCounted
class_name ArtifactJam

const GROUP := &"tallow_artifact"
const CUT_WITHIN := 120.0
const SCRAMBLE_FROM := 420.0
const MAX_SHARE := 0.03
const FAINTEST := CrewChannel.CLEAR_FROM * (1.0 - MAX_SHARE / CrewChannel.MAX_SCRAMBLE)


static func signal_at(distance: float) -> float:
	if distance >= SCRAMBLE_FROM:
		return 1.0
	if distance <= CUT_WITHIN:
		return 0.0
	var t := inverse_lerp(CUT_WITHIN, SCRAMBLE_FROM, distance)
	return lerpf(FAINTEST, CrewChannel.CLEAR_FROM, t)


static func find(tree: SceneTree) -> Node2D:
	return tree.get_first_node_in_group(GROUP) as Node2D if tree else null


static func find_aboard(tree: SceneTree) -> Node2D:
	if tree == null:
		return null
	for node in tree.get_nodes_in_group(GROUP):
		if not node.is_in_group(&"freight"):
			return node as Node2D
	return null


static func carried_by(ship: Node2D) -> bool:
	if ship == null or not is_instance_valid(ship):
		return false
	var held: Variant = ship.get("freight")
	return held is Node and is_instance_valid(held) and (held as Node).is_in_group(GROUP)


static func signal_for(ship: Node2D) -> float:
	if ship == null or not ship.is_inside_tree():
		return 1.0
	if carried_by(ship):
		return 0.0
	var box := find_aboard(ship.get_tree())
	if box == null:
		return 1.0
	return signal_at(ship.global_position.distance_to(box.global_position))
