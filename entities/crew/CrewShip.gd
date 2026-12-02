extends Node2D
class_name CrewShip

## One of SR-7's crew out on shift: a scripted ghost flying its CrewRoute. It undocks from
## its berth, flies out to a scrap field, pings, hovers off a piece and cuts it, flies home
## and backs into its berth, and goes again after a spell docked.
##
## A ghost, not a ship: a plain Node2D moved along a curve, with no body, no area and no
## collision, so the pilot flies straight through it; no ship physics, no fuel, no cell. Its
## cut only looks at a ScrapNode (the piece's position, and whether it is still there): it
## never changes the piece, takes part in no harvest rule and drops nothing.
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
## falls ESCORT_LAG behind and goes on once they are within ESCORT_RESUME, and over the
## scrap teaches them to ping (TEACHING: waits for their Sweep, CrewRoute.ping_line), says its arrival line, lights the piece next to its own (ScrapNode.reveal) for the
## pilot to cut and hands the tracker over to it. Done once a save (RobotRadio's show-once
## flag, CrewRoute.escort_key).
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

enum Phase { DOCKED, LEAVING, OUTBOUND, CUTTING, INBOUND, TURNING, BERTHING, AWAY, TOWING, UNLOADING, TEACHING }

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
## The ping lesson (CrewRoute.ping_line): a ping counts this near her (px), and after this
## long without one (s) she goes on anyway.
const PING_LESSON_RANGE := ESCORT_LAG
const PING_LESSON_TIMEOUT := 45.0
## The beat between the pilot undocking and the escort moving off (s).
const ESCORT_BEAT := 1.2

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
## A towing run (CrewRoute.tows), in SR-7's own frame: where the tow comes in over the
## station, where it hovers above the cargo bay (nose down, its block on the bay's catch
## point), and the way round the dock arm to its exit after.
const BAY_APPROACH := Vector2(460.0, -820.0)
const BAY_LEAVE: Array[Vector2] = [Vector2(460.0, -700.0), Vector2(720.0, -150.0), Vector2(640.0, 300.0)]
## Towing cruise, as a share of the route's speed: a load on the nose.
const TOW_PACE := 0.7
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
## The fewest seconds between two crew replies to the pilot's pings (any ship).
const PING_REPLY_GAP := 12.0
const THRUSTER_MATERIAL := preload("res://entities/Ship/fx/ThrusterMaterial.tres")
const SIDE_THRUSTER_MATERIAL := preload("res://entities/Ship/fx/SideThrusterMaterial.tres")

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
var _lesson_left := 0.0
var _let_go := false
var _since_lag_line := INF
var _clock := 0.0
var _color := Colors.CREAM_SOFT
var _minimap_target: MinimapTarget = null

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
	# Over the scrap it cuts (its beam ends on the piece) and SR-7's art, under the pilot (2)
	z_index = 1


func _ready() -> void:
	_fx.seed = hash(route.callsign if route else "crew")
	_clock = _fx.randf() * TAU
	_color = CrewChannel.callsign_color(route.callsign) if route else Colors.CREAM_SOFT
	global_position = berth_position
	rotation = berth_rotation
	_wait = route.start_delay if route else 0.0
	_escort_pending = route != null and route.escort and not RobotRadio.has_seen(route.escort_key())
	_last_rotation = rotation
	_ping_in = _fx.randf_range(PING_GAP.x, PING_GAP.y)
	_build_fx()
	add_to_group(&"sonar_listeners")
	EventBus.sonar_pulsed.connect(_on_sonar_pulsed)
	_register_minimap.call_deferred()


