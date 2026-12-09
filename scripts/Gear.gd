extends RefCounted
class_name Gear

## Ship gear bought from MOSS off his carrier (TraderStock): the ids, and whether the pilot owns a
## piece. The ledger keeps what was bought (Progress.OWNED_GEAR, keyed by these ids), and owned
## gear stays for good: the carrier stops coming at the storm, the gear does not come off.
##
## A save from before the store sold gear never bought any, but the story it reached needed
## it: one past DAY_2 counts the BOOST rig as owned, one past DAY_3 the big CELL (`by_stage`).
## A new game keeps its gear in the ledger alone (Progress.GEAR_KEPT, `start`): a pilot who
## reaches DAY_3 without the rig still has to buy it. A bare ledger (tests, labs) is an old
## save at POST_STORM, so it owns everything, as the game was before.
##
## Names only Progress: Drive, Cell and the rest can ask it without a class_name cycle.

## The Burn: holding boost with thrust gives a hard shove.
const BOOST := "boost_rig"
## A fifth more Aux cell (day length).
const CELL := "big_cell"

const ALL: Array[String] = [BOOST, CELL]


## Whether the pilot owns gear `id`: bought (the ledger holds it), or the story is past where
## it was needed (`by_stage`).
static func owns(progress: Progress, id: String) -> bool:
	if progress == null:
		return false
	return progress.holds(Progress.OWNED_GEAR, id) or by_stage(progress, id)


## Whether the stage alone counts `id` as owned: BOOST past DAY_2, CELL past DAY_3, in a
## save from before gear was kept (an old save, a bare ledger). Never in a new game.
static func by_stage(progress: Progress, id: String) -> bool:
	if progress.flagged(Progress.GEAR_KEPT):
		return false
	match id:
		BOOST:
			return progress.stage() > Progress.Stage.DAY_2
		CELL:
			return progress.stage() > Progress.Stage.DAY_3
	return false


## Marks `id` owned in the ledger and announces it (EventBus.gear_fitted). Returns whether
## this call is what marked it.
static func grant(progress: Progress, id: String) -> bool:
	if not id in ALL or not progress.mark(Progress.OWNED_GEAR, id):
		return false
	EventBus.gear_fitted.emit(id)
	return true


## A new game on `progress` (already at its stage): from now on only the ledger says what is
## owned. A game started past where gear was needed (a dev warp, a POST_STORM new game) is
## given it, quietly, as the story it skipped would have.
static func start(progress: Progress) -> void:
	for id in ALL:
		if by_stage(progress, id):
			progress.mark(Progress.OWNED_GEAR, id)
	progress.flag(Progress.GEAR_KEPT)
