extends MinimapTarget
class_name HaulerWreckMinimapTarget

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

func chart_label() -> String:
	return Loc.t(HaulerWreck.NAME) if _alive() and wreck.is_identified() else super()

func in_play() -> bool:
	return _alive() and wreck.heard


func _alive() -> bool:
	return wreck != null and is_instance_valid(wreck)
