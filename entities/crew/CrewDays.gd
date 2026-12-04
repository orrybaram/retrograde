extends RefCounted
class_name CrewDays

## Who flies where on each day of the prologue: one CrewRoute per crew ship. CrewFleet
## builds the day's roster from `routes(stage)`. Author a day here; the route frame and the
## berths are explained in CrewRoute.
##
## Only Dalla and Ollo fly besides the pilot. The Foreman runs the shift from SRV-7's bridge and
## Bex works the DORSAL ARM from the tower: voices on the channel, no ships.
##
## Berths are SRV-7-local spots on the crew modules' pads, noses pointing out (up): Dalla on
## the galley next to the pilot's pad on the bunks, Ollo on the med bay. Fields are in Rook's
## ring on the side facing SRV-7 (about x 2400..3600 in the route frame). SRV-7's bow points at
## Rook, so a route out to a field below the ship goes round the bow first (OVER_THE_BOW).

## Each regular's berth: [position, nose facing], SRV-7 local.
const BERTHS := {
	"DALLA": [Vector2(250.0, -101.0), -PI / 2.0],
	"OLLO": [Vector2(360.0, -101.0), -PI / 2.0],
}
## Round to the far side of Rook (6000 off, about 1200 across its middle), over the top.
const ROUND_ROOK: Array[Vector2] = [Vector2(950.0, -330.0), Vector2(4440.0, -1560.0), Vector2(6000.0, -2200.0),
	Vector2(7560.0, -1560.0)]
## Clear of the bridge, its mast and antennas.
const OVER_THE_BOW := Vector2(950.0, -330.0)

## Dalla leading the pilot out: setting off (day 1, day 2) and holding for a pilot who has
## fallen behind. Her lessons over the scrap are CrewLines.LESSON.
const DALLA_ON_ME := "On me, greenhorn. Stay close."
## Day 1, coming up on Rook for the first time.
const DALLA_ROOK: Array[String] = [
	"There she is. Welcome to Rook, greenhorn. Beautiful, isn't she?",
	"Eleven years I've been coming out. Still slow down for it. Alright, let's get to work.",
]
const DALLA_SCRAP_DAY := "On me, sprout. Today I show you how to find the good stuff."
const DALLA_ARTIFACT := "On me. This one's buried round the back of Rook, so mind the ground."
const DALLA_KEEP_UP := "Keep up, sprout. I'm not towing you."
## Day 3, flanking a pilot who has turned back or wandered off (OddReturn sends her).
const DALLA_FLANK_WAIT := "Signal's the other way, sprout. I'll sit here till you're done sightseeing."


## The roster for prologue `stage` (Progress.Stage); empty outside DAY_1..DAY_4. DAY_4 is a
## routine shift, nothing scripted: Dalla and Ollo out cutting.
static func routes(stage: int) -> Array[CrewRoute]:
	match stage:
		Progress.Stage.DAY_1:
			return [
				_dalla_escort(CrewLesson.CUT, DALLA_ON_ME),
				_route("OLLO", Vector2(2800.0, -1150.0), [Vector2(1300.0, -700.0)], 2.0, 15.0),
			]
		Progress.Stage.DAY_2:
			return [
				_dalla_day_2(),
				_route("OLLO", Vector2(3100.0, 1300.0), [OVER_THE_BOW, Vector2(1500.0, 1100.0)], 16.0, 14.0),
			]
		Progress.Stage.DAY_3:
			return [
				_dalla_flank(),
				_route("OLLO", Vector2(2750.0, -1200.0), [Vector2(1200.0, -800.0)], 1.0, 15.0),
			]
		Progress.Stage.DAY_4:
			return [
				_route("DALLA", Vector2(3000.0, -900.0), [Vector2(1300.0, -600.0)], 2.0, 16.0),
				_route("OLLO", Vector2(3100.0, 1100.0), [OVER_THE_BOW, Vector2(1500.0, 900.0)], 4.0, 14.0),
			]
	return []


## Dalla leading the pilot out to a lesson: waits for them to undock, then out at an easy
## pace to the ring straight out from SRV-7. Day 1 teaches the whole cut on debris (CrewLesson.CUT),
## day 2 pinging for good scrap (CrewLesson.SCRAP) and boosting an artifact out of the ground
## (CrewLesson.ARTIFACT).
static func _dalla_escort(lesson: StringName, start_line: String) -> CrewRoute:
	var r := _route("DALLA", Vector2(2950.0, -250.0), [OVER_THE_BOW, Vector2(1400.0, -200.0)], 1.5, 30.0)
	r.speed = 150.0
	r.escort = true
	r.lesson = lesson
	r.escort_start_line = start_line
	r.escort_lag_line = DALLA_KEEP_UP
	r.snap_radius = 2000.0
	if lesson == CrewLesson.CUT:
		r.sight_lines = DALLA_ROOK
		r.sight_key = &"crew_dalla_rook"
	if lesson == CrewLesson.SCRAP:
		r.hover_distance = 150.0
	return r


## Day 3: Dalla goes out with the pilot to the unknown signal (OddReturn sends her once they
## have put a waypoint on it): at their side, holding at the derelict's breach while they are
## aboard, and home with them after. Docked until then.
static func _dalla_flank() -> CrewRoute:
	var r := _route("DALLA", Vector2(3150.0, 900.0), [OVER_THE_BOW, Vector2(1500.0, 700.0)], 0.0, 16.0)
	r.flank = true
	r.speed = 220.0
	r.escort_lag_line = DALLA_FLANK_WAIT
	return r


## Day 2: the good scrap, and once the pilot has brought some in, the artifact buried in Rook.
static func _dalla_day_2() -> CrewRoute:
	var r := _dalla_escort(CrewLesson.SCRAP, DALLA_SCRAP_DAY)
	r.next = _dalla_escort(CrewLesson.ARTIFACT, DALLA_ARTIFACT)
	r.next.hover_distance = 190.0
	r.next.via = PackedVector2Array(ROUND_ROOK)
	r.next.speed = 260.0  # a long way round, on a short cell
	return r


static func _route(who: String, field: Vector2, via: Array, delay: float, cut: float) -> CrewRoute:
	var berth: Array = BERTHS[who]
	var r := CrewRoute.make(who, berth[0], berth[1], field)
	r.via = PackedVector2Array(via)
	r.start_delay = delay
	r.cut_time = cut
	return r
