extends Node
class_name Gameplay

## Whether a game is on, for anything that only works while the player is flying one.
## Names neither Main nor Ship: both reach scripts that ask this, and naming them back would
## be a class_name cycle.

## Whether Main has a game running (not the start menu, not a game over), asked from `node`,
## which must be in the tree. `without_main` is the answer when there is no Main, as in a test
## or a scene run on its own. A paused game still counts.
static func is_playing(node: Node, without_main := true) -> bool:
	var main := node.get_tree().get_first_node_in_group("main")
	return main.is_playing() if main else without_main
