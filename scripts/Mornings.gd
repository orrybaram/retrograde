extends RefCounted
class_name Mornings

const JOB_DAY := MossCarrier.FIRST_DAY + MossCarrier.EVERY - 1


static func pick(progress: Progress, day: int) -> Progress.Stage:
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
	if not out and day < JOB_DAY and not progress.flagged(Progress.JOB_TOLD):
		return Progress.Stage.ORDINARY
	if not out and Gear.owns(progress, Gear.CELL):
		return Progress.Stage.HEADING
	if fitted:
		return Progress.Stage.OPEN
	if not progress.flagged(Progress.JOB_TOLD):
		return Progress.Stage.JOB
	return Progress.Stage.ORDINARY


static func is_stone_fitted(progress: Progress) -> bool:
	return progress.flagged(Progress.TALLOW_DONE) \
		or progress.holds(Progress.FITTED_STONES, str(GateChunks.STONE_1))


static func seed_for(progress: Progress, stage: Progress.Stage) -> void:
	if not stage in [Progress.Stage.DAY_1, Progress.Stage.JOB, Progress.Stage.ORDINARY, Progress.Stage.POST_STORM]:
		progress.flag(Progress.JOB_TOLD)
	if stage in [Progress.Stage.HEADING, Progress.Stage.REMIND, Progress.Stage.STONE_OUT, Progress.Stage.OPEN]:
		for id in Gear.ALL:
			progress.mark(Progress.OWNED_GEAR, id)
	if stage in [Progress.Stage.REMIND, Progress.Stage.STONE_OUT, Progress.Stage.OPEN]:
		progress.flag(Progress.SIGNAL_FOUND)
	if stage == Progress.Stage.OPEN:
		progress.mark(Progress.FITTED_STONES, str(GateChunks.STONE_1))
		progress.flag(Progress.TALLOW_DONE)


static func day_for(stage: Progress.Stage) -> int:
	match stage:
		Progress.Stage.ORDINARY:
			return 2
		Progress.Stage.JOB, Progress.Stage.HEADING, Progress.Stage.REMIND, Progress.Stage.STONE_OUT, Progress.Stage.OPEN:
			return JOB_DAY
	return 1
