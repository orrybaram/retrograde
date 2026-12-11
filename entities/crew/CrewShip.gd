extends Node2D
class_name CrewShip

## One of SRV-7's crew out on shift: a scripted ghost flying its CrewRoute. It undocks from
## its berth, flies out to a scrap field, pings, hovers off a piece and cuts it, flies home
## and backs into its berth, and goes again after a spell docked.
##
## A ghost, not a ship: a plain Node2D moved along a curve, with no body, no area and no
## collision, so the pilot flies straight through it; no ship physics, no fuel, no cell. Its
## cut only looks at a ScrapNode (the piece's position, and whether it is still there): it
## never changes the piece, takes part in no harvest rule and drops nothing. A lesson is the
## exception: it breaks its own piece for real and tows the block home, paying nothing, and
## once the first one is learned that ship goes on doing so by itself (on_own).
##
## It looks like the pilot's own ship at work: the same thruster and side-thruster particles
## (entities/Ship/fx), the same fragments arcing off the piece into the hull while it cuts
## (SparkleParticles.spawn_arc), and every so often the same Sweep ring (a SonarPulse that
## nothing hears: `heard` off, so it finds no scrap and wakes no puzzle). Its own timing (the
## pings, the hover's bob, the running light) rolls on its own RandomNumberGenerator, never
## RNG.rng.
##
## A Sweep of the pilot's reaching it gets a word back on the crew channel (on_swept,
## CrewLines.PINGED), at most one reply per PING_REPLY_GAP from the whole crew.
##
## An escort route (CrewRoute.escort) leads the pilot out on its first run: it waits docked
## until the pilot undocks, says its line, is tracked on the HUD, holds whenever the pilot
## falls ESCORT_LAG behind and goes on once they are within ESCORT_RESUME. Over the scrap it
## gives its lesson (CrewRoute.lesson, CrewLesson), showing each step and waiting for the
## pilot to do the same; with no lesson it says its arrival line, lights the piece next to
## its own for the pilot and hands the tracker over to it. Done once a save (RobotRadio's
## show-once flag, CrewRoute.escort_key): a lesson only once the pilot has delivered what it
## teaches. Nobody else is on the channel from setting off until the lesson is over
## (lesson_running).
##
## With another lesson to give the same day (CrewRoute.next) it doesn't dock in between: it
## follows the pilot home with their block (FOLLOWING) and leads on from there.
##
## A flank route (CrewRoute.flank, day 3's Dalla) does none of that by itself: it stays docked
## until the day's script (OddReturn) sends it. flank_to(goal) flies at the pilot's side
## (flank_point), the pilot leading, holding back while they fall behind; hold_at(point,
## facing) holds station there (outside a derelict's breach); go_home() flies back to the
## berth. With `shift` set (day 3 before the signal is up) it flies ordinary runs instead,
## like any route, until the script clears it.
##
## Commands for the day's script: recall() (home and stay docked: roll call), release()
## (back to the loop), send_away(point) (fly off and be gone).
##
## CrewFleet builds these; nothing here names it (no class cycle).

signal phase_changed(phase: Phase)
## Backed into the berth at the end of a run (or a recall).
signal docked_home
## Over the scrap: the beam is about to start.
signal reached_field
## The escort is over: the pilot was led to the field.
signal escort_done
## send_away() reached its point; the ship frees itself right after.
signal gone_away

enum Phase { DOCKED, LEAVING, OUTBOUND, CUTTING, INBOUND, TURNING, BERTHING, AWAY, TOWING, UNLOADING, TEACHING, STANDING_OFF, FOLLOWING,
	FLANKING, HOLDING }

## The escort holds when the pilot is this far off (px)...
const ESCORT_LAG := 650.0
## ...and goes on once they are back within this.
const ESCORT_RESUME := 380.0
## Seconds between two "keep up" lines.
const ESCORT_LAG_LINE_GAP := 20.0
## The HUD tracker's arrival radius on an escort (px).
const ESCORT_TRACK_RADIUS := 140.0
## How far from its own piece the escort looks for the pilot's (px). Rook's ring holds a
## dozen-odd pieces of scrap, over a thousand px apart on average.
const ESCORT_NEIGHBOUR_REACH := 2200.0
## What the tracker calls the pilot's piece once the escort has lit it.
const NEIGHBOUR_LABEL := "SCRAP"
const DEBRIS_LABEL := "DEBRIS"
## The channel stays hers this long after a lesson's last words (s).
const LESSON_TAIL := 10.0
## The sight lines start this far short of the field (px), and hold the lesson no longer
## than SIGHTS_MAX after arriving (s).
const SIGHT_RANGE := 700.0
const SIGHTS_MAX := 60.0
## The reveal of the body they work at holds for this many of the sight lines, and no longer
## than this (s).
const SIGHTS_IN_VIEW := 1
const SIGHT_LINGER := 18.0
## How far off a piece she works once a lesson is over (CrewRoute.hover_distance).
const CUT_HOVER := 46.0
## How much faster a ship flies home when called in (recall).
const RECALL_HASTE := 3.0
## The pilot's piece is this far from hers (px), moved there unless the pilot is within
## LESSON_UNSEEN of where it was or will be.
const LESSON_GAP := 170.0
const LESSON_UNSEEN := 1300.0
## Any other loose piece this near the pair (px) is moved out to this far, on the same
## unseen terms: the first cut has just the two pieces, hers and the pilot's.
const LESSON_CLEAR := 650.0
## Following the pilot home between two lessons: how far off she keeps (px), her top speed
## (px/s, well over the pilot's cruise) and acceleration (px/s²).
const FOLLOW_GAP := 160.0
const FOLLOW_SPEED := 700.0
const FOLLOW_ACCEL := 320.0
## Flanking (flank_to): how far off the pilot's side it flies (px), and how much further from
## the goal than itself the pilot may drop before it holds back for them.
const FLANK_SIDE := 140.0
const FLANK_SLACK := 60.0
## Flying a wing, not bolted to one: how far her spot wanders off flank_point across the
## pilot's line (px) and along it (px, kept under FLANK_SLACK so a drift ahead never reads
## as falling behind), and how fast she takes up a change in the pilot's pace (1/s): a turn
## or a burn leaves her lagging a beat before she closes up.
const FLANK_WANDER_SIDE := 45.0
const FLANK_WANDER_AHEAD := 50.0
const FLANK_PACE_EASE := 1.1
## Holding station (hold_at): within this of the spot it stops and turns to face.
const HOLD_SETTLE := 6.0
## The beat between the pilot undocking and the escort moving off (s): short, so she is
## off the pad as they clear theirs, even with the morning's talk still going.
const ESCORT_BEAT := 0.3

## Speed in and out of the berth (px/s), and acceleration in flight (px/s²).
const BERTH_SPEED := 42.0
const ACCEL := 90.0
## Never slower than this while a leg has length left (px/s), so every leg ends.
const MIN_SPEED := 10.0
## How fast the nose comes round to the way it is going (1/s), and the turn at the exit.
const TURN_RATE := 3.5
const TURN_DONE := 0.04
## The hover's bob while cutting: amplitude (px) and rate (rad/s).
const BOB := 2.5
const BOB_RATE := 1.7
## How far a piece may drift off its hover before the ship goes after it, and how near the
## piece (past its hover distance) it has to be to cut (px).
const DRIFT_SLACK := 8.0
const CUT_SLACK := 40.0
## How fast the hover closes on its point (1/s).
const HOVER_PULL := 2.5
## Towing home from a lesson, in SRV-7's own frame: where the tow comes in over the
## station, where it hovers above the cargo bay (nose down, its block on the bay's catch
## point), and the way over the station to its exit after.
const BAY_APPROACH := Vector2(-250.0, -600.0)
const BAY_LEAVE: Array[Vector2] = [Vector2(-250.0, -560.0), Vector2(60.0, -430.0)]
## Towing cruise, as a share of the route's speed: a load on the nose.
const TOW_PACE := 0.7
## The meter's size while it breaks a piece (HarvestMeter's, at the ship's scale).
const METER := Vector2(100.0, 7.0)
## Seconds the ship holds over the bay after letting go, while the beam takes the block.
const UNLOAD_HOLD := 1.0
## How far past its route's snap_radius a ship looks for scrap when the field has none
## workable, as multiples of it, nearest first.
const SNAP_WIDEN: Array[float] = [1.0, 2.0, 4.0]
## Seconds between fragments off the cut (the pilot's run 0.12 to 0.35 as the piece wears).
const ARC_GAP := Vector2(0.14, 0.3)
## Seconds between the pings it sends while out (rolled each time), and how strong a ring.
const PING_GAP := Vector2(14.0, 32.0)
const PING_STRENGTH := 1.0
## The side thrusters fire while the nose comes round faster than this (rad/s).
const SIDE_THRUST_TURN := 0.35
## The main jet fires only while the speed changes faster than this (px/s²), and keeps
## burning THRUST_LINGER seconds after, so a ship at cruise or at rest coasts dark.
const THRUST_CHANGE := 12.0
const THRUST_LINGER := 0.15
## The fewest seconds between two crew replies to the pilot's pings (any ship).
const PING_REPLY_GAP := 12.0
const THRUSTER_MATERIAL := preload("res://entities/Ship/fx/ThrusterMaterial.tres")
const SIDE_THRUSTER_MATERIAL := preload("res://entities/Ship/fx/SideThrusterMaterial.tres")

## The exhaust: a short puff, its strength following the speed up to FULL_EXHAUST_SPEED (px/s)
## where it is the pilot's own jet.
const EXHAUST_AMOUNT := 24
const EXHAUST_LIFE := 0.6
const FULL_EXHAUST_SPEED := 400.0

