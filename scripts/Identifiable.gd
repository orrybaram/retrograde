class_name Identifiable
extends RefCounted

const RANGE := 1000.0

static func in_range(ship_position: Vector2, find_position: Vector2) -> bool:
	return ship_position.distance_squared_to(find_position) <= RANGE * RANGE
