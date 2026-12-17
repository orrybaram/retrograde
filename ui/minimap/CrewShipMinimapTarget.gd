extends MinimapTarget
class_name CrewShipMinimapTarget

const ECHO_RADIUS := 14.0
const STRENGTH := 0.8

var node: Node2D

func _init(n: Node2D) -> void:
	node = n

func get_minimap_position() -> Vector2:
	return node.global_position if is_minimap_visible() else Vector2.ZERO

func is_minimap_visible() -> bool:
	return node != null and is_instance_valid(node) and node.is_inside_tree() and node.is_visible_in_tree()

func get_minimap_node() -> Node2D:
	return node

func echo_world_radius() -> float:
	return ECHO_RADIUS

func echo_strength() -> float:
	return STRENGTH

func echo_color() -> Color:
	return Colors.FRIENDLY
