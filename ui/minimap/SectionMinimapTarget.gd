extends MinimapTarget
class_name SectionMinimapTarget

## MinimapTarget for a piece of SRV-7 not yet back in its Mount: a
## ping, so the beam finding it sends a ring out from it, where solid things only echo. Only on
## the scope in range: from further off it is a `? ? ?` search area on the chart. Not there until the piece has been
## found (Mount.marks_section): a Sweep near it, or the piece answering its empty Mount's call -
## the alarm at the cut leads the player to the Mount, and a Sweep there to the piece. Gone once the piece is seated, and while the ship has
## it clamped (it is right there on the nose).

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

## A piece of SRV-7 is worth flying to: it rings out blue, like loose cargo.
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