## The hull (the pilot's own outline, a touch bigger), its shaded flank and a livery stripe:
## a fellow scrapper's ship, told apart by the crew member's colour (CrewChannel).
const HULL_SCALE := 1.1
const HULL := [Vector2(7.68, 5.0), Vector2(3.84, 7.0), Vector2(-9.6, 8.0), Vector2(-9.6, -8.0), Vector2(3.84, -7.0), Vector2(7.68, -5.0), Vector2(11.52, 0.0)]
const FLANK := [Vector2(-9.6, -1.0), Vector2(-11.06, 0.0), Vector2(-11.06, -8.0), Vector2(-9.6, -7.0), Vector2(3.69, -6.0), Vector2(7.37, -4.0), Vector2(3.69, -2.0)]
const STRIPE := [Vector2(-9.0, 2.0), Vector2(3.0, 2.0), Vector2(6.0, 3.6), Vector2(3.0, 5.2), Vector2(-9.0, 5.2)]
const NOSE := Vector2(11.52, 0.0)
const TAIL := Vector2(-10.5, 0.0)

var route: CrewRoute
## The player's ship, for the escort's pace (any Node2D; `docked_port()` read if it has one).
var pilot: Node2D
## Where the ship docks and where it turns in, world; the route frame (CrewRoute).
var berth_position := Vector2.ZERO
var berth_rotation := 0.0
var exit_position := Vector2.ZERO
var frame := Transform2D.IDENTITY

var phase := Phase.DOCKED
var runs_done := 0
## Kept home (recall) until release().
var recalled := false
## Escorting on this run.
var escorting := false
## The escort is holding for the pilot.
var lagging := false

var _wait := 0.0
var _cut_left := 0.0
var _curve: Curve2D
var _travelled := 0.0
var _speed := 0.0
var _velocity := Vector2.ZERO
var _target_node: Node2D = null
var _target_point := Vector2.ZERO
var _hover_point := Vector2.ZERO
var _neighbour: Node2D = null
## The pair an escort holds for itself before it sets out (see reserved_pair).
var _reserved: Array = []
var _escort_pending := false
## The block on the nose, on a towing run (out of the freight group: the pilot can't clamp
## it, and it isn't saved).
var _tow: ScrapBlock = null
var _unload_left := 0.0
## What it is teaching, or null.
var lesson: CrewLesson = null
var _hit_in := 0.0
## The beam on a piece it is really breaking (_work), null between hits, and where it lets go.
var _timing: HarvestTiming = null
var _strike_at := 0.0
var _meter: Node2D
## Where the broken block lies, and how far (0-1) it has come onto the nose.
var _tow_from := Transform2D.IDENTITY
var _clamped := 1.0
## A hauling run's blocks stacked in front of `_tow` (CrewRoute.haul), the front last; where
## each lay when it was cut, and how far the newest has come on.
var _haul: Array[ScrapBlock] = []
var _haul_from: Array[Transform2D] = []
var _haul_clamped := 1.0
## Its last words of the lesson still want a quiet channel (s).
var _lesson_tail := 0.0
## Over the field with its sight lines (CrewRoute.sight_lines) still being said: the lesson
## starts once the channel is quiet, or after this long (s). 0: nothing to wait for.
var _sights_left := 0.0
var _saying_sights := false
var _let_go := false
var _unloaded := false
var _since_lag_line := INF
## Out with the escort's start line still to say: it waits for the morning's talk.
var _start_line_owed := false
var _clock := 0.0
var _color := Colors.CREAM_SOFT
var _minimap_target: MinimapTarget = null
## A flank route flying ordinary runs (out, cut, home, dock) until the day's script needs it
## (OddReturn: day 3 before the signal is up). Cleared, it finishes the run it is on and
## waits docked.
var shift := false
## Where flank_to is taking the pilot (a derelict, SRV-7), or null.
var flank_goal: Node2D = null
## Holding back for a pilot who fell behind on a flank.
var flank_waiting := false
var _hold_point := Vector2.ZERO
var _hold_facing := 0.0
## Where the pilot was last frame on a flank (NAN: not yet), for keeping pace with them.
var _pilot_was := Vector2(NAN, NAN)
## The pilot's pace as she has taken it up (eased, FLANK_PACE_EASE).
var _pace_kept := Vector2.ZERO
## The wander's own clock and phases on this flank (flank_wander).
var _wander_t := 0.0
var _wander_phase := Vector4.ZERO

## Effects only (pings, bob): never RNG.rng.
var _fx := RandomNumberGenerator.new()
var _thruster: GPUParticles2D
var _side_thruster: GPUParticles2D
## Where the cut's fragments start from: top level, kept on the piece.
var _arc_root: Node2D
var _arc_in := 0.0
var _sonar: SonarPulse
var _ping_in := 0.0
var _last_rotation := 0.0
var _last_speed := 0.0
## Seconds the main jet keeps burning, and which way it pushes (1 forward, -1 back, ship frame).
var _burn_left := 0.0
var _burn_push := 1.0
var _pings_answered := 0
## When the crew last answered a ping (msec): one reply per PING_REPLY_GAP from them all.
static var _last_reply_msec := -1


## A crew ship for `r`, docked at `berth_world` (nose along `facing_world`), working fields
## in route frame `route_frame`.
static func make(r: CrewRoute, berth_world: Vector2, facing_world: float, route_frame: Transform2D) -> CrewShip:
	var s := CrewShip.new()
	s.route = r
	s.name = "Crew_%s" % r.callsign
	s.berth_position = berth_world
	s.berth_rotation = facing_world
	s.exit_position = berth_world + Vector2.from_angle(facing_world) * r.exit_distance
	s.frame = route_frame
	return s


func _init() -> void:
	add_to_group(&"crew_ships")
	# Over the scrap it cuts (its beam ends on the piece) and SRV-7's art, under the pilot (2)
	z_index = 1


func _ready() -> void:
	_fx.seed = hash(route.callsign if route else "crew")
	_clock = _fx.randf() * TAU
	_color = CrewChannel.callsign_color(route.callsign) if route else Colors.CREAM_SOFT
	global_position = berth_position
	rotation = berth_rotation
	_take_next()
	_wait = route.start_delay if route else 0.0
	_escort_pending = route != null and route.escort and not RobotRadio.has_seen(route.escort_key())
	_last_rotation = rotation
	_ping_in = _fx.randf_range(PING_GAP.x, PING_GAP.y)
	_build_fx()
	add_to_group(&"sonar_listeners")
	EventBus.scrap_delivered.connect(_on_delivered)
	EventBus.progress_marked.connect(_on_marked)
	_register_minimap.call_deferred()


## The pilot's own engine and Sweep, fitted to this hull.
func _build_fx() -> void:
	_thruster = GPUParticles2D.new()
	_thruster.name = "ThrusterParticles"
	_thruster.position = TAIL * HULL_SCALE + Vector2(-3.0, 0.0)
	_thruster.amount = EXHAUST_AMOUNT
	_thruster.lifetime = EXHAUST_LIFE
	_thruster.emitting = false
	_thruster.process_material = THRUSTER_MATERIAL.duplicate()
	_thruster.show_behind_parent = true
	add_child(_thruster)
	_side_thruster = GPUParticles2D.new()
	_side_thruster.name = "SideThrusterParticles"
	_side_thruster.amount = 5
	_side_thruster.lifetime = EXHAUST_LIFE
	_side_thruster.emitting = false
	_side_thruster.process_material = SIDE_THRUSTER_MATERIAL.duplicate()
	var side_jet := _side_thruster.process_material as ParticleProcessMaterial
	side_jet.initial_velocity_min = 12.0
	side_jet.initial_velocity_max = 30.0
	side_jet.scale_min = 1.5
	side_jet.scale_max = 3.0
	_side_thruster.show_behind_parent = true
	add_child(_side_thruster)
	# Off screen Godot stops the particles where they are, and shows those same ones, left
	# far behind, when the ship comes back: start clean
	var seen := VisibleOnScreenNotifier2D.new()
	seen.rect = Rect2(-100.0, -100.0, 200.0, 200.0)
	seen.screen_entered.connect(_clear_exhaust)
	add_child(seen)
	_arc_root = Node2D.new()
	_arc_root.name = "CutArcs"
	_arc_root.top_level = true
	add_child(_arc_root)
	_meter = Node2D.new()
	_meter.name = "CutMeter"
	_meter.top_level = true
	_meter.z_index = 2
	_meter.visible = false
	_meter.draw.connect(_draw_meter)
	add_child(_meter)
	_sonar = SonarPulse.new()
	_sonar.name = "SonarPulse"
	_sonar.sweep = false
	_sonar.heard = false
	add_child(_sonar)


func _clear_exhaust() -> void:
	for p: GPUParticles2D in [_thruster, _side_thruster]:
		p.restart()
		p.emitting = false


func _exit_tree() -> void:
	if lesson:
		lesson.stop()
	_drop_tow()
	_untrack()
	var minimap := Minimap.get_instance(get_tree()) if is_inside_tree() else null
	if minimap and _minimap_target:
		minimap.unregister_target(_minimap_target)
	_minimap_target = null


func _register_minimap() -> void:
	if not is_inside_tree():
		return
	var minimap := Minimap.get_instance(get_tree())
	if minimap:
		_minimap_target = CrewShipMinimapTarget.new(self)
		minimap.register_target(_minimap_target)


func _process(delta: float) -> void:
	advance(delta)
	# The pilot's own sounds, heard from the ship (hold_at fades them with distance): the
	# beam while it cuts, rising with the sweep as the pilot's does, the main thruster while it
	# burns and the side jets while the nose swings.
	if is_cutting():
		Sfx.hold_at(&"beam", self, _timing.progress if _timing else 0.5)
	if _thruster and _thruster.emitting:
		Sfx.hold_at(&"thrust", self, 1.0)
	if _side_thruster and _side_thruster.emitting:
		Sfx.hold_at(&"jets", self)


