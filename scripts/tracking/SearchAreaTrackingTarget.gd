extends PointTrackingTarget
class_name SearchAreaTrackingTarget

## A `???` waypoint on a search area: the area's centre, which rides with the thing it hides
## (MinimapTarget.search_center), so a waypoint set on day one still points at the area once
## the day turns and the planet under it has moved on. It is still a waypoint, done with once
## the ship reaches it (NavSystem.waypoint_reached). If the thing goes away, the waypoint
## stays where the area last was.

var node: Node2D
## The area's fixed offset from the thing, taken when it was set: the search key it hashes
## from is gone with the thing.
var offset: Vector2

func _init(thing: Node2D, area_offset: Vector2, target_label: String = "???") -> void:
	node = thing
	offset = area_offset
	super(thing.global_position + area_offset if is_instance_valid(thing) else area_offset, target_label)

func get_position() -> Vector2:
	if node != null and is_instance_valid(node) and node.is_inside_tree():
		position = node.global_position + offset
	return position
