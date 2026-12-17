extends PointTrackingTarget
class_name SearchAreaTrackingTarget

var node: Node2D
var offset: Vector2

func _init(thing: Node2D, area_offset: Vector2, target_label: String = "???") -> void:
	node = thing
	offset = area_offset
	super(thing.global_position + area_offset if is_instance_valid(thing) else area_offset, target_label)

func get_position() -> Vector2:
	if node != null and is_instance_valid(node) and node.is_inside_tree():
		position = node.global_position + offset
	return position