## One step of the ship's day (`delta` seconds). _process runs it; tests step it by hand.
func advance(delta: float) -> void:
	if route == null or delta <= 0.0:
		return
	if recalled:
		delta *= RECALL_HASTE  # the pilot is in the berth waiting on them
	_clock += delta
	_since_lag_line += delta
	_lesson_tail = maxf(_lesson_tail - delta, 0.0)
	if _start_line_owed and _morning_said():
		_start_line_owed = false
		if escorting:
			RobotRadio.crew(route.callsign, route.escort_start_line)
	if lesson and lesson.is_running():
		lesson.tick(delta)
	match phase:
		Phase.DOCKED:
			_docked(delta)
		Phase.LEAVING:
			rotation = berth_rotation
			if _fly(delta, BERTH_SPEED, false):
				_set_out()
		Phase.OUTBOUND:
			_say_sights()
			if _fly(delta, _outbound_cruise(), true):
				_arrive()
		Phase.CUTTING:
			_cutting(delta)
		Phase.INBOUND:
			if _fly(delta, route.speed, true):
				_set_phase(Phase.TURNING)
		Phase.TURNING:
			_velocity = Vector2.ZERO
			rotation = lerp_angle(rotation, berth_rotation, 1.0 - exp(-TURN_RATE * 1.4 * delta))
			if absf(angle_difference(rotation, berth_rotation)) < TURN_DONE:
				rotation = berth_rotation
				_leg([exit_position, berth_position])
				_set_phase(Phase.BERTHING)
		Phase.BERTHING:
			rotation = berth_rotation
			if _fly(delta, BERTH_SPEED, false):
				_dock()
		Phase.AWAY:
			if _fly(delta, route.speed * 1.3, true):
				gone_away.emit()
				queue_free()
		Phase.TOWING:
			if _fly(delta, _tow_cruise(delta), true):
				if _tow == null:
					_stand_by_bay()
					return
				_unload_left = UNLOAD_HOLD
				_let_go = false
				if lesson and lesson.is_running():
					lesson.go(CrewLesson.Step.DROP)
				_set_phase(Phase.UNLOADING)
		Phase.UNLOADING:
			_unloading(delta)
		Phase.TEACHING:
			_teaching(delta)
		Phase.FOLLOWING:
			_following(delta)
		Phase.FLANKING:
			_flanking(delta)
		Phase.HOLDING:
			_holding(delta)
		Phase.STANDING_OFF:
			if _fly(delta, route.speed * 0.6, true):
				if lesson and lesson.is_running():
					lesson.go(CrewLesson.Step.DROP_WAIT)
					_set_phase(Phase.TEACHING)
				else:
					_leave_bay()
	_carry_tow()
	_tick_fx(delta)
	queue_redraw()


# --- Phases -----------------------------------------------------------------------------

func _docked(delta: float) -> void:
	global_position = berth_position
	rotation = berth_rotation
	_velocity = Vector2.ZERO
	_speed = 0.0
	if recalled:
		return
	if _take_next():
		_escort_pending = true
		_wait = ESCORT_BEAT
	if route.next and lesson and not RobotRadio.has_seen(route.escort_key()):
		return  # shown: in the berth until the pilot has brought theirs in
	if _escort_pending:
		if not _pilot_off_berth():
			_wait = maxf(_wait, ESCORT_BEAT)
			return
		_wait -= delta
		if _wait <= 0.0:
			_escort_pending = false
			escorting = true
			_start_escort()
			_undock()
		return
	if route.flank and not shift:
		return  # out only when the day's script sends it (flank_to)
	if route.runs > 0 and runs_done >= route.runs:
		return
	_wait -= delta
	if _wait <= 0.0:
		_undock()


## This route's lesson is learned and there is another to give.
func _next_owed() -> bool:
	return route != null and route.next != null and RobotRadio.has_seen(route.escort_key())


## On to the next route once this one's lesson is learned. Whether there was one.
func _take_next() -> bool:
	if not _next_owed():
		return false
	route = route.next
	lesson = null
	_target_node = null
	_neighbour = null
	_reserved = []
	return true


func _undock() -> void:
	_leg([berth_position, exit_position])
	_set_phase(Phase.LEAVING)


## Out of the berth: pick the scrap, and fly out to hover off it.
func _set_out() -> void:
	if recalled:
		_leg([exit_position, berth_position])
		_set_phase(Phase.BERTHING)
		return
	if _next_owed():
		_set_phase(Phase.FOLLOWING)
		return
	if route.flank and not shift:
		if flank_goal and is_instance_valid(flank_goal):
			_set_phase(Phase.FLANKING)
		else:
			_leg([exit_position, berth_position])
			_set_phase(Phase.BERTHING)
		return
	_fly_out(exit_position, Vector2.from_angle(berth_rotation))


## From `start`, heading `lead`, out to the scrap it picks.
func _fly_out(start: Vector2, lead: Vector2) -> void:
	_pick_target()
	var points: Array = [start]
	for p in route.via:
		points.append(frame * p)
	var from: Vector2 = points[-1]
	var target := target_position()
	var toward := (target - from).normalized() if from.distance_to(target) > 1.0 else Vector2.RIGHT
	_hover_point = target - toward * _hover_off()
	if escorting and route.lesson == CrewLesson.CUT:
		var spot := target + toward.orthogonal() * LESSON_GAP
		_draw_up_neighbour(spot)
		_clear_round((target + spot) / 2.0)
	points.append(_hover_point)
	_leg(points, lead)
	_set_phase(Phase.OUTBOUND)


## At the pilot's side between lessons: home with their block, and, once it is in and they are
## free to go, straight off to the next lesson from there.
func _following(delta: float) -> void:
	if pilot == null or not is_instance_valid(pilot):
		_head_home()
		return
	var gap := pilot.global_position - global_position
	var ahead := gap.length() - FOLLOW_GAP
	var want := gap.normalized() * clampf(ahead * 1.2, 0.0, FOLLOW_SPEED)
	_velocity = _velocity.move_toward(want, FOLLOW_ACCEL * delta)
	global_position += _velocity * delta
	_speed = _velocity.length()
	var way := _velocity if _speed > MIN_SPEED else gap
	rotation = lerp_angle(rotation, way.angle(), 1.0 - exp(-TURN_RATE * delta))
	if not _next_owed() or gap.length() > ESCORT_LAG or not _pilot_undocked():
		_wait = ESCORT_BEAT
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_take_next()
	if not route.escort or RobotRadio.has_seen(route.escort_key()):
		_head_home()  # nothing left to show them
		return
	escorting = true
	lagging = false
	_start_escort()
	_fly_out(global_position, Vector2.from_angle(rotation))


func _arrive() -> void:
	# A ping over the field before the cut, as the pilot would
	ping()
	if escorting and route.lesson != &"":
		_start_lesson()
		return
	_cut_left = route.cut_time
	_arc_in = 0.0
	_timing = null
	_hit_in = CrewLesson.HIT_GAP
	if not escorting and route.snap_radius > 0.0 and target_scrap() == null:
		_head_home()  # nothing out here to cut after all: a look round, and back
		return
	_set_phase(Phase.CUTTING)
	reached_field.emit()
	if escorting:
		escorting = false
		lagging = false
		_untrack()
		if route.escort_arrive_line != "":
			RobotRadio.crew(route.callsign, route.escort_arrive_line)
		_light_neighbour()
		RobotRadio.mark_seen(route.escort_key())
		escort_done.emit()


## The pilot's piece lit and tracked, if there is one to light.
func _light_neighbour() -> void:
	# The pilot may have felled it on the way out: never cast a freed object.
	var piece: ScrapNode = _neighbour as ScrapNode if is_instance_valid(_neighbour) else null
	if piece == null or piece.harvest_spent():
		piece = _fallback_neighbour()
		_neighbour = piece
	if piece and not piece.harvest_spent():
		if not piece.revealed:
			piece.reveal(true)
		NavSystem.track(NodeTrackingTarget.new(piece, DEBRIS_LABEL if piece is DebrisNode else NEIGHBOUR_LABEL, 80.0))


## The pilot's piece brought to `spot`, beside hers, so the lesson happens in one place. Only
## while the pilot is too far off to see either end of the move.
func _draw_up_neighbour(spot: Vector2) -> void:
	var piece := neighbour_scrap() as ScrapNode
	if piece == null or pilot == null or not is_instance_valid(pilot):
		return
	for at: Vector2 in [piece.global_position, spot]:
		if pilot.global_position.distance_to(at) < LESSON_UNSEEN:
			return
	piece.global_position = spot


## Every other loose piece within LESSON_CLEAR of `centre` moved straight out to that far,
## leaving the lesson's pair on its own. Pieces another crew ship keeps stay, and so does
## any the pilot is near enough to see go.
func _clear_round(centre: Vector2) -> void:
	if pilot == null or not is_instance_valid(pilot):
		return
	var keep := claims() + _claimed()
	for n in get_tree().get_nodes_in_group(&"resource_nodes"):
		var piece := n as ScrapNode
		if piece == null or piece in keep or piece.is_trophy or not (cuttable(piece, true) or workable(piece)):
			continue
		var off := piece.global_position - centre
		if off.length() >= LESSON_CLEAR:
			continue
		var out := centre + (off.normalized() if off.length() > 1.0 else Vector2.RIGHT) * LESSON_CLEAR
		if pilot.global_position.distance_to(piece.global_position) < LESSON_UNSEEN \
				or pilot.global_position.distance_to(out) < LESSON_UNSEEN:
			continue
		piece.global_position = out


# --- Flank ------------------------------------------------------------------------------

## Where a flanking ship wants to be (world): FLANK_SIDE off the pilot's side (at `pilot_at`)
## as they head for `goal`, on the side the ship is already on (`from`). The pilot leads, so it
## never wants to be nearer the goal than they are: while the pilot is more than FLANK_SLACK
## further from the goal than the ship is (fallen behind, or turned back), it holds where it is
## (`from`).
static func flank_point(from: Vector2, pilot_at: Vector2, goal: Vector2) -> Vector2:
	if pilot_at.distance_to(goal) > from.distance_to(goal) + FLANK_SLACK:
		return from
	var ahead := pilot_at.direction_to(goal) if pilot_at.distance_to(goal) > 1.0 else Vector2.RIGHT
	var side := ahead.orthogonal()
	if (from - pilot_at).dot(side) < 0.0:
		side = -side
	return pilot_at + side * FLANK_SIDE


