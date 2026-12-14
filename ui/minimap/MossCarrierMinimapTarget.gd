extends MinimapTarget
class_name MossCarrierMinimapTarget

## MinimapTarget for MOSS's carrier (MossCarrier): charted while it is in, traced as the
## ship it is drawn as (hulls, the stepped panels and radiators, the pad and the bowsprit) in
## the friendly green, so the trader can be picked out off SRV-7's strip. Too small on the scope to read as a
## shape, it falls back to a small green ring. It turns up after the game has started on its
## days, so the beam rings it out once when it first comes in.
##
## Typed to Node2D, not MossCarrier, so the two classes don't name each other: the carrier
## hands over its parts (MossCarrier.chart_parts: px, about its middle) when it makes this.
## The system map traces it through the same target (SystemMap).

## Roughly the carrier's reach, world px: half its length.
const ECHO_RADIUS := 240.0

var node: Node2D
## The silhouette in the carrier's space, one closed contour.
var _outline := PackedVector2Array()

## `parts` are the carrier's shapes in its own px, each touching one before it.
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

## The parts merged in order into one outer contour; empty if any part misses the rest.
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