## The pilot's own engine and Sweep, fitted to this hull.
func _build_fx() -> void:
	_thruster = GPUParticles2D.new()
	_thruster.name = "ThrusterParticles"
	_thruster.position = TAIL * HULL_SCALE + Vector2(-3.0, 0.0)
	_thruster.amount = 50
	_thruster.lifetime = 1.5
	_thruster.emitting = false
	_thruster.process_material = THRUSTER_MATERIAL.duplicate()
	_thruster.show_behind_parent = true
	add_child(_thruster)
	_side_thruster = GPUParticles2D.new()
	_side_thruster.name = "SideThrusterParticles"
	_side_thruster.amount = 10
	_side_thruster.emitting = false
	_side_thruster.process_material = SIDE_THRUSTER_MATERIAL.duplicate()
	_side_thruster.show_behind_parent = true
	add_child(_side_thruster)
	_arc_root = Node2D.new()
	_arc_root.name = "CutArcs"
	_arc_root.top_level = true
	add_child(_arc_root)
	_sonar = SonarPulse.new()
	_sonar.name = "SonarPulse"
	_sonar.sweep = false
	_sonar.heard = false
	add_child(_sonar)


func _exit_tree() -> void:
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


## One step of the ship's day (`delta` seconds). _process runs it; tests step it by hand.
func advance(delta: float) -> void:
	if route == null or delta <= 0.0:
		return
	_clock += delta
	_since_lag_line += delta
	match phase:
		Phase.DOCKED:
			_docked(delta)
		Phase.LEAVING:
			rotation = berth_rotation
			if _fly(delta, BERTH_SPEED, false):
				_set_out()
		Phase.OUTBOUND:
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
			if _fly(delta, route.speed * TOW_PACE, true):
				_unload_left = UNLOAD_HOLD
				_let_go = false
				_set_phase(Phase.UNLOADING)
		Phase.UNLOADING:
			_unloading(delta)
		Phase.TEACHING:
			_teaching(delta)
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
	if _escort_pending:
		if not _pilot_undocked():
			_wait = maxf(_wait, ESCORT_BEAT)
			return
		_wait -= delta
		if _wait <= 0.0:
			_escort_pending = false
			escorting = true
			_start_escort()
			_undock()
		return
	if route.runs > 0 and runs_done >= route.runs:
		return
	_wait -= delta
	if _wait <= 0.0:
		_undock()


func _undock() -> void:
	_leg([berth_position, exit_position])
	_set_phase(Phase.LEAVING)


## Out of the berth: pick the scrap, and fly out to hover off it.
func _set_out() -> void:
	if recalled:
		_leg([exit_position, berth_position])
		_set_phase(Phase.BERTHING)
		return
	_pick_target()
	var points: Array = [exit_position]
	for p in route.via:
		points.append(frame * p)
	var from: Vector2 = points[-1]
	var target := target_position()
	var toward := (target - from).normalized() if from.distance_to(target) > 1.0 else Vector2.RIGHT
	_hover_point = target - toward * route.hover_distance
	points.append(_hover_point)
	_leg(points, Vector2.from_angle(berth_rotation))
	_set_phase(Phase.OUTBOUND)


func _arrive() -> void:
	# A ping over the field before the cut, as the pilot would
	ping()
	if escorting and route.ping_line != "":
		lagging = false
		_lesson_left = PING_LESSON_TIMEOUT
		RobotRadio.crew(route.callsign, route.ping_line)
		_set_phase(Phase.TEACHING)
		return
	_start_cutting()


## Waiting over the scrap for the pilot's ping.
func _teaching(delta: float) -> void:
	_hover(delta)
	_lesson_left -= delta
	if _lesson_left <= 0.0:
		ping()  # no ping came: hers does for both
		_end_lesson()


func _end_lesson() -> void:
	# Nobody answers the lesson's own ping
	_last_reply_msec = Time.get_ticks_msec()
	_start_cutting()


## The pilot's Sweep (EventBus.sonar_pulsed, which SR-7's dish sends too).
func _on_sonar_pulsed(origin: Vector2) -> void:
	if phase != Phase.TEACHING or pilot == null or not is_instance_valid(pilot):
		return
	if origin.distance_to(pilot.global_position) > 60.0 \
			or origin.distance_to(global_position) > PING_LESSON_RANGE:
		return
	if route.ping_done_line != "":
		RobotRadio.crew(route.callsign, route.ping_done_line)
	_end_lesson()


