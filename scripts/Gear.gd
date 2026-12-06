extends RefCounted
class_name Gear

## Ship gear bought at SRV-7's store (DockStore): the ids, and whether the pilot owns a piece.
## The ledger keeps what was bought (Progress.OWNED_GEAR, keyed by these ids), and owned gear
## stays for good: the store closes at the storm, the gear does not come off.
##
## A save from before the store sold gear never bought any, but the story it reached needed
## it: one past DAY_2 counts the BOOST rig as owned, one past DAY_3 the big CELL (`owns`). A
## bare ledger (tests, labs) is POST_STORM, so it owns everything, as the game was before.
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


## Whether the stage alone counts `id` as owned: BOOST past DAY_2, CELL past DAY_3 (an old
## save, a POST_STORM game, a bare ledger).
static func by_stage(progress: Progress, id: String) -> bool:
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
