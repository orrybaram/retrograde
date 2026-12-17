extends RefCounted
# Name only Progress here (class cycle).
class_name Gear

const BOOST := "boost_rig"
const CELL := "big_cell"

const ALL: Array[String] = [BOOST, CELL]


static func owns(progress: Progress, id: String) -> bool:
	if progress == null:
		return false
	return progress.holds(Progress.OWNED_GEAR, id) or by_stage(progress, id)


static func by_stage(progress: Progress, id: String) -> bool:
	return id in ALL and not progress.flagged(Progress.GEAR_KEPT) and not progress.in_prologue()


static func grant(progress: Progress, id: String) -> bool:
	if not id in ALL or not progress.mark(Progress.OWNED_GEAR, id):
		return false
	EventBus.gear_fitted.emit(id)
	return true


static func start(progress: Progress) -> void:
	for id in ALL:
		if by_stage(progress, id):
			progress.mark(Progress.OWNED_GEAR, id)
	progress.flag(Progress.GEAR_KEPT)
