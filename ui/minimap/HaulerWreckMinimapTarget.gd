extends MinimapTarget
class_name HaulerWreckMinimapTarget

## MinimapTarget for the hauler down on Veld (HaulerWreck): nothing on the scope until the big
## derelict's computer has been read and its NAV LOG names the wreck (HaulerWreck.heard), then
## a ping on the scope in range, and a `? ? ?` search area on the chart from further off. Off
## the scope once the ship has flown close enough to name it; on the chart until its Cargo
## Bay has been pulled free.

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

## Unnamed on the chart until UNIT-7 has named it (Identifiable).
func chart_label() -> String:
	return HaulerWreck.NAME if _alive() and wreck.is_identified() else super()

## Located, it stays on the chart until its Cargo Bay has been torn out of the ground.
func in_play() -> bool:
	if not _alive() or not wreck.heard:
		return false
	var bay := wreck.find_piece()
	return bay != null and bay.is_buried()


func _alive() -> bool:
	return wreck != null and is_instance_valid(wreck)
