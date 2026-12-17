extends Node2D


func accepts_docking() -> bool:
	var carrier := get_parent()
	return carrier != null and bool(carrier.get("present"))


func get_dock_position() -> Vector2:
	return to_global(Vector2(0.0, -1.0))


func get_dock_rotation() -> float:
	return global_rotation


func get_dock_distance() -> float:
	return 60.0


func get_dock_velocity() -> Vector2:
	var node := get_parent()
	while node and not node is RigidBody2D:
		node = node.get_parent()
	var body := node as RigidBody2D
	if body == null:
		return Vector2.ZERO
	var r := get_dock_position() - body.global_position
	return body.linear_velocity + body.angular_velocity * Vector2(-r.y, r.x)