func _start_cutting() -> void:
	_cut_left = route.cut_time
	_arc_in = 0.0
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
		# The pilot may have felled it on the way out: never cast a freed object.
		var piece: ScrapNode = _neighbour as ScrapNode if is_instance_valid(_neighbour) else null
		if piece == null or piece.harvest_spent():
			piece = _fallback_neighbour()
			_neighbour = piece
		if piece and not piece.harvest_spent():
			if not piece.revealed:
				piece.reveal(true)
			NavSystem.track(NodeTrackingTarget.new(piece, NEIGHBOUR_LABEL, 80.0))
		RobotRadio.mark_seen(route.escort_key())
		escort_done.emit()


func _cutting(delta: float) -> void:
	_hover(delta)
	_cut_left -= delta
	if _cut_left <= 0.0 and route.tows and not recalled and _target_alive() and target_scrap() is ScrapNode:
		_fell_and_tow()
	elif _cut_left <= 0.0 or not _target_alive() or recalled:
		_head_home()


## Off the piece, bobbing, nose on it.
func _hover(delta: float) -> void:
	var target := target_position()
	var bob := Vector2(0.0, sin(_clock * BOB_RATE) * BOB).rotated(rotation)
	global_position = _hover_point + bob
	_velocity = Vector2.ZERO
	rotation = lerp_angle(rotation, (target - global_position).angle(), 1.0 - exp(-TURN_RATE * delta))


## The cut is done on a towing run: the piece falls into a block, which goes on the nose,
## and the ship heads for SR-7's cargo bay with it.
func _fell_and_tow() -> void:
	var piece := target_scrap() as ScrapNode
	var intake := _intake()
	if intake == null:
		_head_home()
		return
	var world := get_parent()
	var ship := get_tree().get_first_node_in_group(&"ship") as Node
	if ship and ship.get_parent():
		world = ship.get_parent()
	_tow = piece.fell_by_crew(world)
	_target_node = null
	_tow.remove_from_group(&"freight")
	_tow.remove_from_group(&"sonar_listeners")
	_tow.add_to_group(ScrapIntake.CREW_TOW)
	_tow.freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
	_tow.freeze = true
	_tow.collision_layer = 0
	_tow.collision_mask = 0
	_carry_tow()
	if route.tow_line != "":
		RobotRadio.crew(route.callsign, route.tow_line)
	var station := intake.get_parent() as Node2D
	var points: Array = [global_position]
	for i in range(route.via.size() - 1, -1, -1):
		points.append(frame * route.via[i])
	points.append(station.to_global(BAY_APPROACH))
	points.append(_bay_hover(intake))
	_leg(points, Vector2.from_angle(rotation))
	_set_phase(Phase.TOWING)


## Where the ship hovers to let go into the bay: nose straight down the beam, its block's
## centre on the catch point.
func _bay_hover(intake: ScrapIntake) -> Vector2:
	var ahead := 0.0
	if _tow and is_instance_valid(_tow):
		ahead = Freight.clamped_pose(_tow.lug_position, _tow.lug_facing, NOSE).origin.length()
	return intake.intake_point() - _bay_down(intake) * ahead


func _bay_down(intake: ScrapIntake) -> Vector2:
	return (intake.hatch_point() - intake.intake_point()).normalized()


## Over the bay: the nose comes round to point down the beam, the block goes, the ship holds
## while the beam takes it, then goes home round the dock arm.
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
		_let_go = true
		if _tow and is_instance_valid(_tow):
			intake.take_crew(_tow)
		_tow = null
	_unload_left -= delta
	if _unload_left > 0.0:
		return
	var station := intake.get_parent() as Node2D
	var points: Array = [global_position]
	for p in BAY_LEAVE:
		points.append(station.to_global(p))
	points.append(exit_position)
	_leg(points, Vector2.from_angle(rotation))
	_set_phase(Phase.INBOUND)


