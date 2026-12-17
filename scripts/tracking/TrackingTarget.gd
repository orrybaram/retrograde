extends RefCounted
class_name TrackingTarget


func get_label() -> String:
	return ""

func get_position() -> Vector2:
	return Vector2.ZERO

func get_velocity() -> Vector2:
	return Vector2.ZERO

func is_valid() -> bool:
	return true

func get_arrival_radius() -> float:
	return 80.0
