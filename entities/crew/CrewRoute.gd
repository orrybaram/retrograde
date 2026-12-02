extends Resource
class_name CrewRoute

## One crew ship's day, as data: where it berths at SR-7, which scrap field it works, how it
## gets there, how long it cuts, and how many runs it makes. A CrewShip flies it (CrewDays
## authors a roster per prologue day). Nothing here is a world position: the berth is in
## SR-7's own space and the field in the route frame, so a route holds wherever the day's
## orbit has put the station.
##
## The route frame: origin at SR-7, +x pointing at the body SR-7 orbits (Rook), +y to its
## right. Rook's ring of scrap sits about 2400..3600 px from Rook's centre, so with SR-7 6000
## out, (3000, 0) is the middle of the ring on the side facing the station.
##
## A run: undock (berth -> exit, nose out), fly out through `via` to the field, hover off the
## scrap and cut for `cut_time`, fly back the same way reversed, turn at the exit and back
## into the berth, sit docked for `dock_time`. `runs` of those (0: all day).

## Who flies it: FOREMAN, DALLA, BEX, OLLO (CrewChannel.callsign_color tints the ship).
@export var callsign := ""
## The berth, in SR-7's local space: where the ship sits docked.
@export var berth := Vector2.ZERO
## The way the docked ship's nose points (radians, SR-7's space). It leaves nose first along
## this line and backs in along it.
@export var berth_facing := PI / 2.0
## How far out along `berth_facing` the exit point is, px: undocking ends there, and docking
## turns there before it backs in.
@export var exit_distance := 140.0
## The field, in the route frame (see above).
@export var field := Vector2(3000.0, 0.0)
## Points flown through between the exit and the field, in the route frame, in outbound
## order. The way home is the same, reversed.
@export var via: PackedVector2Array = PackedVector2Array()
## Snap the field to the nearest real ScrapNode within this many px of it, so the cut is
## on a piece the player can see (the piece is only looked at, never changed). 0 cuts the
## bare point.
@export var snap_radius := 900.0
## How far off the scrap the ship hovers while it cuts, px (the player's harvest reach is 60).
@export var hover_distance := 46.0
## Cruise speed in flight, px/s.
@export var speed := 190.0
## Seconds the cut runs at the field each run.
@export var cut_time := 14.0
## The cut fells the piece for real: it becomes a ScrapBlock, clamped on the crew ship's
## nose and towed to SR-7's cargo bay (CrewShip's TOWING), as the pilot does it. Off, the
## cut only looks at the piece.
@export var tows := false
## Said as the piece falls, on a towing run (empty: nothing).
@export var tow_line := ""
## Seconds docked between runs.
@export var dock_time := 10.0
## Seconds docked before the first run (staggers the crew's departures).
@export var start_delay := 0.0
## Runs to make before staying docked; 0 loops all day.
@export var runs := 0

@export_group("Escort")
## Leads the pilot out: waits docked until the pilot undocks, keeps a pace the pilot can
## follow (holds when they fall ESCORT_LAG behind), and is tracked on the HUD while it leads.
## Only the first run escorts.
@export var escort := false
## Said (RobotRadio.crew) as it sets off leading.
@export var escort_start_line := ""
## Said once it is over the scrap.
@export var escort_arrive_line := ""
## Over the scrap, before escort_arrive_line: asks the pilot to ping and waits until they do
## (empty: no lesson). `ping_done_line` is said once they have.
@export var ping_line := ""
@export var ping_done_line := ""
## Said when it pulls up to wait for a pilot who has fallen behind (at most once a lag).
@export var escort_lag_line := ""


## The show-once flag (RobotRadio.has_seen) an escort sets when it has led the pilot out: a
## reload or a later day doesn't lead them again.
func escort_key() -> StringName:
	return StringName("crew_escort_%s" % callsign.to_lower())


## A route for `who` from `berth_at` (SR-7 space) to `field_at` (route frame).
static func make(who: String, berth_at: Vector2, facing: float, field_at: Vector2) -> CrewRoute:
	var r := CrewRoute.new()
	r.callsign = who
	r.berth = berth_at
	r.berth_facing = facing
	r.field = field_at
	return r


## The route frame for a station at `station_pos` orbiting a body at `planet_pos` (world):
## origin at the station, +x toward the body.
static func frame_for(station_pos: Vector2, planet_pos: Vector2) -> Transform2D:
	var x := (planet_pos - station_pos)
	var angle := x.angle() if x.length_squared() > 0.01 else 0.0
	return Transform2D(angle, station_pos)
