extends MinimapTarget
class_name MossCarrierMinimapTarget

const ECHO_RADIUS := 240.0

var node: Node2D
var _outline := PackedVector2Array()

func _init(n: Node2D, parts: Array[PackedVector2Array]) -> void:
	node = n
	_outline = silhouette(parts)

func get_minimap_position() -> Vector2:
	return node.global_position if is_minimap_visible() else Vector2.ZERO

func is_minimap_visible() -> bool:
	return node != null and is_instance_valid(node) and node.is_inside_tree() and node.is_visible_in_tree()

func get_minimap_node() -> Node2D:
	return node

func is_charted() -> bool:
	return true

func echo_world_radius() -> float:
	return ECHO_RADIUS

func echo_color() -> Color:
	return Colors.FRIENDLY

func chart_outline() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if _outline.is_empty() or not is_minimap_visible():
		return out
	out.append(node.global_transform * _outline)
	return out

static func silhouette(parts: Array[PackedVector2Array]) -> PackedVector2Array:
	var shape := PackedVector2Array()
	for part in parts:
		if shape.is_empty():
			shape = part
			continue
		var merged := Geometry2D.merge_polygons(shape, part)
		if merged.size() != 1:
			return PackedVector2Array()
		shape = merged[0]
	return shape
