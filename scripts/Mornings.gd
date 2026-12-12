extends RefCounted
class_name Mornings

## Which shift a morning of the prologue brings (Progress.Stage), from what the pilot has when
## the day starts, never from how many days have gone by. GameState asks at every new day
## (a rest, a lost clone's relaunch, a tow), and what is picked holds until the next: a cell
## bought at noon changes tomorrow, not today.
##
## The first that fits, top to bottom:
##   STONE_OUT  the TALLOW's stone is out of her, and not fitted in the Veld Gate
##   REMIND     the heading has been given, and her stone is still aboard
##   HEADING    the pilot owns the big cell, and her stone is still aboard
##   OPEN       her stone is fitted
##   JOB        the Foreman hasn't said he has a job yet
##   ORDINARY   anything else
##
## DAY_1 stays DAY_1 until a block has gone in. The storm ends all of it: once it has hit, the
## story stays where it is until the aftermath moves it on (StormAftermath).


## The stage of a day starting now on `progress`.
static func pick(progress: Progress) -> Progress.Stage:
	if not progress.in_prologue() or progress.flagged(Progress.STORM_HIT):
		return progress.stage()
	if progress.stage() == Progress.Stage.DAY_1 and not progress.outcome_met():
		return Progress.Stage.DAY_1
	var fitted := is_stone_fitted(progress)
	var out := fitted or progress.count(Progress.ARTIFACT_OUT) > 0
	if out and not fitted:
		return Progress.Stage.STONE_OUT
	if not out and progress.flagged(Progress.SIGNAL_FOUND):
		return Progress.Stage.REMIND
	if not out and Gear.owns(progress, Gear.CELL):
		return Progress.Stage.HEADING
	if fitted:
		return Progress.Stage.OPEN
	if not progress.flagged(Progress.JOB_TOLD):
		return Progress.Stage.JOB
	return Progress.Stage.ORDINARY


## Whether the TALLOW's stone is home in the Veld Gate (or, in an older save, went in at
## SRV-7's cargo bay).
static func is_stone_fitted(progress: Progress) -> bool:
	return progress.flagged(Progress.TALLOW_DONE) \
		or progress.holds(Progress.FITTED_STONES, str(GateChunks.STONE_1))


## A new game starting at `stage` (the dev panel's warps): the ledger given what the story it
## skipped would have, so the mornings after go on from there. Marked before the stage is set.
static func seed_for(progress: Progress, stage: Progress.Stage) -> void:
	if not stage in [Progress.Stage.DAY_1, Progress.Stage.JOB, Progress.Stage.POST_STORM]:
		progress.flag(Progress.JOB_TOLD)
	if stage in [Progress.Stage.HEADING, Progress.Stage.REMIND, Progress.Stage.STONE_OUT, Progress.Stage.OPEN]:
		for id in Gear.ALL:
			progress.mark(Progress.OWNED_GEAR, id)
	if stage in [Progress.Stage.REMIND, Progress.Stage.STONE_OUT, Progress.Stage.OPEN]:
		progress.flag(Progress.SIGNAL_FOUND)
	if stage == Progress.Stage.OPEN:
		progress.mark(Progress.FITTED_STONES, str(GateChunks.STONE_1))
		progress.flag(Progress.TALLOW_DONE)


## The calendar day a new game at `stage` opens on: the earliest the story could be there.
static func day_for(stage: Progress.Stage) -> int:
	match stage:
		Progress.Stage.JOB, Progress.Stage.ORDINARY:
			return 2
		Progress.Stage.HEADING:
			return 3
		Progress.Stage.REMIND, Progress.Stage.STONE_OUT, Progress.Stage.OPEN:
			return 4
	return 1
