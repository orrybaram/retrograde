extends RefCounted
class_name Gear

## The ship's gear: the ids, and whether the pilot has a piece. The big cell is bought from MOSS off
## his carrier (TraderStock); the boost is every hull's own, shut until the pilot shears its
## regulator off (Regulator). The ledger keeps what is had (Progress.OWNED_GEAR, keyed by these ids), and owned
## gear stays for good: the carrier stops coming at the storm, the gear does not come off.
##
## A save from before the store sold gear never bought any. One made in the prologue is given
## what its day took for granted as it loads (Progress.OLD_DAY_GEAR); one past the storm counts
## all of it as owned (`by_stage`). A new game keeps its gear in the ledger alone
## (Progress.GEAR_KEPT, `start`). A bare ledger (tests, labs) is an old save at POST_STORM, so
## it owns everything, as the game was before.
##
## Names only Progress: Drive, Cell and the rest can ask it without a class_name cycle.

## The Burn, open: holding boost with thrust gives a hard shove. The id is from when MOSS sold it
## as a rig; saves hold it.
const BOOST := "boost_rig"
## Half again the Aux cell (day length). The Foreman's job waits on it (Mornings).
const CELL := "big_cell"

const ALL: Array[String] = [BOOST, CELL]


## Whether the pilot owns gear `id`: bought or opened (the ledger holds it), or the story is past where
## it was needed (`by_stage`).
static func owns(progress: Progress, id: String) -> bool:
	if progress == null:
		return false
	return progress.holds(Progress.OWNED_GEAR, id) or by_stage(progress, id)


## Whether the stage alone counts `id` as owned: POST_STORM, in a save from before gear was
## kept (an old save, a bare ledger). Never in a new game.
static func by_stage(progress: Progress, id: String) -> bool:
	return id in ALL and not progress.flagged(Progress.GEAR_KEPT) and not progress.in_prologue()


## Marks `id` owned in the ledger and announces it (EventBus.gear_fitted). Returns whether
## this call is what marked it.
static func grant(progress: Progress, id: String) -> bool:
	if not id in ALL or not progress.mark(Progress.OWNED_GEAR, id):
		return false
	EventBus.gear_fitted.emit(id)
	return true


## A new game on `progress` (already at its stage): from now on only the ledger says what is
## owned. A POST_STORM one is given all of it, quietly, as the story it skipped would have
## (a warp into the prologue: Mornings.seed_for).
static func start(progress: Progress) -> void:
	for id in ALL:
		if by_stage(progress, id):
			progress.mark(Progress.OWNED_GEAR, id)
	progress.flag(Progress.GEAR_KEPT)
