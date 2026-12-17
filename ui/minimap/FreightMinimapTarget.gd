extends MinimapTarget
class_name FreightMinimapTarget

const STRENGTH := 0.9

var node: Node2D

func _init(n: Node2D) -> void:
	node = n

func get_minimap_position() -> Vector2:
	return node.global_position if is_minimap_visible() else Vector2.ZERO

func is_minimap_visible() -> bool:
	return node != null and is_instance_valid(node) and node.is_inside_tree() \
		and node.is_visible_in_tree() and bool(node.call("echoes_on_scope"))

func get_minimap_node() -> Node2D:
	return node

func echo_world_radius() -> float:
	return float(node.call("own_radius")) if is_minimap_visible() else 0.0

func echo_strength() -> float:
	return STRENGTH

func echo_color() -> Color:
	return Colors.CARGO_ECHO
