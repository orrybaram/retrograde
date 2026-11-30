extends MinimapTarget
class_name BigDerelictHullMinimapTarget

## The big derelict's hull on the scope (BigDerelict): a plain solid echo at its own size,
## always there when it is in range - heard or not, boarded or not - so a ship can't fly
## into fifteen hundred px of dead hull blind. It says nothing about what the thing is; that
## is the ping's job (BigDerelictMinimapTarget), which waits on SR-7's dish and rings out on
## top of this. No search area: only the ping is heard from far off.

## Its reach, world px: the hull is about 1520 x 500, so this sits between half its length
## and half its beam. A smudge is round; this one is big enough to steer around.
const HULL_RADIUS := 600.0

var derelict: BigDerelict

func _init(d: BigDerelict) -> void:
	derelict = d

func get_minimap_position() -> Vector2:
	return derelict.global_position if _alive() else Vector2.ZERO

func echo_world_radius() -> float:
	return HULL_RADIUS

func is_minimap_visible() -> bool:
	return _alive()

func get_minimap_node() -> Node2D:
	return derelict if _alive() else null

func _alive() -> bool:
	return derelict != null and is_instance_valid(derelict)
