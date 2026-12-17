extends MinimapTarget
class_name BigDerelictHullMinimapTarget

const HULL_RADIUS := 800.0

var derelict: BigDerelict

func _init(d: BigDerelict) -> void:
	derelict = d

func get_minimap_position() -> Vector2:
	return derelict.global_position if _alive() else Vector2.ZERO

func echo_world_radius() -> float:
	return HULL_RADIUS

func echo_outline() -> PackedVector2Array:
	if not _alive():
		return PackedVector2Array()
	return derelict.global_transform * PackedVector2Array(BigDerelict.HULL)

func is_minimap_visible() -> bool:
	return _alive()

func get_minimap_node() -> Node2D:
	return derelict if _alive() else null

func _alive() -> bool:
	return derelict != null and is_instance_valid(derelict)
