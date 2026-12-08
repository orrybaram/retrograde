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
## the galley next to the pilot's pad on the bunks, Ollo on the med bay. Fields are in the
## loose scrap of deep space round Rook (its DeepScrap cloud, 560..2000 px from Rook, which is
## 3100 px out along +x), off either side of it: Rook's own ring is orbital scrap, down in its
## orbit (PlanetDescent). SRV-7's bow points at Rook, so a route out to a field below the ship
## goes round the bow first (OVER_THE_BOW).

## Each regular's berth: [position, nose facing], SRV-7 local.
const BERTHS := {
	"DALLA": [Vector2(250.0, -101.0), -PI / 2.0],
	"OLLO": [Vector2(360.0, -101.0), -PI / 2.0],
}
## Clear of the bridge, its mast and antennas.
const OVER_THE_BOW := Vector2(950.0, -330.0)
## Day 1's way out passes Rook's side close enough to cross its field far below (Sightings: its
## outer ring is about 380 px on screen, and at half parallax the ship closes on it at half
## speed), so the pilot gets Rook's reveal and Dalla's welcome on the way to the first scrap.
const BY_ROOK := Vector2(2700.0, -380.0)

## Dalla leading the pilot out: setting off (day 1, day 2) and holding for a pilot who has
## fallen behind. Her lessons over the scrap are CrewLines.LESSON.
const DALLA_ON_ME := "On me. Stay close."
## Day 1, coming up on Rook for the first time.
const DALLA_ROOK: Array[String] = [
	"There she is. Welcome to Rook. Beautiful, isn't she?",
	"Eleven years I've been coming out. Still slow down for it. Alright, let's get to work.",
]
const DALLA_SCRAP_DAY := "On me. Today I show you how to find the good stuff."
const DALLA_KEEP_UP := "Keep up, sprout. I'm not towing you."
## Day 3, flanking a pilot who has turned back or wandered off (OddReturn sends her).
const DALLA_FLANK_WAIT := "Signal's the other way. I'll sit here till you're done sightseeing."


## The roster for prologue `stage` (Progress.Stage); empty outside DAY_1..DAY_4. DAY_4 is a
## routine shift, nothing scripted: Dalla and Ollo out cutting.
static func routes(stage: int) -> Array[CrewRoute]:
	match stage:
		Progress.Stage.DAY_1:
			return [
				_dalla_escort(CrewLesson.CUT, DALLA_ON_ME),
				_route("OLLO", Vector2(3700.0, -1200.0), [Vector2(2900.0, -850.0)], 2.0, 15.0),
			]
		Progress.Stage.DAY_2:
			return [
				_dalla_day_2(),
				_route("OLLO", Vector2(3700.0, 1200.0), [OVER_THE_BOW, Vector2(3000.0, 900.0)], 16.0, 14.0),
			]
		Progress.Stage.DAY_3:
			return [
				_dalla_flank(),
				_route("OLLO", Vector2(3600.0, -1250.0), [Vector2(2900.0, -900.0)], 1.0, 15.0),
			]
		Progress.Stage.DAY_4:
			return [
				_route("DALLA", Vector2(3400.0, -1100.0), [Vector2(2900.0, -800.0)], 2.0, 16.0),
				_route("OLLO", Vector2(3700.0, 1100.0), [OVER_THE_BOW, Vector2(3000.0, 850.0)], 4.0, 14.0),
			]
	return []


## Dalla leading the pilot out to a lesson: waits for them to undock, then out at an easy
## pace to the ring straight out from SRV-7. Day 1 teaches the whole cut on debris (CrewLesson.CUT),
## day 2 pinging for good scrap (CrewLesson.SCRAP).
static func _dalla_escort(lesson: StringName, start_line: String) -> CrewRoute:
	var r := _route("DALLA", Vector2(3300.0, -1100.0), [OVER_THE_BOW, Vector2(2900.0, -800.0)], 1.5, 30.0)
	r.speed = 150.0
	r.escort = true
	r.lesson = lesson
	r.escort_start_line = start_line
	r.escort_lag_line = DALLA_KEEP_UP
	r.snap_radius = 2000.0
	if lesson == CrewLesson.CUT:
		r.via = PackedVector2Array([OVER_THE_BOW, BY_ROOK])
		r.sight_lines = DALLA_ROOK
		r.sight_key = &"crew_dalla_rook"
	if lesson == CrewLesson.SCRAP:
		r.hover_distance = 150.0
	return r


## Day 3: Dalla goes out with the pilot to the unknown signal (OddReturn sends her once they
## have put a waypoint on it): at their side, holding at the derelict's breach while they are
## aboard, and home with them after. Docked until then.
static func _dalla_flank() -> CrewRoute:
	var r := _route("DALLA", Vector2(3500.0, 1000.0), [OVER_THE_BOW, Vector2(2900.0, 800.0)], 0.0, 16.0)
	r.flank = true
	r.speed = 220.0
	r.escort_lag_line = DALLA_FLANK_WAIT
	return r


## Day 2: the good scrap. Once the pilot has brought some in she flies her own runs out of
## the same field like any shift (out, cut, home, dock). The artifact buried round Rook's far
## side (BuriedArtifact) is the pilot's to find: nobody leads them to it.
static func _dalla_day_2() -> CrewRoute:
	return _dalla_escort(CrewLesson.SCRAP, DALLA_SCRAP_DAY)


static func _route(who: String, field: Vector2, via: Array, delay: float, cut: float) -> CrewRoute:
	var berth: Array = BERTHS[who]
	var r := CrewRoute.make(who, berth[0], berth[1], field)
	r.via = PackedVector2Array(via)
	r.start_delay = delay
	r.cut_time = cut
	return r
