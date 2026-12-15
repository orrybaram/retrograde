extends RefCounted
class_name CrewDays

## Who flies where on each kind of day in the prologue: one CrewRoute per crew ship. CrewFleet
## builds the day's roster from `routes(stage)`. Author a shift here; the route frame and the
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
	"DALLA": [Vector2(280.0, -101.0), -PI / 2.0],
	"OLLO": [Vector2(420.0, -101.0), -PI / 2.0],
}
## Clear of the bridge, its mast and antennas.
const OVER_THE_BOW := Vector2(1010.0, -330.0)

## Dalla leading the pilot out on day 1: setting off, and holding for a pilot who has fallen
## behind. Her lesson over the scrap is CrewLines.LESSON.
const DALLA_ON_ME := "On me. Stay close."
## Day 1, on the way out after the flight check: the controls are in the ship's manual (Manual,
## 4.1), and how to open it (by TAB, where the chart is on it). She says nothing of its blacked-out pages.
const DALLA_MANUAL: Array[String] = [
	"Forget any of those controls, they're all in your ship's manual.",
	"Press {key:open_map|menu_tab_next} for your log, then {key:menu_tab_next} over to MANUAL.",
]
## Day 1, coming up on Rook for the first time.
const DALLA_ROOK: Array[String] = [
	"There she is. Welcome to Rook. Beautiful, isn't she?",
	"Eleven years I've been coming out. Still slow down for it. Alright, let's get to work.",
]
const DALLA_KEEP_UP := "Keep up, sprout. I'm not towing you."
## Flanking a pilot out to the TALLOW who has turned back or wandered off (OddReturn
## sends her).
const DALLA_FLANK_WAIT := "Signal's the other way. I'll sit here till you're done sightseeing."


## The roster for prologue `stage` (Progress.Stage); empty once it is over. Day 1 is Dalla's
## lesson; while the pilot is being sent to the TALLOW she goes with them; any other shift has
## her and Ollo out cutting.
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


## Day 1: Dalla leading the pilot out to learn the whole cut on debris (CrewLesson). She waits
## for them to undock, then goes out at an easy pace to the ring straight out from SRV-7.
static func _dalla_escort() -> CrewRoute:
	var r := _route("DALLA", Vector2(3300.0, -1100.0), [OVER_THE_BOW, Vector2(2900.0, -800.0)], 1.5, 30.0)
	r.speed = 150.0
	r.escort = true
	r.lesson = CrewLesson.CUT
	r.escort_start_line = DALLA_ON_ME
	r.manual_lines = DALLA_MANUAL
	r.manual_key = &"crew_dalla_manual"
	r.escort_lag_line = DALLA_KEEP_UP
	r.snap_radius = 2000.0
	r.sight_lines = DALLA_ROOK
	r.sight_key = &"crew_dalla_rook"
	return r


## Dalla going out with the pilot to the unknown signal (OddReturn sends her once they
## have put a waypoint on it): at their side, holding at the derelict's breach while they are
## aboard, and home with them after. Docked until then.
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


## Ollo brings a stack home every run: nobody says so, but the pilot sees it can be done.
## His blocks are cut for real (plain scrap only), and the deep cloud refills only at a
## new day, so he takes a long break between runs to leave the pilot most of it.
const OLLO_HAUL := 3
const OLLO_DOCK_TIME := 75.0