## How far a flanking ship's spot has wandered at time `t` (s) for the rolled `phase`:
## x along the pilot's heading, y out from their side (px). Two slow sines each, at rates
## that never line up, so the drift never settles into a visible loop.
static func flank_wander(t: float, phase: Vector4) -> Vector2:
	var ahead := 0.65 * sin(t * 0.29 + phase.x) + 0.35 * sin(t * 0.77 + phase.y)
	var out := 0.6 * sin(t * 0.21 + phase.z) + 0.4 * sin(t * 0.67 + phase.w)
	return Vector2(ahead * FLANK_WANDER_AHEAD, out * FLANK_WANDER_SIDE)


## Fly at the pilot's side to `goal` (flank_point), out of the berth first if docked. Again
## with the same goal does nothing.
func flank_to(goal: Node2D) -> void:
	if goal == null or (phase == Phase.FLANKING and flank_goal == goal):
		return
	flank_goal = goal
	flank_waiting = false
	_pilot_was = Vector2(NAN, NAN)
	_pace_kept = Vector2.ZERO
	_wander_t = 0.0
	_wander_phase = Vector4(_fx.randf() * TAU, _fx.randf() * TAU, _fx.randf() * TAU, _fx.randf() * TAU)
	match phase:
		Phase.DOCKED:
			recalled = false
			_undock()
		Phase.LEAVING:
			pass  # _set_out takes it from the exit
		_:
			_set_phase(Phase.FLANKING)


## Hold station at `point` (world), nose to `facing`, flying there (or put there at once
## with `now`, e.g. frozen with the world while the pilot is aboard).
func hold_at(point: Vector2, facing: float, now := false) -> void:
	_hold_point = point
	_hold_facing = facing
	flank_goal = null
	flank_waiting = false
	if now:
		global_position = point
		rotation = facing
		_velocity = Vector2.ZERO
		_speed = 0.0
	recalled = false
	_set_phase(Phase.HOLDING)


## Back to the berth from a flank or a hold (no runs after: a flank route waits docked).
func go_home() -> void:
	flank_goal = null
	flank_waiting = false
	if phase == Phase.FLANKING or phase == Phase.HOLDING:
		_head_home()


## Whether it is out flanking or holding for the day's script.
func is_flanking() -> bool:
	return phase == Phase.FLANKING


func is_holding() -> bool:
	return phase == Phase.HOLDING


## The hold spot (hold_at).
func hold_point() -> Vector2:
	return _hold_point


func _flanking(delta: float) -> void:
	if pilot == null or not is_instance_valid(pilot) or flank_goal == null or not is_instance_valid(flank_goal):
		go_home()
		return
	var goal := flank_goal.global_position
	var want := flank_point(global_position, pilot.global_position, goal)
	var holding_back := want == global_position
	if holding_back and not flank_waiting and pilot.global_position.distance_to(global_position) > ESCORT_LAG:
		flank_waiting = true
		if route.escort_lag_line != "" and _since_lag_line > ESCORT_LAG_LINE_GAP:
			_since_lag_line = 0.0
			RobotRadio.crew(route.callsign, route.escort_lag_line)
	elif not holding_back:
		flank_waiting = false
	var face := (goal - global_position) if holding_back else Vector2.ZERO
	# Keep the pilot's own pace, not only close the gap, so she sits beside them, not behind;
	# eased, so she answers their turns a beat late
	var seen := Vector2.ZERO
	if not holding_back and not is_nan(_pilot_was.x) and delta > 0.0:
		seen = (pilot.global_position - _pilot_was) / delta
	_pilot_was = pilot.global_position
	_pace_kept = Vector2.ZERO if holding_back else _pace_kept.lerp(seen, 1.0 - exp(-FLANK_PACE_EASE * delta))
	if not holding_back:
		_wander_t += delta
		var at := pilot.global_position
		var ahead := at.direction_to(goal) if at.distance_to(goal) > 1.0 else Vector2.RIGHT
		var side := (want - at).normalized()
		var w := flank_wander(_wander_t, _wander_phase)
		want += ahead * w.x + side * w.y
	_steer(want, delta, FOLLOW_SPEED, face, _pace_kept)


func _holding(delta: float) -> void:
	if _steer(_hold_point, delta, route.speed, Vector2.ZERO):
		rotation = lerp_angle(rotation, _hold_facing, 1.0 - exp(-TURN_RATE * delta))


## Toward `point` at up to `top` px/s, easing in, on top of `pace` (what it keeps up with). Faces the way it goes, or `face` when set
## and it is all but still. True once settled there.
func _steer(point: Vector2, delta: float, top: float, face: Vector2, pace := Vector2.ZERO) -> bool:
	var gap := point - global_position
	var want := (pace + gap.normalized() * clampf(gap.length() * 1.2, 0.0, top)).limit_length(top)
	_velocity = _velocity.move_toward(want, FOLLOW_ACCEL * delta)
	global_position += _velocity * delta
	_speed = _velocity.length()
	var way := _velocity if _speed > MIN_SPEED else face
	if way != Vector2.ZERO:
		rotation = lerp_angle(rotation, way.angle(), 1.0 - exp(-TURN_RATE * delta))
	return gap.length() <= HOLD_SETTLE and _speed <= MIN_SPEED


# --- Lesson -----------------------------------------------------------------------------

## Whether a crew ship in `tree` is leading the pilot out to a lesson or giving it: nobody
## else talks.
static func lesson_running(tree: SceneTree) -> bool:
	for s in tree.get_nodes_in_group(&"crew_ships"):
		if s is CrewShip and (s as CrewShip).in_lesson():
			return true
	return false


func in_lesson() -> bool:
	if route == null or route.lesson == &"":
		return false
	return escorting or _lesson_tail > 0.0 or _sights_left > 0.0 or (lesson != null and lesson.is_running())


func _start_lesson() -> void:
	escorting = false
	lagging = false
	_hit_in = CrewLesson.HIT_GAP * 2.0  # her line first
	_arc_in = 0.0
	lesson = CrewLesson.new(self, route.lesson)
	_set_phase(Phase.TEACHING)
	reached_field.emit()
	if _saying_sights:
		_sights_left = SIGHTS_MAX
		return
	_begin_lesson()


## The first sight of the field, the pilot in tow: its lines, once a save.
func _say_sights() -> void:
	if _saying_sights or not escorting or route.sight_lines.is_empty() or RobotRadio.has_seen(route.sight_key):
		return
	# As the view pulls back over the body they work at; or, seen before, as they come up on it
	var reveal := get_tree().get_first_node_in_group(&"discovery_reveal")
	var on_show: bool = reveal != null and reveal.call("is_revealing") and _is_home_body(reveal.call("current"))
	if not on_show and (lagging or global_position.distance_to(_hover_point) > SIGHT_RANGE):
		return
	if on_show:
		var left := route.sight_lines.size() - SIGHTS_IN_VIEW
		reveal.call("linger", func() -> bool: return RobotRadio.crew_channel.pending_count() >= left, SIGHT_LINGER)
	_saying_sights = true
	RobotRadio.mark_seen(route.sight_key)
	for text in route.sight_lines:
		RobotRadio.crew(route.callsign, text)


## Whether `body` is the one SRV-7 goes round.
func _is_home_body(body: Node) -> bool:
	var home := get_tree().get_first_node_in_group(&"space_stations")
	return home != null and body != null and (home.get("parent_planet") == body or home.get_parent() == body)


func _begin_lesson() -> void:
	_saying_sights = false
	_sights_left = 0.0
	if route.lesson == CrewLesson.SCRAP:
		_hide_scrap()
	else:
		var mine := target_scrap() as ScrapNode
		if mine and not mine.revealed:
			mine.reveal(true)
	lesson.start()


## The piece she has led the pilot to, made plain and dark again for them to ping.
func _hide_scrap() -> void:
	if not workable(target_scrap()):
		_target_node = nearest_scrap(get_tree(), global_position, ESCORT_NEIGHBOUR_REACH, _claimed())
	var piece := target_scrap() as ScrapNode
	if piece:
		piece.hide_as_plain()


func _teaching(delta: float) -> void:
	_hover(delta)
	if _sights_left > 0.0:
		_sights_left -= delta
		if _sights_left <= 0.0 or not RobotRadio.crew_channel.is_active():
			_begin_lesson()
		return
	if lesson == null or not lesson.is_running():
		_head_home()
		return
	match lesson.step:
		CrewLesson.Step.BREAK:
			_show_break(delta)
		CrewLesson.Step.BREAK_WAIT:
			if lesson.has_broken() or lesson.pilot_carries():
				lesson.go(CrewLesson.Step.CLAMP)
			elif _piece_gone():
				_light_neighbour()
		CrewLesson.Step.CLAMP:
			_clamped = clampf((lesson.time - 1.5) / CrewLesson.CLAMP_TIME, 0.0, 1.0)
			if _clamped >= 1.0:
				lesson.go(CrewLesson.Step.CLAMP_WAIT)
		CrewLesson.Step.CLAMP_WAIT:
			if lesson.pilot_carries():
				lesson.retrying = false
				_lead_home()
			else:
				_check_lost(delta)
		CrewLesson.Step.DROP_WAIT:
			_check_lost(delta)
		CrewLesson.Step.PING_WAIT:
			_await_ping()
		CrewLesson.Step.SCRAP_WAIT:
			if lesson.has_broken():
				_finish_lesson("SCRAP_DONE")
			elif not workable(target_scrap()) and not _pilot_cutting():
				_hide_scrap()
				if target_scrap():
					_hover_by_target()
				lesson.go(CrewLesson.Step.PING_WAIT)


