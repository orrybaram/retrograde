extends MinimapTarget
class_name BigDerelictHullMinimapTarget

## The big derelict's hull on the scope (BigDerelict): a solid echo in its own shape,
## always there when it is in range - heard or not, boarded or not - so a ship can't fly
## into twenty-two hundred px of dead hull blind. It says nothing about what the thing is; that
## is the ping's job (BigDerelictMinimapTarget), which waits on SRV-7's dish and rings out on
## top of this. No search area: only the ping is heard from far off.

## Its reach, world px: the hull is about 2270 x 620, so this sits between half its length
## and half its beam. It sizes the nav diamond; the echo itself is the hull (echo_outline).
const HULL_RADIUS := 800.0

var derelict: BigDerelict

func _init(d: BigDerelict) -> void:
	derelict = d

func get_minimap_position() -> Vector2:
	return derelict.global_position if _alive() else Vector2.ZERO

func echo_world_radius() -> float:
	return HULL_RADIUS

## The hull's outline (BigDerelict.HULL) where it lies: long, and turned the way it lies,
## so it reads as a ship and not a blob.
func echo_outline() -> PackedVector2Array:
	if not _alive():
		return PackedVector2Array()
	return derelict.global_transform * PackedVector2Array(BigDerelict.HULL)

func is_minimap_visible() -> bool:
	return _alive()

func get_minimap_node() -> Node2D:
	return derelict if _alive() else null

func _alive() -> bool:
	return derelict != null and is_instance_valid(derelict)
