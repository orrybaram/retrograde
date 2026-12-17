extends MinimapTarget
class_name DebrisMinimapTarget

const ECHO_RADIUS := ResourceMinimapTarget.ECHO_RADIUS
const STRENGTH := 0.45

var node: OrbitalNode

func _init(n: OrbitalNode) -> void:
	node = n

func get_minimap_position() -> Vector2:
	if not node or not is_instance_valid(node):
		return Vector2.ZERO
	return node.global_position

func echo_world_radius() -> float:
	return ECHO_RADIUS

func echo_strength() -> float:
	return STRENGTH

func is_minimap_visible() -> bool:
	if not node or not is_instance_valid(node):
		return false
	if node.untouchable:
		return false
	var scrap := node as ScrapNode
	return scrap == null or scrap.echoes_as_debris()

func hidden_by_layer() -> bool:
	if not node or not is_instance_valid(node) or not node.untouchable:
		return false
	var scrap := node as ScrapNode
	return scrap == null or scrap.echoes_as_debris()

func get_minimap_node() -> Node2D:
	return node