## Her hits, one at a time, until the piece folds into a block.
func _show_break(delta: float) -> void:
	var piece := target_scrap() as ScrapNode
	if piece == null or not _target_alive():
		_begin_turn()  # nothing to show on (the pilot is on it already): straight to their turn
		return
	if not _in_cut_reach():
		_timing = null
		return  # knocked away: she catches it up first
	if _work(piece, delta):
		_begin_turn()


## The cut itself, as the pilot's: the beam held while the meter fills and the piece shakes,
## let go in the band, and again until the piece folds into a block. True once it has.
func _work(piece: ScrapNode, delta: float) -> bool:
	if _timing == null:
		_hit_in -= delta
		if _hit_in > 0.0:
			return false
		_timing = HarvestTiming.new(_fx)
		_strike_at = _timing.perfect_start()
	_timing.hold(delta)
	piece.sync_harvest_visual(_timing.progress)
	if _timing.progress < _strike_at:
		return false
	_timing = null
	_hit_in = CrewLesson.HIT_GAP
	Sfx.play_at(&"hit_perfect", piece.global_position)  # her hits land in the band, as the pilot's best
	if not piece.crew_hit():
		return false
	_fell(piece)
	return true


func _begin_turn() -> void:
	_untrack()
	_light_neighbour()
	lesson.go(CrewLesson.Step.BREAK_WAIT)


## The pilot's ping has lit the scrap: say what it is, and track it.
func _await_ping() -> void:
	var piece := target_scrap() as ScrapNode
	if piece == null or not workable(piece):
		_hide_scrap()
		if target_scrap():
			_hover_by_target()
		return
	if piece.revealed:
		_untrack()
		NavSystem.track(NodeTrackingTarget.new(piece, NEIGHBOUR_LABEL, 80.0))
		lesson.go(CrewLesson.Step.SCRAP_WAIT)


## Hovering off the piece she has just picked.
func _hover_by_target() -> void:
	var away := (global_position - target_position()).normalized()
	_hover_point = target_position() + (away if away != Vector2.ZERO else Vector2.LEFT) * _hover_off()


## The pilot's piece is gone, or there never was one. (Being cut is not gone.)
func _piece_gone() -> bool:
	var piece := neighbour_scrap() as ScrapNode
	return piece == null or not piece.is_in_group("resource_nodes") or piece.harvest_spent()


func _pilot_cutting() -> bool:
	var piece := target_scrap() as ScrapNode
	return piece != null and piece.is_harvesting()


## The pilot's block gone for good (wrecked, lost): another piece lit for them, and she waits
## where she is until they carry one again.
func _check_lost(delta: float) -> void:
	if lesson.retrying:
		if lesson.pilot_carries():
			lesson.resume()
		elif lesson.has_broken():
			if lesson.lost_block(delta):  # the second one, too
				lesson.retry()
				_relight()
		elif _piece_gone():
			_relight()
		return
	if lesson.lost_block(delta):
		lesson.retry()
		_relight()


func _relight() -> void:
	_neighbour = null
	var from := pilot.global_position if pilot and is_instance_valid(pilot) else global_position
	_neighbour = nearest_scrap(get_tree(), from, 6000.0, _claimed(), true, _wants_debris())
	_light_neighbour()


## The towing pace: held while the pilot is behind, or has no block.
func _tow_cruise(delta: float) -> float:
	if lesson and lesson.is_running() and lesson.step == CrewLesson.Step.TOW:
		_check_lost(delta)
		if lesson.retrying or not lesson.pilot_carries():
			return 0.0
		return minf(_outbound_cruise(), route.speed * TOW_PACE)
	return route.speed * TOW_PACE


func _finish_lesson(done: String) -> void:
	if lesson == null or not lesson.is_running():
		return
	lesson.stop()
	route.hover_distance = CUT_HOVER  # back to cutting on her later runs
	lagging = false
	_untrack()
	_lesson_tail = LESSON_TAIL
	_last_reply_msec = Time.get_ticks_msec()
	RobotRadio.crew_cut(route.callsign)
	RobotRadio.crew(route.callsign, CrewLines.LESSON[done])
	escort_done.emit()
	if phase == Phase.TEACHING:
		if _tow:
			_lead_home()
		elif _unloaded:
			_leave_bay()
		elif on_own():
			_go_again()
		elif route.next:
			_set_phase(Phase.FOLLOWING)
		else:
			_head_home()


## A block of the pilot's went in: the cut is learned, however far the lesson had got.
func _on_delivered(_value: int) -> void:
	if route == null or route.lesson != CrewLesson.CUT:
		return
	RobotRadio.mark_seen(route.escort_key())
	if escorting or _escort_pending:
		escorting = false
		_escort_pending = false
		_untrack()
	_sights_left = 0.0
	_finish_lesson("CUT_DONE")


## The pilot's good scrap went in: that lesson is learned, and she is back to her own runs.
func _on_marked(kind: String, _key: String) -> void:
	if route == null:
		return
	if kind == Progress.SCRAP_DELIVERED and route.lesson == CrewLesson.SCRAP:
		RobotRadio.mark_seen(route.escort_key())
		_end_escort()
		if lesson and lesson.is_running():
			lesson.stop()
			_untrack()
		route.hover_distance = CUT_HOVER  # back to cutting on her later runs
		if phase in [Phase.OUTBOUND, Phase.TEACHING, Phase.INBOUND, Phase.TURNING] and not recalled:
			if route.next:
				_set_phase(Phase.FOLLOWING)
			else:
				_head_home()


func _end_escort() -> void:
	_sights_left = 0.0
	if escorting or _escort_pending:
		escorting = false
		_escort_pending = false
		lagging = false
		_untrack()


## Bringing blocks home on this run (CrewRoute.haul): cut for real and stacked. Never while
## escorting, flanking or called in.
func hauling() -> bool:
	return route != null and route.haul > 0 and not recalled and not escorting and not route.flank \
		and not (lesson and lesson.is_running())


## A hauling run with room for another block.
func _wants_more() -> bool:
	return hauling() and hauled_blocks().size() < route.haul


## The next piece for the stack, from the field; with none left, home with what it has.
func _next_haul() -> void:
	_target_node = null
	_timing = null
	_pick_target()
	if target_scrap() == null:
		_lead_home()
		return
	_hover_by_target()


## The blocks on the nose, the nose's first and the front of the stack last.
func hauled_blocks() -> Array[ScrapBlock]:
	var out: Array[ScrapBlock] = []
	if _tow and is_instance_valid(_tow):
		out.append(_tow)
		for b in _haul:
			if is_instance_valid(b):
				out.append(b)
	return out


## Harvesting alone, for real: once its first lesson is learned it breaks piece after piece
## and tows each to the bay, never docking until it is called in.
func on_own() -> bool:
	return route != null and route.lesson == CrewLesson.CUT and not escorting \
		and not (lesson and lesson.is_running()) and RobotRadio.has_seen(route.escort_key())


## The next piece, from wherever it is.
func _go_again(by: Array = []) -> void:
	_unloaded = false
	_target_node = null
	_neighbour = null
	_timing = null
	_clamped = 1.0
	_pick_target()
	if target_scrap() == null:
		_head_home()
		return
	var points: Array = [global_position] + by
	if not by.is_empty():
		for p in route.via:
			points.append(frame * p)
	var from: Vector2 = points[-1]
	_hover_point = target_position() - from.direction_to(target_position()) * _hover_off()
	points.append(_hover_point)
	_leg(points, Vector2.from_angle(rotation))
	_set_phase(Phase.OUTBOUND)


func _breaking(delta: float) -> void:
	if _tow:
		_clamped = minf(_clamped + delta / CrewLesson.CLAMP_TIME, 1.0)
		_haul_clamped = minf(_haul_clamped + delta / CrewLesson.CLAMP_TIME, 1.0)
		if _clamped < 1.0 or _haul_clamped < 1.0:
			return
		if not _wants_more():
			_lead_home()
			return
		# A hauling run: on to the next piece with the stack on the nose
	var piece := target_scrap() as ScrapNode
	if recalled:
		_head_home()
	elif _tow and (piece == null or not _target_alive()):
		_next_haul()
	elif piece == null or not _target_alive():
		_go_again()
	elif not _in_cut_reach():
		_timing = null
	else:
		_work(piece, delta)


func _cutting(delta: float) -> void:
	_hover(delta)
	if on_own() or _tow or hauling():
		_breaking(delta)
		return
	_cut_left -= delta
	if _cut_left <= 0.0 or not _target_alive() or recalled:
		_head_home()


## Off the piece, bobbing, nose on it.
func _hover(delta: float) -> void:
	var target := target_position()
	var bob := Vector2(0.0, sin(_clock * BOB_RATE) * BOB).rotated(rotation)
	_follow_piece()
	# Already there but when the point has moved (a new piece, or it was knocked): then it
	# goes over, no faster than it flies
	var step := (_hover_point + bob - global_position) * (1.0 - exp(-HOVER_PULL * delta))
	global_position += step.limit_length(route.speed * delta)
	_velocity = Vector2.ZERO
	rotation = lerp_angle(rotation, (target - global_position).angle(), 1.0 - exp(-TURN_RATE * delta))


## The piece is a light body and the pilot can knock it away: the hover goes with it.
func _follow_piece() -> void:
	if not target_scrap() is ScrapNode:
		return
	if absf(_hover_point.distance_to(target_position()) - _hover_off()) > DRIFT_SLACK:
		_hover_by_target()


## How far off its piece the ship hovers: a slab of debris is held off by its own size.
func _hover_off() -> float:
	var slab := target_scrap() as DebrisNode
	var shape := slab.get_node_or_null("CollisionShape2D") as CollisionShape2D if slab else null
	var circle := shape.shape as CircleShape2D if shape else null
	return route.hover_distance + (circle.radius * slab.scale.x if circle else 0.0) + _load_length()


## How far a hauling run's stack reaches ahead of the nose, px: the hover stands off by it.
func _load_length() -> float:
	if not hauling():
		return 0.0
	var length := 0.0
	for b in hauled_blocks():
		length += Freight.bounds(b.outline).size.x
	return length


