extends MinimapTarget
class_name BigDerelictMinimapTarget

## MinimapTarget for the big derelict short of Veld (BigDerelict): nothing on the scope
## until SRV-7's dish comes back on the air and its great ping reaches the hull, then a ping
## on the scope in range, and a `? ? ?` search area on the chart from further off -
## something out there answered. Off the scope once it
## has been boarded. Once located it stays on the chart for good: a landmark, and the
## way back to the hauler's trail. A pilot who boards it before anything has heard it has
## placed it on the chart too (BigDerelict.mark_boarded).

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

## The unknown signal while the pilot is being sent to it: one who had already been aboard still
## has a signal to find on the chart.
func chart_label() -> String:
	return "UNKNOWN SIGNAL" if _alive() and derelict.is_sought() else "DERELICT"

## Located, it stays on the chart for good, read or not.
func in_play() -> bool:
	return _alive() and (derelict.heard or derelict.is_boarded())

func _alive() -> bool:
	return derelict != null and is_instance_valid(derelict)
