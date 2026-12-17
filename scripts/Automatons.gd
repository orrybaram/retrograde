class_name Automatons

const GUIDE := preload("res://entities/Robot/CheerfulGuideNPC.tres")

const ALL := [GUIDE]


static func met(gs: GameState) -> Array[NPCData]:
	var known: Array[NPCData] = []
	if gs == null:
		return known
	for npc in ALL:
		if gs.progress.holds(Progress.MET_AUTOMATONS, npc.record_key()):
			known.append(npc)
	return known
