extends MinimapTarget
class_name BigDerelictMinimapTarget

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
	return Loc.t(&"NAV_DERELICT") if _alive() and derelict.is_identified() else Loc.t(&"NAV_UNKNOWN_SIGNAL")

func in_play() -> bool:
	return _alive() and (derelict.heard or derelict.is_boarded())

func _alive() -> bool:
	return derelict != null and is_instance_valid(derelict)