## Near enough to the piece to cut it.
func _in_cut_reach() -> bool:
	return global_position.distance_to(target_position()) <= _hover_off() + CUT_SLACK


## `piece` folds into a block, which lies where it fell until she clamps it. Out of the
## freight group: the pilot can't take it, and it isn't saved.
func _fell(piece: ScrapNode) -> void:
	var world := get_parent()
	var ship := get_tree().get_first_node_in_group(&"ship") as Node
	if ship and ship.get_parent():
		world = ship.get_parent()
	_target_point = piece.global_position
	var block := piece.fell_by_crew(world)
	_target_node = null
	block.remove_from_group(&"freight")
	block.remove_from_group(&"sonar_listeners")
	block.add_to_group(ScrapIntake.CREW_TOW)
	block.freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
	block.freeze = true
	block.collision_layer = 0
	block.collision_mask = 0
	if _tow and is_instance_valid(_tow):
		# Hauling: onto the front of the stack, as the pilot's hitch
		block.offer_lug(to_global(_stack_front()))
		_haul.append(block)
		_haul_from.append(block.global_transform)
		_haul_clamped = 0.0
		return
	block.offer_lug(global_position)
	_tow = block
	_tow_from = _tow.global_transform
	_clamped = 0.0


## Off to SRV-7's cargo bay, the pilot following with theirs.
func _lead_home() -> void:
	var intake := _intake()
	if intake == null:
		_drop_tow()  # no bay to take it: nothing comes home on the nose
		_head_home()
		return
	_clamped = 1.0
	if lesson and lesson.is_running():
		lesson.go(CrewLesson.Step.TOW)
		_since_lag_line = 0.0
	var station := intake.get_parent() as Node2D
	var points: Array = [global_position]
	for i in range(route.via.size() - 1, -1, -1):
		points.append(frame * route.via[i])
	points.append(station.to_global(BAY_APPROACH))
	if _tow:
		points.append(_bay_hover(intake))
	_leg(points, Vector2.from_angle(rotation))
	_set_phase(Phase.TOWING)


## Where the ship hovers to let go into the bay: nose straight down the beam, its block's
## centre on the catch point.
func _bay_hover(intake: ScrapIntake) -> Vector2:
	var ahead := 0.0
	var load := hauled_blocks()
	if not load.is_empty():
		# The front of the load over the catch point: a stack reaches on down the beam from there
		ahead = _stack_front().length() - Freight.bounds(load.back().outline).size.x * 0.5
	return intake.intake_point() - _bay_down(intake) * ahead


func _bay_down(intake: ScrapIntake) -> Vector2:
	return (intake.hatch_point() - intake.intake_point()).normalized()


## Home with nothing on her own nose: off to the side of the bay while the pilot lets go.
func _stand_by_bay() -> void:
	var intake := _intake()
	_unloaded = true
	if intake == null or lesson == null or not lesson.is_running():
		_leave_bay()
		return
	_hover_point = global_position
	_target_point = intake.intake_point()
	_target_node = null
	lesson.go(CrewLesson.Step.DROP_WAIT)
	_set_phase(Phase.TEACHING)


## Over the bay: the nose comes round to point down the beam, the block goes, the ship holds
## while the arm takes it, then goes home over the station.
func _unloading(delta: float) -> void:
	var intake := _intake()
	_velocity = Vector2.ZERO
	if intake == null:
		_drop_tow()
		_head_home()
		return
	var down := _bay_down(intake).angle()
	rotation = lerp_angle(rotation, down, 1.0 - exp(-TURN_RATE * delta))
	if not _let_go:
		if absf(angle_difference(rotation, down)) > 0.06:
			return
		if intake.is_arm_busy():
			return  # hovers until the arm has put the last load away
		_let_go = true
		# The front of a stack first, the nose's block last, one after another
		var wait := 0.0
		for i in range(_haul.size() - 1, -1, -1):
			if is_instance_valid(_haul[i]):
				intake.take_crew(_haul[i], wait)
				wait += ScrapIntake.STACK_GAP
		if _tow and is_instance_valid(_tow):
			intake.take_crew(_tow, wait)
		_tow = null
		_clear_haul()
	_unload_left -= delta
	if _unload_left > 0.0:
		return
	_unloaded = true
	if lesson and lesson.is_running():
		# Off to the side, to leave the arm to the pilot
		_hover_point = (intake.get_parent() as Node2D).to_global(BAY_APPROACH)
		_target_point = intake.intake_point()
		_leg([global_position, _hover_point], Vector2.from_angle(rotation))
		_set_phase(Phase.STANDING_OFF)
		return
	_leave_bay()


## Home over the station.
func _leave_bay() -> void:
	var intake := _intake()
	if intake == null:
		_head_home()
		return
	var station := intake.get_parent() as Node2D
	var points: Array = [global_position]
	for p in BAY_LEAVE:
		points.append(station.to_global(p))
	if on_own() and not recalled:
		_go_again(points.slice(1))
		return
	points.append(exit_position)
	_leg(points, Vector2.from_angle(rotation))
	_set_phase(Phase.INBOUND)


## The towed block rides the nose, clamped at its Lug as the pilot's would be.
func _carry_tow() -> void:
	if _tow == null:
		return
	if not is_instance_valid(_tow):
		_drop_tow()  # taken from under it (a load putting the world back): the stack goes too
		return
	var pose := Freight.clamped_pose(_tow.lug_position, _tow.lug_facing, NOSE)
	_tow.global_transform = _tow_from.interpolate_with(global_transform * pose, smoothstep(0.0, 1.0, _clamped))
	# A hauling run's stack, each block on the front Lug of the one behind it
	var front := pose * _tow.front_lug()
	for i in _haul.size():
		var b := _haul[i]
		if not is_instance_valid(b):
			continue
		var at := Freight.clamped_pose(b.lug_position, b.lug_facing, front)
		var k := _haul_clamped if i == _haul.size() - 1 else 1.0
		b.global_transform = _haul_from[i].interpolate_with(global_transform * at, smoothstep(0.0, 1.0, k))
		front = at * b.front_lug()


## The front of the load, ship-local: where the next block couples on.
func _stack_front() -> Vector2:
	if _tow == null or not is_instance_valid(_tow):
		return NOSE
	var pose := Freight.clamped_pose(_tow.lug_position, _tow.lug_facing, NOSE)
	var front := pose * _tow.front_lug()
	for b in _haul:
		if is_instance_valid(b):
			var at := Freight.clamped_pose(b.lug_position, b.lug_facing, front)
			front = at * b.front_lug()
	return front


func _clear_haul() -> void:
	_haul.clear()
	_haul_from.clear()
	_haul_clamped = 1.0


## The tow is given up (the station gone, the ship cleared): the block goes with it.
func _drop_tow() -> void:
	if _tow and is_instance_valid(_tow):
		_tow.queue_free()
	_tow = null
	for b in _haul:
		if is_instance_valid(b):
			b.queue_free()
	_clear_haul()


## The block on the nose, or null.
func towed_block() -> ScrapBlock:
	return _tow if _tow and is_instance_valid(_tow) else null


func _intake() -> ScrapIntake:
	return ScrapIntake.find(get_tree()) if is_inside_tree() else null


func _head_home() -> void:
	var points: Array = [global_position]
	for i in range(route.via.size() - 1, -1, -1):
		points.append(frame * route.via[i])
	points.append(exit_position)
	_leg(points, Vector2.from_angle(rotation))
	_set_phase(Phase.INBOUND)


func _dock() -> void:
	global_position = berth_position
	rotation = berth_rotation
	_speed = 0.0
	_velocity = Vector2.ZERO
	runs_done += 1
	_wait = route.dock_time
	_target_node = null
	_unloaded = false
	_set_phase(Phase.DOCKED)
	docked_home.emit()


func _set_phase(to: Phase) -> void:
	if to == phase:
		return
	phase = to
	phase_changed.emit(to)


# --- Commands ---------------------------------------------------------------------------

## Home now and stay docked (the day's roll call): a ship out cuts short and flies back, one
## leaving turns round, one docked stays. `docked_home` fires as each gets in.
func recall() -> void:
	recalled = true
	_timing = null
	_sights_left = 0.0
	_saying_sights = false
	if lesson:
		lesson.stop()
	_escort_pending = false
	if escorting:
		escorting = false
		_untrack()
	match phase:
		Phase.OUTBOUND, Phase.CUTTING, Phase.TEACHING, Phase.TOWING, Phase.UNLOADING, Phase.STANDING_OFF, Phase.FOLLOWING, \
				Phase.FLANKING, Phase.HOLDING:
			_drop_tow()
			if _unloaded or phase == Phase.UNLOADING:
				_leave_bay()
			else:
				_head_home()


## Straight into the berth, no flying.
func put_home() -> void:
	_drop_tow()
	_velocity = Vector2.ZERO
	if phase != Phase.DOCKED:
		_dock()


## Back to the loop after a recall: the next run goes after `dock_time`.
func release() -> void:
	recalled = false
	_wait = route.dock_time


## Fly to `world_point` (via the exit if docked) and be gone: `gone_away`, then freed.
func send_away(world_point: Vector2) -> void:
	recalled = false
	_timing = null
	_sights_left = 0.0
	_saying_sights = false
	if lesson:
		lesson.stop()
	_drop_tow()
	_escort_pending = false
	escorting = false
	_untrack()
	var points: Array = [global_position]
	if phase == Phase.DOCKED or phase == Phase.LEAVING or phase == Phase.BERTHING:
		points.append(exit_position)
	points.append(world_point)
	_leg(points, Vector2.from_angle(rotation))
	_set_phase(Phase.AWAY)


## Docked in the berth and not about to leave (recalled, or out of runs).
func is_home() -> bool:
	return phase == Phase.DOCKED and (recalled or (route.runs > 0 and runs_done >= route.runs))


func is_docked() -> bool:
	return phase == Phase.DOCKED


