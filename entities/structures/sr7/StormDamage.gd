class_name StormDamage

const GROUP := &"storm_damage"

static func shows(tree: SceneTree) -> bool:
	var gs := tree.get_first_node_in_group("game_state") as GameState if tree else null
	if gs == null:
		return true
	return not gs.progress.in_prologue() or gs.progress.flagged(Progress.STORM_HIT)
