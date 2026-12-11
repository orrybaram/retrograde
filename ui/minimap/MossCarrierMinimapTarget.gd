extends MinimapTarget
class_name MossCarrierMinimapTarget

## MinimapTarget for MOSS's carrier (MossCarrier): charted while it is in, traced as its hull
## (engine, both mast modules, the greenhouse and the crew capsule on one spine) in the
## friendly green, so the trader can be picked out off SRV-7's strip. Panels, radiators and
## the bowsprit are left off: only the hulls are solid. Too small on the scope to read as a
## shape, it falls back to a small green ring. It turns up after the game has started on its
## days, so the beam rings it out once when it first comes in.
##
## Typed to Node2D, not MossCarrier, so the two classes don't name each other: the carrier
## hands over its hull boxes (px, about its middle) when it makes this.

## Roughly the carrier's reach, world px: half its length.
const ECHO_RADIUS := 240.0

var node: Node2D
## The silhouette in the carrier's space, one closed contour.
var _outline := PackedVector2Array()

## `hull` is the carrier's hull boxes in its own px; `spine` the band joining them.
func _init(n: Node2D, hull: Array[Rect2], spine: Rect2) -> void:
	node = n
	_outline = silhouette(hull, spine)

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

## The boxes merged along the spine into one outer contour; empty if any box misses it.
static func silhouette(hull: Array[Rect2], spine: Rect2) -> PackedVector2Array:
	var shape := _rect_points(spine)
	for box in hull:
		var merged := Geometry2D.merge_polygons(shape, _rect_points(box))
		if merged.size() != 1:
			return PackedVector2Array()
		shape = merged[0]
	return shape

static func _rect_points(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