func callsign() -> String:
	return route.callsign if route else ""


# --- Target -------------------------------------------------------------------------------

## Where the beam is aimed: the piece it is cutting, or the bare field point.
func target_position() -> Vector2:
	if _target_node and is_instance_valid(_target_node):
		return _target_node.global_position
	return _target_point


## The ScrapNode the ship is working (or heading for), or null for a bare point.
func target_scrap() -> Node2D:
	return _target_node if _target_node and is_instance_valid(_target_node) else null


## The piece an escort lit up for the pilot (null if none).
func neighbour_scrap() -> Node2D:
	return _neighbour if _neighbour and is_instance_valid(_neighbour) else null


## Aim at `node` (a ScrapNode, or any Node2D) instead of picking one at the field.
func assign_target(node: Node2D) -> void:
	_target_node = node


func _target_alive() -> bool:
	if _target_node == null:
		return true  # a bare point never runs out
	if not is_instance_valid(_target_node) or not _target_node.is_inside_tree():
		return false
	var scrap := _target_node as ScrapNode
	return scrap == null or not (scrap.harvest_spent() or scrap.is_harvesting())


func _pick_target() -> void:
	var field := frame * route.field
	_target_point = field
	if _target_node and is_instance_valid(_target_node):
		return
	_target_node = null
	_neighbour = null
	if route.snap_radius <= 0.0 or not is_inside_tree():
		return
	if escorting:
		var pair := reserved_pair()
		_reserved = []
		if not pair.is_empty():
			_target_node = pair[0]
			_neighbour = pair[1]
			return
	# Nothing workable at the field (cut out, or every piece claimed): look further, so the
	# beam is never on empty space
	var claimed := _claimed()
	for reach in SNAP_WIDEN:
		_target_node = nearest_scrap(get_tree(), field, route.snap_radius * reach, claimed, escorting or hauling(), _wants_debris())
		if _target_node:
			return


## The scrap this ship keeps from the rest of the crew: what it works, the piece it lit for
## the pilot, and, for an escort that has not set out yet, the pair it will lead them to.
func claims() -> Array:
	var out := []
	if target_scrap():
		out.append(target_scrap())
	if neighbour_scrap():
		out.append(neighbour_scrap())
	out.append_array(reserved_pair())
	return out


## [the escort's piece, the pilot's piece] an escort holds from the moment it is waiting for
## the pilot until it picks at the field, so another crew ship flying out first can't take
## either and leave it nothing to hand over. Picked against the pieces the others already
## work, and picked again only if one of the two stops being workable. Empty for a ship that
## isn't escorting (or has picked), or when no two pieces make a pair.
func reserved_pair() -> Array:
	if not (_escort_pending or escorting) or _target_node != null:
		return []
	if route == null or route.snap_radius <= 0.0 or not is_inside_tree():
		return []
	if _reserved.size() == 2 and _still_pairs(_reserved[0]) and _still_pairs(_reserved[1]):
		return _reserved
	var taken := []
	for s in get_tree().get_nodes_in_group(&"crew_ships"):
		if s != self and s is CrewShip:
			var other := s as CrewShip
			for n in [other.target_scrap(), other.neighbour_scrap()]:
				if n:
					taken.append(n)
	_reserved = escort_pair(get_tree(), frame * route.field, route.snap_radius, taken, _wants_debris())
	return _reserved


## Whether a piece held for a lesson still serves: the pool may have handed it out again
## somewhere else, or as a trophy.
func _still_pairs(piece: Variant) -> bool:
	return is_instance_valid(piece) and cuttable(piece, _wants_debris()) and not (piece as ScrapNode).is_trophy \
		and (piece as Node2D).global_position.distance_to(frame * route.field) <= route.snap_radius


## Scrap other crew ships keep (their claims()).
func _claimed() -> Array:
	var out := []
	for s in get_tree().get_nodes_in_group(&"crew_ships"):
		if s != self and s is CrewShip:
			out.append_array((s as CrewShip).claims())
	return out


## The pilot's piece when the escort arrives with none to hand over (there was no pair, or
## the pilot felled it): the nearest uncut piece to the escort's own, one no other crew ship
## keeps if there is one. Null for a bare-point route or an empty field.
func _fallback_neighbour() -> ScrapNode:
	if route == null or route.snap_radius <= 0.0 or not is_inside_tree():
		return null
	var mine := [target_scrap()] if target_scrap() else []
	var near := target_position()
	var reach := maxf(ESCORT_NEIGHBOUR_REACH, route.snap_radius)
	var piece := nearest_scrap(get_tree(), near, reach, mine + _claimed(), true, _wants_debris())
	if piece == null:
		piece = nearest_scrap(get_tree(), near, reach, mine, true, _wants_debris())
	return piece


## Whether `node` is scrap a crew beam can be on: plain scrap (not a container or a
## derelict), live in the world, not being cut by the pilot, not spent.
static func workable(node: Node) -> bool:
	var scrap := node as ScrapNode
	if scrap == null or not is_instance_valid(scrap) or not scrap.is_inside_tree():
		return false
	if not scrap.is_in_group("resource_nodes") or scrap.harvest_spent() or scrap.is_harvesting():
		return false
	# Orbital scrap seen from far below is specks, out of reach (PlanetDescent)
	if scrap.untouchable:
		return false
	return scrap.get_script() == ScrapNode


## The first day's work is all debris: the cut lesson, and the same ship's runs after it.
func _wants_debris() -> bool:
	return route != null and route.lesson == CrewLesson.CUT


## Whether `node` can be cut: debris if `debris`, else workable scrap.
static func cuttable(node: Node, debris: bool) -> bool:
	if not debris:
		return workable(node)
	var slab := node as DebrisNode
	return slab != null and slab.is_inside_tree() and slab.is_in_group("resource_nodes") \
		and not slab.harvest_spent() and not slab.is_harvesting() and not slab.untouchable


## The workable scrap (debris if `debris`) nearest `point` within `radius`, skipping `exclude`
## (and, if `plain`, trophies); null if none.
static func nearest_scrap(tree: SceneTree, point: Vector2, radius: float, exclude: Array = [], plain := false, debris := false) -> ScrapNode:
	var best: ScrapNode = null
	var best_d := radius * radius
	for n in tree.get_nodes_in_group("resource_nodes"):
		if n in exclude or not cuttable(n, debris) or (plain and (n as ScrapNode).is_trophy):
			continue
		var d := (n as Node2D).global_position.distance_squared_to(point)
		if d <= best_d:
			best_d = d
			best = n as ScrapNode
	return best


## [the escort's piece, the pilot's piece next to it] near `point`: the pair that is closest
## to the point and to each other (the pilot's within ESCORT_NEIGHBOUR_REACH). Empty if no
## two plain pieces (no trophies) make a pair; then the escort cuts the nearest piece alone.
static func escort_pair(tree: SceneTree, point: Vector2, radius: float, exclude: Array = [], debris := false) -> Array:
	var pieces: Array[ScrapNode] = []
	for n in tree.get_nodes_in_group("resource_nodes"):
		if not n in exclude and cuttable(n, debris) and not (n as ScrapNode).is_trophy \
				and (n as Node2D).global_position.distance_to(point) <= radius:
			pieces.append(n as ScrapNode)
	var best := []
	var best_cost := INF
	for a in pieces:
		for b in pieces:
			if a == b:
				continue
			var gap := a.global_position.distance_to(b.global_position)
			if gap > ESCORT_NEIGHBOUR_REACH:
				continue
			var cost := a.global_position.distance_to(point) + gap * 2.0
			if cost < best_cost:
				best_cost = cost
				best = [a, b]
	return best


# --- Escort -------------------------------------------------------------------------------

## Whether the ship's manual diagnostic (BootLog, group "boot_log") is still owed: the crew
## keep off the channel and Dalla, talking the pilot through it, keeps her berth until it passes. Read through the group,
## so nothing here names BootLog.
static func diagnostic_owed(tree: SceneTree) -> bool:
	var log := tree.get_first_node_in_group(&"boot_log")
	return log != null and log.call("is_owed")

## Off the berth, through the ship's manual diagnostic (BootLog), and the crew channel
## quiet: the escort is the next thing that happens, never on top of either.
func _pilot_undocked() -> bool:
	return _pilot_off_berth() and _morning_said()


## Off the berth and through the ship's manual diagnostic (BootLog): an escort waiting in
## its berth moves off now; its line waits for the morning (_morning_said).
func _pilot_off_berth() -> bool:
	if pilot == null or not is_instance_valid(pilot) or not pilot.is_inside_tree():
		return false
	if diagnostic_owed(get_tree()):
		return false
	if pilot.has_method("docked_port"):
		return pilot.call("docked_port") == null
	return true


## The morning's crew talk is said and the channel quiet.
func _morning_said() -> bool:
	var chatter := get_tree().get_first_node_in_group(&"crew_chatter")
	if chatter and (int(chatter.get("morning_owed")) >= 0 or chatter.get("towed_owed")):
		return false  # the morning is still to be said
	return not RobotRadio.crew_channel.is_active()


func _start_escort() -> void:
	if route.escort_start_line != "":
		if _morning_said():
			RobotRadio.crew(route.callsign, route.escort_start_line)
		else:
			_start_line_owed = true
	NavSystem.track(NodeTrackingTarget.new(self, route.callsign, ESCORT_TRACK_RADIUS))


func _untrack() -> void:
	var target := NavSystem.get_target() if NavSystem.player_tracker else null
	if target is NodeTrackingTarget and (target as NodeTrackingTarget).node == self:
		NavSystem.clear()


## The escort's pace: the route's speed, or a hold while the pilot is too far behind.
func _outbound_cruise() -> float:
	if not escorting and not (lesson and lesson.is_running()):
		return route.speed
	var gap := INF
	if pilot and is_instance_valid(pilot):
		gap = pilot.global_position.distance_to(global_position)
	if lagging and gap <= ESCORT_RESUME:
		lagging = false
	elif not lagging and gap > ESCORT_LAG:
		lagging = true
		if route.escort_lag_line != "" and _since_lag_line > ESCORT_LAG_LINE_GAP:
			_since_lag_line = 0.0
			RobotRadio.crew(route.callsign, route.escort_lag_line)
	return 0.0 if lagging else route.speed


