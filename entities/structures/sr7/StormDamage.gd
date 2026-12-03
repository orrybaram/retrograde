class_name StormDamage

## Whether SRV-7 shows the storm's damage: scorched plates, the leaking tank, the observatory's
## smashed glass, dead windows. The prologue's station is clean. The storm (Progress.STORM_HIT)
## and every game past the prologue show it, and nothing ever repairs it.
##
## A node that shows damage joins GROUP and has a `refresh()`; SpaceStation.refresh_all calls
## it with the rest of the station.

const GROUP := &"storm_damage"

## True with no game running (a lab scene, a test): the station as it is for most of the game.
static func shows(tree: SceneTree) -> bool:
	var gs := tree.get_first_node_in_group("game_state") as GameState if tree else null
	if gs == null:
		return true
	return not gs.progress.in_prologue() or gs.progress.flagged(Progress.STORM_HIT)
