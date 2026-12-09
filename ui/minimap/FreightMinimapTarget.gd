extends MinimapTarget
class_name FreightMinimapTarget

## MinimapTarget for a piece of loose cargo (Freight) out in space: a felled block, a
## stone towed out of a hold, anything the clamp could take. It echoes blue (Colors.CARGO_ECHO)
## so cargo stands out from the scope's mustard junk. Not on the scope while it is clamped
## (it is on the nose), buried (a find for a coupling, not for the scope), lodged far below
## in a planet's layer, or a Section of SRV-7 (SectionMinimapTarget pings it, once found).
## Typed to Node2D, not Freight, so the two classes don't name each other.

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

## About the piece's own half-length, world px (drawn at Minimap.ECHO_MIN_PX anyway).
func echo_world_radius() -> float:
	return float(node.call("own_radius")) if is_minimap_visible() else 0.0

func echo_strength() -> float:
	return STRENGTH

func echo_color() -> Color:
	return Colors.CARGO_ECHO
