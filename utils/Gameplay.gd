extends Node
# Must not name Main or Ship (class cycle).
class_name Gameplay


static func is_playing(node: Node, without_main := true) -> bool:
	var main := node.get_tree().get_first_node_in_group("main")
	return main.is_playing() if main else without_main
