extends MinimapTarget
class_name BigDerelictMinimapTarget

## MinimapTarget for the big derelict out past Rook (BigDerelict): nothing on the scope
## until SR-7's dish comes back on the air and its great ping reaches the hull, then a ping
## held on the rim so it gives the bearing - something out there answered. Gone once it has
## been boarded: it has been investigated.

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

func pins_to_edge() -> bool:
	return true

func _alive() -> bool:
	return derelict != null and is_instance_valid(derelict)