## The towed block rides the nose, clamped at its Lug as the pilot's would be.
func _carry_tow() -> void:
	if _tow == null:
		return
	if not is_instance_valid(_tow):
		_tow = null
		return
	_tow.global_transform = global_transform * Freight.clamped_pose(_tow.lug_position, _tow.lug_facing, NOSE)


## The tow is given up (the station gone, the ship cleared): the block goes with it.
func _drop_tow() -> void:
	if _tow and is_instance_valid(_tow):
		_tow.queue_free()
	_tow = null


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
	_escort_pending = false
	if escorting:
		escorting = false
		_untrack()
	match phase:
		Phase.OUTBOUND, Phase.CUTTING, Phase.TEACHING:
			_head_home()


## Back to the loop after a recall: the next run goes after `dock_time`.
func release() -> void:
	recalled = false
	_wait = route.dock_time


## Fly to `world_point` (via the exit if docked) and be gone: `gone_away`, then freed.
func send_away(world_point: Vector2) -> void:
	recalled = false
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
		_target_node = nearest_scrap(get_tree(), field, route.snap_radius * reach, claimed)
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
	if _reserved.size() == 2 and workable(_reserved[0]) and workable(_reserved[1]):
		return _reserved
	var taken := []
	for s in get_tree().get_nodes_in_group(&"crew_ships"):
		if s != self and s is CrewShip:
			var other := s as CrewShip
			for n in [other.target_scrap(), other.neighbour_scrap()]:
				if n:
					taken.append(n)
	_reserved = escort_pair(get_tree(), frame * route.field, route.snap_radius, taken)
	return _reserved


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
	var piece := nearest_scrap(get_tree(), near, reach, mine + _claimed())
	if piece == null:
		piece = nearest_scrap(get_tree(), near, reach, mine)
	return piece


## Whether `node` is scrap a crew beam can be on: plain scrap (not a container or a
## derelict), live in the world, not being cut by the pilot, not spent.
static func workable(node: Node) -> bool:
	var scrap := node as ScrapNode
	if scrap == null or not is_instance_valid(scrap) or not scrap.is_inside_tree():
		return false
	if not scrap.is_in_group("resource_nodes") or scrap.harvest_spent() or scrap.is_harvesting():
		return false
	return scrap.get_script() == ScrapNode


## The workable scrap nearest `point` within `radius`, skipping `exclude`; null if none.
static func nearest_scrap(tree: SceneTree, point: Vector2, radius: float, exclude: Array = []) -> ScrapNode:
	var best: ScrapNode = null
	var best_d := radius * radius
	for n in tree.get_nodes_in_group("resource_nodes"):
		if n in exclude or not workable(n):
			continue
		var d := (n as Node2D).global_position.distance_squared_to(point)
		if d <= best_d:
			best_d = d
			best = n as ScrapNode
	return best


## [the escort's piece, the pilot's piece next to it] near `point`: the pair that is closest
## to the point and to each other (the pilot's within ESCORT_NEIGHBOUR_REACH). Empty if no
## two pieces make a pair; then the escort cuts the nearest piece alone.
static func escort_pair(tree: SceneTree, point: Vector2, radius: float, exclude: Array = []) -> Array:
	var pieces: Array[ScrapNode] = []
	for n in tree.get_nodes_in_group("resource_nodes"):
		if not n in exclude and workable(n) and (n as Node2D).global_position.distance_to(point) <= radius:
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
## keep off the channel and Dalla keeps her berth until it passes. Read through the group,
## so nothing here names BootLog.
static func diagnostic_owed(tree: SceneTree) -> bool:
	var log := tree.get_first_node_in_group(&"boot_log")
	return log != null and log.call("is_owed")

## Off the berth, through the ship's manual diagnostic (BootLog), and the crew channel
## quiet: the escort is the next thing that happens, never on top of either.
func _pilot_undocked() -> bool:
	if pilot == null or not is_instance_valid(pilot) or not pilot.is_inside_tree():
		return false
	if diagnostic_owed(get_tree()):
		return false
	if RobotRadio.crew_channel.is_active():
		return false  # the morning's talk finishes before she says hers
	if pilot.has_method("docked_port"):
		return pilot.call("docked_port") == null
	return true


