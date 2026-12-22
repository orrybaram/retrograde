extends RefCounted
class_name CrewDays

const BERTHS := {
	"DALLA": [Vector2(280.0, -101.0), -PI / 2.0],
	"OLLO": [Vector2(420.0, -101.0), -PI / 2.0],
}
const OVER_THE_BOW := Vector2(1010.0, -330.0)

const DALLA_ON_ME := &"CREW_DALLA_ON_ME"
const DALLA_ROOK: Array[StringName] = [
	&"CREW_DALLA_ROOK_1",
	&"CREW_DALLA_ROOK_2",
	&"CREW_DALLA_ROOK_3",
]
const DALLA_KEEP_UP := &"CREW_DALLA_KEEP_UP"
const DALLA_FLANK_WAIT := &"CREW_DALLA_FLANK_WAIT"


static func routes(stage: int) -> Array[CrewRoute]:
	match stage:
		Progress.Stage.DAY_1:
			return [
				_dalla_escort(),
				_route("OLLO", Vector2(3700.0, -1200.0), [Vector2(2900.0, -850.0)], 2.0, 15.0),
			]
		Progress.Stage.HEADING, Progress.Stage.REMIND:
			return [
				_dalla_flank(),
				_route("OLLO", Vector2(3600.0, -1250.0), [Vector2(2900.0, -900.0)], 1.0, 15.0),
			]
		Progress.Stage.JOB, Progress.Stage.ORDINARY, Progress.Stage.STONE_OUT, Progress.Stage.OPEN:
			return [
				_route("DALLA", Vector2(3400.0, -1100.0), [Vector2(2900.0, -800.0)], 2.0, 16.0),
				_route("OLLO", Vector2(3700.0, 1100.0), [OVER_THE_BOW, Vector2(3000.0, 850.0)], 4.0, 14.0),
			]
	return []


static func _dalla_escort() -> CrewRoute:
	var r := _route("DALLA", Vector2(3300.0, -1100.0), [OVER_THE_BOW, Vector2(2900.0, -800.0)], 1.5, 30.0)
	r.speed = 150.0
	r.escort = true
	r.lesson = CrewLesson.CUT
	r.escort_start_line = DALLA_ON_ME
	r.escort_lag_line = DALLA_KEEP_UP
	r.snap_radius = 2000.0
	r.sight_lines = DALLA_ROOK
	r.sight_key = &"crew_dalla_rook"
	return r


static func _dalla_flank() -> CrewRoute:
	var r := _route("DALLA", Vector2(3500.0, 1000.0), [OVER_THE_BOW, Vector2(2900.0, 800.0)], 0.0, 16.0)
	r.flank = true
	r.speed = 220.0
	r.escort_lag_line = DALLA_FLANK_WAIT
	return r


static func _route(who: String, field: Vector2, via: Array, delay: float, cut: float) -> CrewRoute:
	var berth: Array = BERTHS[who]
	var r := CrewRoute.make(who, berth[0], berth[1], field)
	r.via = PackedVector2Array(via)
	r.start_delay = delay
	r.cut_time = cut
	if who == "OLLO":
		r.haul = OLLO_HAUL
		r.dock_time = OLLO_DOCK_TIME
	return r

const OLLO_HAUL := 3
const OLLO_DOCK_TIME := 75.0
