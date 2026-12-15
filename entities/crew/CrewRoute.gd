extends Resource
class_name CrewRoute

## One crew ship's day, as data: where it berths at SRV-7, which scrap field it works, how it
## gets there, how long it cuts, and how many runs it makes. A CrewShip flies it (CrewDays
## authors a roster per prologue day). Nothing here is a world position: the berth is in
## SRV-7's own space and the field in the route frame, so a route holds wherever the day's
## orbit has put the station.
##
## The route frame: origin at SRV-7, +x pointing at the body SRV-7 orbits (Rook), +y to its
## right. Far below (PlanetDescent) SRV-7 sits 3100 px out from Rook, and the loose scrap of
## deep space lies 560..2000 px round Rook, so (3300, -1100) is in it off Rook's side.
##
## A run: undock (berth -> exit, nose out), fly out through `via` to the field, hover off the
## scrap and cut for `cut_time`, fly back the same way reversed, turn at the exit and back
## into the berth, sit docked for `dock_time`. `runs` of those (0: all day).

## Who flies it: FOREMAN, DALLA, BEX, OLLO (CrewChannel.callsign_color tints the ship).
@export var callsign := ""
## The berth, in SRV-7's local space: where the ship sits docked.
@export var berth := Vector2.ZERO
## The way the docked ship's nose points (radians, SRV-7's space). It leaves nose first along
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
## Seconds docked between runs.
@export var dock_time := 10.0
## Seconds docked before the first run (staggers the crew's departures).
@export var start_delay := 0.0
## Runs to make before staying docked; 0 loops all day.
@export var runs := 0
## Blocks to bring home each run: cut for real, stacked on the nose (Ship.stack, as the
## pilot can) and towed to SRV-7's cargo bay, paying the pilot nothing. 0: the cut is only
## for show and the ship flies straight back to its berth.
@export var haul := 0

@export_group("Escort")
## Leads the pilot out: waits docked until the pilot undocks, keeps a pace the pilot can
## follow (holds when they fall ESCORT_LAG behind), and is tracked on the HUD while it leads.
## Only the first run escorts.
@export var escort := false
## Said (RobotRadio.crew) as it sets off leading.
@export var escort_start_line := ""
## Said one after the other straight after it, on the way out. Once a save: `manual_key` is the
## show-once flag (RobotRadio.has_seen).
@export var manual_lines: Array[String] = []
@export var manual_key: StringName = &""
## Said once it is over the scrap.
@export var escort_arrive_line := ""
## Said one after the other as it nears the field, the lesson waiting until they are through.
## Once a save: `sight_key` is the show-once flag (RobotRadio.has_seen).
@export var sight_lines: Array[String] = []
@export var sight_key: StringName = &""
## What it teaches over the scrap (CrewLesson.CUT; empty: nothing, it cuts).
@export var lesson: StringName = &""
## Said when it pulls up to wait for a pilot who has fallen behind (at most once a lag).
@export var escort_lag_line := ""
## Flies at the pilot's side instead of cutting (out to the TALLOW, OddReturn): it stays docked until the
## day's script sends it (CrewShip.flank_to, hold_at, go_home).
@export var flank := false


## The show-once flag (RobotRadio.has_seen) an escort sets when it is done: a lesson once the
## pilot has delivered what it teaches, any other once it has led the pilot out.
func escort_key() -> StringName:
	var key := "crew_escort_%s" % callsign.to_lower()
	return StringName(key if lesson == &"" or lesson == &"cut" else "%s_%s" % [key, lesson])


## A route for `who` from `berth_at` (SRV-7 space) to `field_at` (route frame).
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