func _start_escort() -> void:
	if route.escort_start_line != "":
		RobotRadio.crew(route.callsign, route.escort_start_line)
	NavSystem.track(NodeTrackingTarget.new(self, route.callsign, ESCORT_TRACK_RADIUS))


func _untrack() -> void:
	var target := NavSystem.get_target() if NavSystem.player_tracker else null
	if target is NodeTrackingTarget and (target as NodeTrackingTarget).node == self:
		NavSystem.clear()


## The escort's pace: the route's speed, or a hold while the pilot is too far behind.
func _outbound_cruise() -> float:
	if not escorting:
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
	return phase == Phase.CUTTING


func _tick_fx(delta: float) -> void:
	_tick_engine(delta)
	if is_cutting() and _arc_root:
		_arc_root.global_position = target_position()
		_arc_in -= delta
		if _arc_in <= 0.0:
			_arc_in = _fx.randf_range(ARC_GAP.x, ARC_GAP.y)
			var me: WeakRef = weakref(self)
			SparkleParticles.spawn_arc(_arc_root, func(): return me.get_ref(), _cut_color())
	if phase in [Phase.OUTBOUND, Phase.CUTTING, Phase.INBOUND]:
		_ping_in -= delta
		if _ping_in <= 0.0:
			ping()


## The main thruster while it is under way (backwards into the berth: the reverse jet, as
## the pilot's), and a side jet while the nose swings round.
func _tick_engine(delta: float) -> void:
	if _thruster == null:
		return
	var moving := phase in [Phase.LEAVING, Phase.OUTBOUND, Phase.INBOUND, Phase.BERTHING, Phase.AWAY, Phase.TOWING] and _speed > 4.0
	_thruster.emitting = moving
	if moving:
		var back := Vector2.RIGHT if phase == Phase.BERTHING and _velocity.dot(Vector2.from_angle(rotation)) < 0.0 else Vector2.LEFT
		(_thruster.process_material as ParticleProcessMaterial).direction = Vector3(back.x, back.y, 0.0)
	var turn := angle_difference(_last_rotation, rotation) / delta
	_last_rotation = rotation
	var turning := absf(turn) > SIDE_THRUST_TURN and phase != Phase.DOCKED
	_side_thruster.emitting = turning
	if turning:
		# As the pilot's: the jet on the side the nose turns from, blowing out the other way
		var side := -1.0 if turn < 0.0 else 1.0
		_side_thruster.position = Vector2(0.0, 7.0 * side) * HULL_SCALE
		(_side_thruster.process_material as ParticleProcessMaterial).direction = Vector3(0.0, -side, 0.0)


## One Sweep ring off the hull, as the pilot sends: seen, not heard (`_sonar.heard` off).
func ping() -> void:
	_ping_in = _fx.randf_range(PING_GAP.x, PING_GAP.y)
	if _sonar and _sonar.is_inside_tree():
		_sonar.send(PING_STRENGTH)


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


## Any ring (SR-7's dish too) passes over without a word...
func on_sonar_touched(_strength := 1.0, _clarity := -1.0) -> void:
	pass


## ...but the pilot's own Sweep gets one back: the next of this crew member's PINGED lines,
## unless the crew answered one in the last PING_REPLY_GAP or the chatter is off.
func on_swept() -> void:
	if route == null or not is_inside_tree() or not CrewLines.PINGED.has(route.callsign):
		return
	if phase == Phase.TEACHING:
		return  # her lesson's own lines answer it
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
	# Running light on the stripe: steady in flight, a slow blink docked
	var lit := phase != Phase.DOCKED or fmod(_clock, 2.0) < 1.0
	if lit:
		draw_circle(Vector2(-6.0, 3.6) * HULL_SCALE, 1.2, Colors.CREAM)


static func _scaled(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(p * HULL_SCALE)
	return out
