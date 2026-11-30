extends MinimapTarget
class_name BigDerelictMinimapTarget

## MinimapTarget for the big derelict out past Rook (BigDerelict): nothing on the scope
## until SR-7's dish comes back on the air and its great ping reaches the hull, then a ping
## on the scope in range, and a `? ? ?` search area on the chart from further off -
## something out there answered. Off the scope once it
## has been boarded; on the chart until its computer has been read.

var derelict: BigDerelict

func _init(d: BigDerelict) -> void:
	derelict = d

func get_minimap_position() -> Vector2:
	return derelict.global_position if _alive() else Vector2.ZERO

func is_ping() -> bool:
	return true

func is_minimap_visible() -> bool:
	return _alive() and derelict.heard and not derelict.is_boarded()

func get_minimap_node() -> Node2D:
	return derelict if _alive() else null

func search_radius() -> float:
	return SEARCH_RADIUS

func search_key() -> String:
	return derelict.key if _alive() else ""

func chart_label() -> String:
	return "DERELICT"

## Located, it stays on the chart until its computer has been read: boarding alone leaves
## something to go back for.
func in_play() -> bool:
	return _alive() and derelict.heard and not derelict.is_computer_read()

func _alive() -> bool:
	return derelict != null and is_instance_valid(derelict)
