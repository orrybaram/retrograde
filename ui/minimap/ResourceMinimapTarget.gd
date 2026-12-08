extends MinimapTarget
class_name ResourceMinimapTarget

## MinimapTarget for ScrapNode: the smallest echo on the scope. Only once a Sweep has
## found it.

## A chunk's reach, world px: far under the scope's smallest echo, so all scrap reads the same.
const ECHO_RADIUS := 25.0

var resource: ScrapNode

func _init(r: ScrapNode) -> void:
	resource = r

func get_minimap_position() -> Vector2:
	if not resource or not is_instance_valid(resource):
		return Vector2.ZERO

	# Nothing moves in flight: the Calendar places the node when the day turns
	return resource.global_position

func echo_world_radius() -> float:
	return ECHO_RADIUS

func is_minimap_visible() -> bool:
	# Only show if resource exists and is not depleted
	if not resource or not is_instance_valid(resource):
		return false
	if resource._is_depleted:
		return false
	# Orbital scrap seen from deep space is out of reach: no echo
	if resource.untouchable:
		return false
	# Scrap no Sweep has found yet echoes as debris instead (DebrisMinimapTarget)
	return resource.revealed

func hidden_by_layer() -> bool:
	return resource != null and is_instance_valid(resource) and resource.untouchable \
		and resource.revealed and not resource._is_depleted

func get_minimap_node() -> Node2D:
	return resource
