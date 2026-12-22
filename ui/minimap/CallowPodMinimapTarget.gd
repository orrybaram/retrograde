extends MinimapTarget
class_name CallowPodMinimapTarget

const KEY := "callow_pod"

# Untyped: naming CallowPod here would close a class cycle
var pod: Node2D

func _init(p: Node2D) -> void:
	pod = p

func get_minimap_position() -> Vector2:
	return pod.call("chart_position") if _alive() else Vector2.ZERO

func is_ping() -> bool:
	return true

func is_minimap_visible() -> bool:
	return _alive() and bool(pod.call("is_heard")) and not bool(pod.call("is_emptied"))

# From orbit it's charted where it was, not where the layer has pushed it
func hidden_by_layer() -> bool:
	return _alive() and pod.modulate.a < 0.5

func get_minimap_node() -> Node2D:
	return pod if _alive() else null

func search_radius() -> float:
	return SEARCH_RADIUS

# Seen before the crew mention it, it goes straight on the chart
func charts_on_sight() -> bool:
	return true

func search_key() -> String:
	return KEY

func chart_label() -> String:
	return Loc.t(&"NAV_STORES_POD")

func in_play() -> bool:
	return _alive()

func _alive() -> bool:
	return pod != null and is_instance_valid(pod) and pod.is_inside_tree()
