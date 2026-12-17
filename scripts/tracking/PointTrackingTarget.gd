extends TrackingTarget
class_name PointTrackingTarget

var position: Vector2
var label: String

func _init(world_position: Vector2, target_label: String = Loc.t(&"NAV_WAYPOINT")) -> void:
	position = world_position
	label = target_label

func get_label() -> String:
	return label

func get_position() -> Vector2:
	return position
