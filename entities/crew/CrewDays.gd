extends RefCounted
class_name CrewDays

## Who flies where on each day of the prologue: one CrewRoute per crew ship. CrewFleet
## builds the day's roster from `routes(stage)`. Author a day here; the route frame and the
## berths are explained in CrewRoute.
##
## Berths are SR-7-local spots hung under the station, noses pointing out (down): Dalla
## and Bex under the dock arm's boom beside the pilot's berth at its head, the Foreman and
## Ollo under the lower beam. Fields are in Rook's ring on the side facing SR-7 (about x
## 2400..3600 in the route frame).

## Each regular's berth: [position, nose facing], SR-7 local.
const BERTHS := {
	"DALLA": [Vector2(300.0, 123.0), PI / 2.0],
	"BEX": [Vector2(236.0, 123.0), PI / 2.0],
	"FOREMAN": [Vector2(-95.0, 236.0), PI / 2.0],
	"OLLO": [Vector2(-160.0, 236.0), PI / 2.0],
}

## Dalla's day-1 lines: setting off with the pilot, teaching them to ping,
## over the scrap, and holding for a pilot who has fallen behind.
const DALLA_ON_ME := "On me, greenhorn. Stay close."
const DALLA_PING := "Hold up, greenhorn. Ping first. A ping shows you what's worth cutting. Tap {key:action}."
const DALLA_PINGED := "There you go. Lit scrap's the good stuff."
const DALLA_HERE := "This one's mine, next one's yours. Get close, hold {key:action}, let go in the band."
const DALLA_KEEP_UP := "Keep up, sprout. I'm not towing you."
const DALLA_TOWING := "That's a block. Hold {key:action} at the lug to clamp yours, then tow it to the bay."


## The roster for prologue `stage` (Progress.Stage); empty outside DAY_1..DAY_3.
static func routes(stage: int) -> Array[CrewRoute]:
	match stage:
		Progress.Stage.DAY_1:
			return [
				_dalla_escort(),
				_route("FOREMAN", Vector2(3350.0, 250.0), [Vector2(1400.0, 500.0)], 6.0, 18.0),
				_route("BEX", Vector2(3050.0, 1000.0), [Vector2(1200.0, 900.0)], 14.0, 12.0),
				_route("OLLO", Vector2(2800.0, -1150.0), [Vector2(1300.0, -700.0)], 2.0, 15.0),
			]
		Progress.Stage.DAY_2:
			return [
				_route("DALLA", Vector2(3000.0, -350.0), [Vector2(1500.0, -150.0)], 4.0, 16.0),
				_route("FOREMAN", Vector2(3200.0, 700.0), [Vector2(1400.0, 600.0)], 10.0, 18.0),
				_route("BEX", Vector2(2700.0, -1300.0), [Vector2(1200.0, -800.0)], 1.0, 12.0),
				_route("OLLO", Vector2(3100.0, 1300.0), [Vector2(1500.0, 1100.0)], 16.0, 14.0),
			]
		Progress.Stage.DAY_3:
			return [
				_route("DALLA", Vector2(3150.0, 900.0), [Vector2(1500.0, 700.0)], 3.0, 16.0),
				_route("FOREMAN", Vector2(3000.0, -200.0), [Vector2(1400.0, 0.0)], 12.0, 18.0),
				_route("BEX", Vector2(3300.0, 300.0), [Vector2(1300.0, 450.0)], 7.0, 12.0),
				_route("OLLO", Vector2(2750.0, -1200.0), [Vector2(1200.0, -800.0)], 1.0, 15.0),
			]
	return []


## Dalla on day 1: waits for the pilot to undock, leads them out at an easy pace to the ring
## straight out from SR-7, and cuts there.
static func _dalla_escort() -> CrewRoute:
	var r := _route("DALLA", Vector2(2950.0, -250.0), [Vector2(1300.0, -100.0)], 1.5, 30.0)
	r.speed = 150.0
	r.escort = true
	r.escort_start_line = DALLA_ON_ME
	r.escort_arrive_line = DALLA_HERE
	r.escort_lag_line = DALLA_KEEP_UP
	r.ping_line = DALLA_PING
	r.ping_done_line = DALLA_PINGED
	r.snap_radius = 2000.0
	r.tows = true
	r.tow_line = DALLA_TOWING
	return r


static func _route(who: String, field: Vector2, via: Array, delay: float, cut: float) -> CrewRoute:
	var berth: Array = BERTHS[who]
	var r := CrewRoute.make(who, berth[0], berth[1], field)
	r.via = PackedVector2Array(via)
	r.start_delay = delay
	r.cut_time = cut
	return r
