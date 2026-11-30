extends MinimapTarget
class_name HaulerWreckMinimapTarget

## MinimapTarget for the hauler down on Veld (HaulerWreck): nothing on the scope until SR-7's
## dish comes back on the air and its great ping reaches the wreck, then a ping on the scope in
## range, and a `? ? ?` search area on the chart from further off - something out there answered. Gone once the ship has flown
## close enough to name it: it has been investigated.

## How far out the chart's `? ? ?` area reaches around it, world px.
const SEARCH_RADIUS := 3000.0

var wreck: HaulerWreck

func _init(w: HaulerWreck) -> void:
	wreck = w

func get_minimap_position() -> Vector2:
	return wreck.global_position if _alive() else Vector2.ZERO

func is_ping() -> bool:
	return true

func is_minimap_visible() -> bool:
	return _alive() and wreck.heard and not wreck.is_identified()

func get_minimap_node() -> Node2D:
	return wreck if _alive() else null

func search_radius() -> float:
	return SEARCH_RADIUS

func search_key() -> String:
	return wreck.save_key() if _alive() else ""


func _alive() -> bool:
	return wreck != null and is_instance_valid(wreck)
