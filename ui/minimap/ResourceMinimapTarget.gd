extends MinimapTarget
class_name ResourceMinimapTarget

const ECHO_RADIUS := 25.0

var resource: ScrapNode

func _init(r: ScrapNode) -> void:
	resource = r

func get_minimap_position() -> Vector2:
	if not resource or not is_instance_valid(resource):
		return Vector2.ZERO

	return resource.global_position

func echo_world_radius() -> float:
	return ECHO_RADIUS

func is_minimap_visible() -> bool:
	if not resource or not is_instance_valid(resource):
		return false
	if resource._is_depleted:
		return false
	if resource.untouchable:
		return false
	return resource.revealed

func hidden_by_layer() -> bool:
	return resource != null and is_instance_valid(resource) and resource.untouchable \
		and resource.revealed and not resource._is_depleted

func get_minimap_node() -> Node2D:
	return resource
