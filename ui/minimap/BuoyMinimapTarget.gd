extends MinimapTarget
class_name BuoyMinimapTarget

const STRENGTH := 1.0

# Untyped: naming BuoyRoad here would close a class cycle
var road: Node2D
var index := 0


func _init(on: Node2D, i: int) -> void:
	road = on
	index = i


func get_minimap_position() -> Vector2:
	return (road.get("pairs")[index] as Transform2D).origin


func is_minimap_visible() -> bool:
	return is_instance_valid(road) and road.is_inside_tree() and road.modulate.a > 0.5 and bool(road.call("is_seen", index))


# Keeps a newly seen pair from ringing on the scope like a discovery
func hidden_by_layer() -> bool:
	return not is_minimap_visible()


func get_minimap_node() -> Node2D:
	return road


func echo_strength() -> float:
	return STRENGTH
