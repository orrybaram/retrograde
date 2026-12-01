extends Node2D
class_name CrewShip

## One of SR-7's crew out on shift: a scripted ghost flying its CrewRoute. It undocks from
## its berth, flies out to a scrap field, hovers off a piece and runs a cutting beam at it,
## flies home and backs into its berth, and goes again after a spell docked.
##
## A ghost, not a ship: a plain Node2D moved along a curve, with no body, no area and no
## collision, so the pilot flies straight through it; no ship physics, no fuel, no cell. Its
## beam only looks at a ScrapNode (the piece's position, and whether it is still there): it
## never changes the piece, takes part in no harvest rule and drops nothing. Everything it
## shows (thruster flicker, beam flicker, sparks, the hover's bob) rolls on its own
## RandomNumberGenerator, never RNG.rng.
##
## An escort route (CrewRoute.escort) leads the pilot out on its first run: it waits docked
## until the pilot undocks, says its line, is tracked on the HUD, holds whenever the pilot
## falls ESCORT_LAG behind and goes on once they are within ESCORT_RESUME, and over the
## scrap says its arrival line, lights the piece next to its own (ScrapNode.reveal) for the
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

enum Phase { DOCKED, LEAVING, OUTBOUND, CUTTING, INBOUND, TURNING, BERTHING, AWAY }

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
## Sparks off the cut: per second, lifetime (s), speed range (px/s).
const SPARK_RATE := 40.0
const SPARK_LIFE := 0.45
const SPARK_SPEED := Vector2(40.0, 120.0)
const MAX_SPARKS := 40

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
var _since_lag_line := INF
var _clock := 0.0
var _color := Colors.CREAM_SOFT
var _minimap_target: MinimapTarget = null

## Effects only (thruster, beam, sparks, bob): never RNG.rng.
var _fx := RandomNumberGenerator.new()
var _sparks: Array[Dictionary] = []
var _flame := 0.0
var _beam_width := 1.0
var _beam_alpha := 1.0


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
	_register_minimap.call_deferred()


func _exit_tree() -> void:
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
	_cut_left = route.cut_time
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
	var target := target_position()
	var bob := Vector2(0.0, sin(_clock * BOB_RATE) * BOB).rotated(rotation)
	global_position = _hover_point + bob
	_velocity = Vector2.ZERO
	rotation = lerp_angle(rotation, (target - global_position).angle(), 1.0 - exp(-TURN_RATE * delta))
	_cut_left -= delta
	if _cut_left <= 0.0 or not _target_alive() or recalled:
		_head_home()


func _head_home() -> void:
	_sparks.clear()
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
		Phase.OUTBOUND, Phase.CUTTING:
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
	_target_node = nearest_scrap(get_tree(), field, route.snap_radius, _claimed())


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

func _pilot_undocked() -> bool:
	if pilot == null or not is_instance_valid(pilot) or not pilot.is_inside_tree():
		return false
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
	var thrusting := phase in [Phase.LEAVING, Phase.OUTBOUND, Phase.INBOUND, Phase.AWAY] and _speed > 4.0
	var want := 0.0
	if thrusting:
		want = 0.45 + clampf(_speed / maxf(route.speed, 1.0), 0.0, 1.0) * 0.55
	elif phase == Phase.BERTHING:
		want = 0.25
	_flame = move_toward(_flame, want, delta * 3.0)
	if is_cutting():
		_beam_width = 0.8 + _fx.randf() * 0.9
		_beam_alpha = 0.65 + _fx.randf() * 0.35
		var spawn := SPARK_RATE * delta
		while spawn > 0.0 and _sparks.size() < MAX_SPARKS:
			if spawn < 1.0 and _fx.randf() > spawn:
				break
			spawn -= 1.0
			var back := (global_position - target_position()).normalized()
			var dir := back.rotated(_fx.randf_range(-1.4, 1.4))
			_sparks.append({
				"p": target_position(),
				"v": dir * _fx.randf_range(SPARK_SPEED.x, SPARK_SPEED.y),
				"life": SPARK_LIFE * _fx.randf_range(0.5, 1.0),
			})
	for i in range(_sparks.size() - 1, -1, -1):
		var s: Dictionary = _sparks[i]
		s["life"] -= delta
		if s["life"] <= 0.0:
			_sparks.remove_at(i)
			continue
		s["p"] += s["v"] * delta
		s["v"] *= 0.94


func _draw() -> void:
	# Beam and sparks under the hull
	if is_cutting():
		var nose := NOSE * HULL_SCALE
		var end := to_local(target_position())
		var hot := _color.lerp(Colors.CREAM, 0.6)
		draw_line(nose, end, Color(_color, 0.45 * _beam_alpha), 5.0 + _beam_width * 3.0)
		draw_line(nose, end, Color(hot, _beam_alpha), 2.0 + _beam_width * 1.5)
		draw_line(nose, end, Color(Colors.CREAM, _beam_alpha), 1.0 + _beam_width * 0.5)
		draw_circle(end, 10.0 + _beam_width * 2.5, Color(_color, 0.25 * _beam_alpha))
		draw_circle(end, 5.0 + _beam_width * 1.5, Color(hot, 0.75 * _beam_alpha))
		draw_circle(end, 2.5 + _beam_width, Color(Colors.CREAM, _beam_alpha))
		for s in _sparks:
			var t: float = clampf(s["life"] / SPARK_LIFE, 0.0, 1.0)
			var p := to_local(s["p"])
			var tail := to_local(s["p"] - s["v"] * 0.1)
			draw_line(tail, p, Color(Colors.YELLOW.lerp(_color, 1.0 - t), 0.6 + 0.4 * t), 2.5)
	# Thruster
	if _flame > 0.02:
		var reach := (5.0 + 11.0 * _flame) * (0.75 + _fx.randf() * 0.5)
		var tail := TAIL * HULL_SCALE
		var flame := PackedVector2Array([tail + Vector2(0, -3.0), tail + Vector2(-reach, 0), tail + Vector2(0, 3.0)])
		draw_colored_polygon(flame, Color(Colors.ORANGE, 0.85))
		var core := PackedVector2Array([tail + Vector2(0, -1.6), tail + Vector2(-reach * 0.6, 0), tail + Vector2(0, 1.6)])
		draw_colored_polygon(core, Color(Colors.YELLOW, 0.95))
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
