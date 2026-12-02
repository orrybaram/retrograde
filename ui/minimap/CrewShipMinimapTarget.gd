extends MinimapTarget
class_name CrewShipMinimapTarget

## MinimapTarget for a crew ship (CrewShip) out on its route: a small solid echo where the
## beam finds it, like any ship-sized thing, in the friendly green. Typed to Node2D, not CrewShip, so the two
## classes don't name each other.

## About the hull's half-length, world px (drawn at Minimap.ECHO_MIN_PX anyway).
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