# --- Motion -------------------------------------------------------------------------------

## A new leg through `points` (world). `lead` is the way the ship is already heading at the
## first point, which bends the curve out of it smoothly.
func _leg(points: Array, lead := Vector2.ZERO) -> void:
	_curve = Curve2D.new()
	_curve.bake_interval = 4.0
	var n := points.size()
	for i in n:
		var p: Vector2 = points[i]
		var handle := Vector2.ZERO
		if i > 0 and i < n - 1:
			var prev: Vector2 = points[i - 1]
			var next: Vector2 = points[i + 1]
			var reach := minf(prev.distance_to(p), p.distance_to(next)) * 0.4
			handle = (next - prev).normalized() * reach
		elif i == 0 and n > 1 and lead != Vector2.ZERO:
			handle = lead.normalized() * minf(p.distance_to(points[1]) * 0.35, 220.0)
			_curve.add_point(p, Vector2.ZERO, handle)
			continue
		_curve.add_point(p, -handle, handle)
	_travelled = 0.0


## Along the leg at up to `cruise` px/s, easing in and braking to a stop at its end. `face`
## turns the nose to the way it is going. True once at the end.
func _fly(delta: float, cruise: float, face: bool) -> bool:
	if _curve == null:
		return true
	var length := _curve.get_baked_length()
	var left := length - _travelled
	var want := 0.0
	if cruise > 0.0:
		want = clampf(sqrt(1.6 * ACCEL * maxf(left, 0.0)), MIN_SPEED, cruise)
	_speed = move_toward(_speed, want, ACCEL * delta)
	_travelled = minf(_travelled + _speed * delta, length)
	var p := _curve.sample_baked(_travelled, true)
	_velocity = (p - global_position) / delta
	global_position = p
	if face and _velocity.length() > 2.0:
		rotation = lerp_angle(rotation, _velocity.angle(), 1.0 - exp(-TURN_RATE * delta))
	return _travelled >= length - 0.5


## Speed now, px/s.
func speed() -> float:
	return _velocity.length()


## This ship's effects generator (never RNG.rng).
func fx_rng() -> RandomNumberGenerator:
	return _fx


# --- Look ---------------------------------------------------------------------------------

func is_cutting() -> bool:
	if not _in_cut_reach():
		return false
	if phase == Phase.CUTTING and not on_own():
		return true
	return _timing != null


func _tick_fx(delta: float) -> void:
	_tick_engine(delta)
	_meter.visible = _timing != null
	if _timing:
		_meter.global_position = global_position
		_meter.queue_redraw()
	if is_cutting() and _arc_root:
		_arc_root.global_position = target_position()
		_arc_in -= delta
		if _arc_in <= 0.0:
			_arc_in = _fx.randf_range(ARC_GAP.x, ARC_GAP.y) * (0.6 if _timing else 1.0)
			var me: WeakRef = weakref(self)
			SparkleParticles.spawn_arc(_arc_root, func(): return me.get_ref(), _cut_color())
	if phase in [Phase.OUTBOUND, Phase.CUTTING, Phase.INBOUND]:
		_ping_in -= delta
		if _ping_in <= 0.0:
			ping()


## The pilot's own meter (HarvestMeter), under a ship breaking a piece.
func _draw_meter() -> void:
	if _timing == null:
		return
	var rect := Rect2(Vector2(-METER.x / 2.0, 30.0), METER)
	_meter.draw_rect(rect, Colors.UI_BACKGROUND)
	HarvestMeter.draw_sweep(_meter, rect, _timing, 1.0)
	_meter.draw_rect(rect, Colors.UI_BORDER, false, 1.0)


## The main thruster while the ship speeds up or slows down (out the nose when the push is
## backwards, as the pilot's reverse jet), dark at a steady speed; a side jet while the nose
## swings round.
func _tick_engine(delta: float) -> void:
	if _thruster == null:
		return
	var change := (_speed - _last_speed) / delta if delta > 0.0 else 0.0
	_last_speed = _speed
	var under_way := phase in [Phase.LEAVING, Phase.OUTBOUND, Phase.INBOUND, Phase.BERTHING, Phase.AWAY, Phase.TOWING, Phase.STANDING_OFF, Phase.FOLLOWING,
		Phase.FLANKING, Phase.HOLDING]
	if under_way and absf(change) > THRUST_CHANGE:
		# Speeding up pushes along the way it moves, braking against it; in the ship's frame
		# that is forward or back depending on whether it flies nose first.
		var nose_first := _velocity.dot(Vector2.from_angle(rotation)) >= 0.0
		_burn_push = signf(change) * (1.0 if nose_first else -1.0)
		_burn_left = THRUST_LINGER
	else:
		_burn_left = maxf(_burn_left - delta, 0.0)
	var burning := under_way and _burn_left > 0.0
	_thruster.emitting = burning
	if burning:
		var back := Vector2.LEFT if _burn_push > 0.0 else Vector2.RIGHT
		var jet := _thruster.process_material as ParticleProcessMaterial
		jet.direction = Vector3(back.x, back.y, 0.0)
		var power := maxf(exhaust_power(), 0.35)
		_thruster.amount_ratio = lerpf(0.25, 1.0, power)
		jet.initial_velocity_min = THRUSTER_MATERIAL.initial_velocity_min * power
		jet.initial_velocity_max = THRUSTER_MATERIAL.initial_velocity_max * power
		jet.scale_min = THRUSTER_MATERIAL.scale_min * lerpf(0.4, 1.0, power)
		jet.scale_max = THRUSTER_MATERIAL.scale_max * lerpf(0.4, 1.0, power)
	var turn := angle_difference(_last_rotation, rotation) / delta
	_last_rotation = rotation
	var turning := absf(turn) > SIDE_THRUST_TURN and phase != Phase.DOCKED
	_side_thruster.emitting = turning
	if turning:
		# As the pilot's: the jet on the side the nose turns from, blowing out the other way
		var side := -1.0 if turn < 0.0 else 1.0
		_side_thruster.position = Vector2(0.0, 7.0 * side) * HULL_SCALE
		(_side_thruster.process_material as ParticleProcessMaterial).direction = Vector3(0.0, -side, 0.0)


## How hard the jet burns, 0 to 1.
func exhaust_power() -> float:
	return clampf(_speed / FULL_EXHAUST_SPEED, 0.0, 1.0)


## One Sweep ring off the hull, as the pilot sends: its echoes aren't heard (`_sonar.heard`
## off), only the far ping itself.
func ping() -> void:
	_ping_in = _fx.randf_range(PING_GAP.x, PING_GAP.y)
	if _sonar and _sonar.is_inside_tree():
		_sonar.send(PING_STRENGTH)
		Sfx.play_at(&"ping", global_position, 0.0)  # the pilot's own ping, as a tap sounds


## How many rings it has in the air (tests).
func pings_in_air() -> int:
	return _sonar.ring_count() if _sonar else 0


## The fragments' colour: the crew member's own, lifted toward cream. (The pilot's take the
## piece's colour, but the crew mostly cut pieces no Sweep has lit, which are near black.)
func _cut_color() -> Color:
	return _color.lerp(Colors.CREAM, 0.45)


# --- Pinged by the pilot ----------------------------------------------------------------

## Where a Sweep has to reach to be heard here.
func sonar_point() -> Vector2:
	return global_position


## Any ring (SRV-7's dish too) passes over without a word...
func on_sonar_touched(_strength := 1.0, _clarity := -1.0) -> void:
	pass


## ...but the pilot's own Sweep gets one back: the next of this crew member's PINGED lines,
## unless somebody is talking, another ship has a lesson on, the crew answered one in the last
## PING_REPLY_GAP or the chatter is off.
func on_swept() -> void:
	if route == null or not is_inside_tree() or not CrewLines.PINGED.has(route.callsign):
		return
	if RobotRadio.crew_channel.is_active():
		return  # nobody talks over anybody
	if lesson_running(get_tree()) and (not in_lesson() or (lesson and lesson.step == CrewLesson.Step.PING_WAIT)):
		return  # a lesson is its giver's; and a ping she asked for is for the scrap
	if diagnostic_owed(get_tree()):
		return  # one thing at a time: nobody talks over the diagnostic
	var chatter := get_tree().get_first_node_in_group(&"crew_chatter")
	if chatter == null or not chatter.call("enabled"):
		return
	var now := Time.get_ticks_msec()
	if _last_reply_msec >= 0 and now - _last_reply_msec < int(PING_REPLY_GAP * 1000.0):
		return
	_last_reply_msec = now
	var lines: Array = CrewLines.PINGED[route.callsign]
	RobotRadio.crew(route.callsign, lines[_pings_answered % lines.size()])
	_pings_answered += 1


## Forget when the crew last answered (tests).
static func reset_ping_replies() -> void:
	_last_reply_msec = -1


func _draw() -> void:
	# Hull in the crew member's colours: the pilot's own cream ship is the bright one
	draw_colored_polygon(_scaled(HULL), Colors.CREAM_SOFT.lerp(_color, 0.35))
	draw_colored_polygon(_scaled(FLANK), _color.darkened(0.55))
	draw_colored_polygon(_scaled(STRIPE), _color)
	# Running light on the stripe: steady in flight, a slow blink docked, each ship at its own pace
	var blink := 1.8 + 0.9 * fposmod(route.callsign.hash() * 0.618034, 1.0)
	var lit := phase != Phase.DOCKED or fmod(_clock, blink) < blink * 0.5
	if lit:
		draw_circle(Vector2(-6.0, 3.6) * HULL_SCALE, 1.2, Colors.CREAM)


static func _scaled(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(p * HULL_SCALE)
	return out
