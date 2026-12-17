extends MinimapTarget
class_name SectionMinimapTarget

var mount: Mount
var _section: Freight = null

func _init(m: Mount) -> void:
	mount = m

func _piece() -> Freight:
	if _section == null or not is_instance_valid(_section) or _section.is_queued_for_deletion():
		_section = mount._find_section() if mount and is_instance_valid(mount) else null
	return _section

func get_minimap_position() -> Vector2:
	var f := _piece()
	return f.global_position if f else Vector2.ZERO

func is_ping() -> bool:
	return true

func echo_color() -> Color:
	return Colors.CARGO_ECHO

func is_minimap_visible() -> bool:
	if mount == null or not is_instance_valid(mount) or mount.seated or not mount.marks_section():
		return false
	var f := _piece()
	return f != null and not f.is_clamped()

func get_minimap_node() -> Node2D:
	return _piece()

func search_radius() -> float:
	return SEARCH_RADIUS

func search_key() -> String:
	return mount.section if mount and is_instance_valid(mount) else ""

func chart_label() -> String:
	var f := _piece()
	return f.label if f else super()
