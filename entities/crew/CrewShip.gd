extends Node2D
class_name CrewShip

signal phase_changed(phase: Phase)
signal docked_home
signal reached_field
signal escort_done
signal gone_away

enum Phase { DOCKED, LEAVING, OUTBOUND, CUTTING, INBOUND, TURNING, BERTHING, AWAY, TOWING, UNLOADING, TEACHING, STANDING_OFF,
	FLANKING, HOLDING }

const ESCORT_LAG := 650.0
const ESCORT_RESUME := 380.0
const ESCORT_LAG_LINE_GAP := 20.0
const ESCORT_TRACK_RADIUS := 140.0
const ESCORT_NEIGHBOUR_REACH := 2200.0
const NEIGHBOUR_LABEL := &"READOUT_SCRAP"
const DEBRIS_LABEL := &"NAV_DEBRIS"
const LESSON_TAIL := 10.0
const SIGHT_RANGE := 700.0
const SIGHTS_MAX := 60.0
const SIGHTS_IN_VIEW := 1
const SIGHT_LINGER := 18.0
const RECALL_HASTE := 3.0
const LESSON_GAP := 170.0
const LESSON_UNSEEN := 1300.0
const LESSON_CLEAR := 650.0
const FOLLOW_GAP := 160.0
const FOLLOW_SPEED := 700.0
const FOLLOW_ACCEL := 320.0
const FLANK_SIDE := 140.0
const FLANK_SLACK := 60.0
const FLANK_WANDER_SIDE := 45.0
const FLANK_WANDER_AHEAD := 50.0
const FLANK_PACE_EASE := 1.1
const HOLD_SETTLE := 6.0
const ESCORT_BEAT := 0.3

const BERTH_SPEED := 42.0
const ACCEL := 90.0
const MIN_SPEED := 10.0
const TURN_RATE := 3.5
const TURN_DONE := 0.04
const BOB := 2.5
const BOB_RATE := 1.7
const DRIFT_SLACK := 8.0
const CUT_SLACK := 40.0
const HOVER_PULL := 2.5
const BAY_APPROACH := Vector2(-250.0, -600.0)
const BAY_LEAVE: Array[Vector2] = [Vector2(-250.0, -560.0), Vector2(60.0, -430.0)]
const TOW_PACE := 0.7
const UNLOAD_HOLD := 1.0
const SNAP_WIDEN: Array[float] = [1.0, 2.0, 4.0]
const PING_GAP := Vector2(14.0, 32.0)
const PING_STRENGTH := 1.0
const SIDE_THRUST_TURN := 0.35
const THRUST_CHANGE := 12.0
const THRUST_LINGER := 0.15
const PING_REPLY_GAP := 12.0
const THRUSTER_MATERIAL := preload("res://entities/Ship/fx/ThrusterMaterial.tres")
const SIDE_THRUSTER_MATERIAL := preload("res://entities/Ship/fx/SideThrusterMaterial.tres")

const EXHAUST_AMOUNT := 24
const EXHAUST_LIFE := 0.6
const FULL_EXHAUST_SPEED := 400.0

const HULL_SCALE := 1.1
const HULL := [Vector2(7.68, 5.0), Vector2(3.84, 7.0), Vector2(-9.6, 8.0), Vector2(-9.6, -8.0), Vector2(3.84, -7.0), Vector2(7.68, -5.0), Vector2(11.52, 0.0)]
const FLANK := [Vector2(-9.6, -1.0), Vector2(-11.06, 0.0), Vector2(-11.06, -8.0), Vector2(-9.6, -7.0), Vector2(3.69, -6.0), Vector2(7.37, -4.0), Vector2(3.69, -2.0)]
const STRIPE := [Vector2(-9.0, 2.0), Vector2(3.0, 2.0), Vector2(6.0, 3.6), Vector2(3.0, 5.2), Vector2(-9.0, 5.2)]
const NOSE := Vector2(11.52, 0.0)
const TAIL := Vector2(-10.5, 0.0)

var route: CrewRoute
var pilot: Node2D
var berth_position := Vector2.ZERO
var berth_rotation := 0.0
var exit_position := Vector2.ZERO
var frame := Transform2D.IDENTITY

var phase := Phase.DOCKED
var runs_done := 0
var recalled := false
var escorting := false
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
var _reserved: Array = []
var _escort_pending := false
var _tow: ScrapBlock = null
var _unload_left := 0.0
var lesson: CrewLesson = null
var _hit_in := 0.0
var _timing: HarvestTiming = null
var _strike_at := 0.0
var _tow_from := Transform2D.IDENTITY
var _clamped := 1.0
var _haul: Array[ScrapBlock] = []
var _haul_from: Array[Transform2D] = []
var _haul_clamped := 1.0
var _lesson_tail := 0.0
var _sights_left := 0.0
var _saying_sights := false
var _let_go := false
var _unloaded := false
var _since_lag_line := INF
var _start_line_owed := false
var _clock := 0.0
var _color := Colors.CREAM_SOFT
var _minimap_target: MinimapTarget = null
var shift := false
var flank_goal: Node2D = null
var flank_waiting := false
var _hold_point := Vector2.ZERO
var _hold_facing := 0.0
var _pilot_was := Vector2(NAN, NAN)
var _pace_kept := Vector2.ZERO
var _wander_t := 0.0
var _wander_phase := Vector4.ZERO

var _fx := RandomNumberGenerator.new()
var _thruster: GPUParticles2D
var _side_thruster: GPUParticles2D
var _torch: CutTorch
var _sonar: SonarPulse
var _ping_in := 0.0
var _last_rotation := 0.0
var _last_speed := 0.0
var _burn_left := 0.0
var _burn_push := 1.0
static var _last_reply_msec := -1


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
	EventBus.scrap_delivered.connect(_on_delivered)
	_register_minimap.call_deferred()


func _build_fx() -> void:
	_thruster = make_exhaust()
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
	# Godot freezes off-screen particles in place; clear them when re-entering view.
	var seen := VisibleOnScreenNotifier2D.new()
	seen.rect = Rect2(-100.0, -100.0, 200.0, 200.0)
	seen.screen_entered.connect(_clear_exhaust)
	add_child(seen)
	_torch = CutTorch.new()
	add_child(_torch)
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
	if is_cutting():
		Sfx.hold_at(&"beam", self, _timing.progress if _timing else 0.5)
	if _thruster and _thruster.emitting:
		Sfx.hold_at(&"thrust", self, 1.0)
	if _side_thruster and _side_thruster.emitting:
		Sfx.hold_at(&"jets", self)


func advance(delta: float) -> void:
	if route == null or delta <= 0.0:
		return
	if recalled:
		delta *= RECALL_HASTE
	_clock += delta
	_since_lag_line += delta
	_lesson_tail = maxf(_lesson_tail - delta, 0.0)
	if _start_line_owed and _morning_said():
		_start_line_owed = false
		if escorting:
			_say_start()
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


func _docked(delta: float) -> void:
	global_position = berth_position
	rotation = berth_rotation
	_velocity = Vector2.ZERO
	_speed = 0.0
	if recalled:
		return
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
		return
	if route.runs > 0 and runs_done >= route.runs:
		return
	_wait -= delta
	if _wait <= 0.0:
		_undock()


func _undock() -> void:
	_leg([berth_position, exit_position])
	_set_phase(Phase.LEAVING)


func _set_out() -> void:
	if recalled:
		_leg([exit_position, berth_position])
		_set_phase(Phase.BERTHING)
		return
	if route.flank and not shift:
		if flank_goal and is_instance_valid(flank_goal):
			_set_phase(Phase.FLANKING)
		else:
			_leg([exit_position, berth_position])
			_set_phase(Phase.BERTHING)
		return
	_fly_out(exit_position, Vector2.from_angle(berth_rotation))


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


func _arrive() -> void:
	ping()
	if escorting and route.lesson != &"":
		_start_lesson()
		return
	_cut_left = route.cut_time
	_timing = null
	_hit_in = CrewLesson.HIT_GAP
	if not escorting and route.snap_radius > 0.0 and target_scrap() == null:
		_head_home()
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


func _light_neighbour() -> void:
	# Check validity first: casting a freed object errors.
	var piece: ScrapNode = _neighbour as ScrapNode if is_instance_valid(_neighbour) else null
	if piece == null or piece.harvest_spent():
		piece = _fallback_neighbour()
		_neighbour = piece
	if piece and not piece.harvest_spent():
		if not piece.revealed:
			piece.reveal(true)
		NavSystem.track(NodeTrackingTarget.new(piece, Loc.t(DEBRIS_LABEL if piece is DebrisNode else NEIGHBOUR_LABEL), 80.0))


func _draw_up_neighbour(spot: Vector2) -> void:
	var piece := neighbour_scrap() as ScrapNode
	if piece == null or pilot == null or not is_instance_valid(pilot):
		return
	for at: Vector2 in [piece.global_position, spot]:
		if pilot.global_position.distance_to(at) < LESSON_UNSEEN:
			return
	piece.global_position = spot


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


static func flank_point(from: Vector2, pilot_at: Vector2, goal: Vector2) -> Vector2:
	if pilot_at.distance_to(goal) > from.distance_to(goal) + FLANK_SLACK:
		return from
	var ahead := pilot_at.direction_to(goal) if pilot_at.distance_to(goal) > 1.0 else Vector2.RIGHT
	var side := ahead.orthogonal()
	if (from - pilot_at).dot(side) < 0.0:
		side = -side
	return pilot_at + side * FLANK_SIDE


static func flank_wander(t: float, phase: Vector4) -> Vector2:
	var ahead := 0.65 * sin(t * 0.29 + phase.x) + 0.35 * sin(t * 0.77 + phase.y)
	var out := 0.6 * sin(t * 0.21 + phase.z) + 0.4 * sin(t * 0.67 + phase.w)
	return Vector2(ahead * FLANK_WANDER_AHEAD, out * FLANK_WANDER_SIDE)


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
			pass
		_:
			_set_phase(Phase.FLANKING)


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


func go_home() -> void:
	flank_goal = null
	flank_waiting = false
	if phase == Phase.FLANKING or phase == Phase.HOLDING:
		_head_home()


func is_flanking() -> bool:
	return phase == Phase.FLANKING


func is_holding() -> bool:
	return phase == Phase.HOLDING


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
	_hit_in = CrewLesson.HIT_GAP * 2.0
	lesson = CrewLesson.new(self, route.lesson)
	_set_phase(Phase.TEACHING)
	reached_field.emit()
	if _saying_sights:
		_sights_left = SIGHTS_MAX
		return
	_begin_lesson()


func _say_sights() -> void:
	if _saying_sights or not escorting or route.sight_lines.is_empty() or RobotRadio.has_seen(route.sight_key):
		return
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


func _is_home_body(body: Node) -> bool:
	var home := get_tree().get_first_node_in_group(&"space_stations")
	return home != null and body != null and (home.get("parent_planet") == body or home.get_parent() == body)


func _begin_lesson() -> void:
	_saying_sights = false
	_sights_left = 0.0
	var mine := target_scrap() as ScrapNode
	if mine and not mine.revealed:
		mine.reveal(true)
	lesson.start()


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


func _show_break(delta: float) -> void:
	var piece := target_scrap() as ScrapNode
	if piece == null or not _target_alive():
		_begin_turn()
		return
	if not _in_cut_reach():
		_timing = null
		return
	if _work(piece, delta):
		_begin_turn()


func _work(piece: ScrapNode, delta: float) -> bool:
	if _timing == null:
		_hit_in -= delta
		if _hit_in > 0.0:
			return false
		_timing = HarvestTiming.new(_fx)
		_strike_at = _timing.perfect_start()
	_timing.hold(delta)
	piece.sync_harvest_visual(_timing, self)
	if _timing.progress < _strike_at:
		return false
	_timing = null
	_hit_in = CrewLesson.HIT_GAP
	Sfx.play_at(&"hit_perfect", piece.global_position)
	if not piece.crew_hit():
		return false
	_fell(piece)
	return true


func _begin_turn() -> void:
	_untrack()
	_light_neighbour()
	lesson.go(CrewLesson.Step.BREAK_WAIT)


func _hover_by_target() -> void:
	var away := (global_position - target_position()).normalized()
	_hover_point = target_position() + (away if away != Vector2.ZERO else Vector2.LEFT) * _hover_off()


func _piece_gone() -> bool:
	var piece := neighbour_scrap() as ScrapNode
	return piece == null or not piece.is_in_group("resource_nodes") or piece.harvest_spent()


func _check_lost(delta: float) -> void:
	if lesson.retrying:
		if lesson.pilot_carries():
			lesson.resume()
		elif lesson.has_broken():
			if lesson.lost_block(delta):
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
	lagging = false
	_untrack()
	_lesson_tail = LESSON_TAIL
	_last_reply_msec = Time.get_ticks_msec()
	RobotRadio.crew_cut(route.callsign)
	RobotRadio.crew(route.callsign, CrewLines.LESSON[done])
	RobotRadio.crew(route.callsign, CrewLines.LESSON["CUT_MANUAL"])
	escort_done.emit()
	if phase == Phase.TEACHING:
		if _tow:
			_lead_home()
		elif _unloaded:
			_leave_bay()
		elif on_own():
			_go_again()
		else:
			_head_home()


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
	var gs := get_tree().get_first_node_in_group(&"game_state") as GameState
	if gs and gs.progress:
		gs.progress.flag(Progress.SALVAGE_TAUGHT)


func hauling() -> bool:
	return route != null and route.haul > 0 and not recalled and not escorting and not route.flank \
		and not (lesson and lesson.is_running())


func _wants_more() -> bool:
	return hauling() and hauled_blocks().size() < route.haul


func _next_haul() -> void:
	_target_node = null
	_timing = null
	_pick_target()
	if target_scrap() == null:
		_lead_home()
		return
	_hover_by_target()


func hauled_blocks() -> Array[ScrapBlock]:
	var out: Array[ScrapBlock] = []
	if _tow and is_instance_valid(_tow):
		out.append(_tow)
		for b in _haul:
			if is_instance_valid(b):
				out.append(b)
	return out


func on_own() -> bool:
	return route != null and route.lesson == CrewLesson.CUT and not escorting \
		and not (lesson and lesson.is_running()) and RobotRadio.has_seen(route.escort_key())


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


func _hover(delta: float) -> void:
	var target := target_position()
	var bob := Vector2(0.0, sin(_clock * BOB_RATE) * BOB).rotated(rotation)
	_follow_piece()
	var step := (_hover_point + bob - global_position) * (1.0 - exp(-HOVER_PULL * delta))
	global_position += step.limit_length(route.speed * delta)
	_velocity = Vector2.ZERO
	rotation = lerp_angle(rotation, (target - global_position).angle(), 1.0 - exp(-TURN_RATE * delta))


func _follow_piece() -> void:
	if not target_scrap() is ScrapNode:
		return
	if absf(_hover_point.distance_to(target_position()) - _hover_off()) > DRIFT_SLACK:
		_hover_by_target()


func _hover_off() -> float:
	var slab := target_scrap() as DebrisNode
	var shape := slab.get_node_or_null("CollisionShape2D") as CollisionShape2D if slab else null
	var circle := shape.shape as CircleShape2D if shape else null
	return route.hover_distance + (circle.radius * slab.scale.x if circle else 0.0) + _load_length()


func _load_length() -> float:
	if not hauling():
		return 0.0
	var length := 0.0
	for b in hauled_blocks():
		length += Freight.bounds(b.outline).size.x
	return length


func _in_cut_reach() -> bool:
	return global_position.distance_to(target_position()) <= _hover_off() + CUT_SLACK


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
		block.offer_lug(to_global(_stack_front()))
		_haul.append(block)
		_haul_from.append(block.global_transform)
		_haul_clamped = 0.0
		return
	block.offer_lug(global_position)
	_tow = block
	_tow_from = _tow.global_transform
	_clamped = 0.0


func _lead_home() -> void:
	var intake := _intake()
	if intake == null:
		_drop_tow()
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


func _bay_hover(intake: ScrapIntake) -> Vector2:
	var ahead := 0.0
	var load := hauled_blocks()
	if not load.is_empty():
		ahead = _stack_front().length() - Freight.bounds(load.back().outline).size.x * 0.5
	return intake.intake_point() - _bay_down(intake) * ahead


func _bay_down(intake: ScrapIntake) -> Vector2:
	return (intake.hatch_point() - intake.intake_point()).normalized()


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
			return
		_let_go = true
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
		_hover_point = (intake.get_parent() as Node2D).to_global(BAY_APPROACH)
		_target_point = intake.intake_point()
		_leg([global_position, _hover_point], Vector2.from_angle(rotation))
		_set_phase(Phase.STANDING_OFF)
		return
	_leave_bay()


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


func _carry_tow() -> void:
	if _tow == null:
		return
	if not is_instance_valid(_tow):
		_drop_tow()
		return
	var pose := Freight.clamped_pose(_tow.lug_position, _tow.lug_facing, NOSE)
	_tow.global_transform = _tow_from.interpolate_with(global_transform * pose, smoothstep(0.0, 1.0, _clamped))
	var front := pose * _tow.front_lug()
	for i in _haul.size():
		var b := _haul[i]
		if not is_instance_valid(b):
			continue
		var at := Freight.clamped_pose(b.lug_position, b.lug_facing, front)
		var k := _haul_clamped if i == _haul.size() - 1 else 1.0
		b.global_transform = _haul_from[i].interpolate_with(global_transform * at, smoothstep(0.0, 1.0, k))
		front = at * b.front_lug()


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


func _drop_tow() -> void:
	if _tow and is_instance_valid(_tow):
		_tow.queue_free()
	_tow = null
	for b in _haul:
		if is_instance_valid(b):
			b.queue_free()
	_clear_haul()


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
		Phase.OUTBOUND, Phase.CUTTING, Phase.TEACHING, Phase.TOWING, Phase.UNLOADING, Phase.STANDING_OFF, \
				Phase.FLANKING, Phase.HOLDING:
			_drop_tow()
			if _unloaded or phase == Phase.UNLOADING:
				_leave_bay()
			else:
				_head_home()


func put_home() -> void:
	_drop_tow()
	_velocity = Vector2.ZERO
	if phase != Phase.DOCKED:
		_dock()


func put_on_approach(part: float) -> void:
	if is_at_berth():
		return
	_drop_tow()
	_target_node = null
	_unloaded = false
	_leg([exit_position, berth_position])
	_travelled = _curve.get_baked_length() * clampf(part, 0.0, 1.0)
	global_position = _curve.sample_baked(_travelled, true)
	rotation = berth_rotation
	_speed = BERTH_SPEED
	_last_speed = _speed
	_last_rotation = rotation
	_velocity = Vector2.ZERO
	_clear_exhaust()
	_set_phase(Phase.BERTHING)


func release() -> void:
	recalled = false
	_wait = route.dock_time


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


func is_home() -> bool:
	return phase == Phase.DOCKED and (recalled or (route.runs > 0 and runs_done >= route.runs))


func is_docked() -> bool:
	return phase == Phase.DOCKED


func is_at_berth() -> bool:
	return phase in [Phase.DOCKED, Phase.LEAVING, Phase.TURNING, Phase.BERTHING]


func callsign() -> String:
	return route.callsign if route else ""


func target_position() -> Vector2:
	if _target_node and is_instance_valid(_target_node):
		return _target_node.global_position
	return _target_point


func target_scrap() -> Node2D:
	return _target_node if _target_node and is_instance_valid(_target_node) else null


func neighbour_scrap() -> Node2D:
	return _neighbour if _neighbour and is_instance_valid(_neighbour) else null


func assign_target(node: Node2D) -> void:
	_target_node = node


func _target_alive() -> bool:
	if _target_node == null:
		return true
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
	var claimed := _claimed()
	for reach in SNAP_WIDEN:
		_target_node = nearest_scrap(get_tree(), field, route.snap_radius * reach, claimed, escorting or hauling(), _wants_debris())
		if _target_node:
			return


func claims() -> Array:
	var out := []
	if target_scrap():
		out.append(target_scrap())
	if neighbour_scrap():
		out.append(neighbour_scrap())
	out.append_array(reserved_pair())
	return out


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


func _still_pairs(piece: Variant) -> bool:
	return is_instance_valid(piece) and cuttable(piece, _wants_debris()) and not (piece as ScrapNode).is_trophy \
		and (piece as Node2D).global_position.distance_to(frame * route.field) <= route.snap_radius


func _claimed() -> Array:
	var out := []
	for s in get_tree().get_nodes_in_group(&"crew_ships"):
		if s != self and s is CrewShip:
			out.append_array((s as CrewShip).claims())
	return out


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


static func workable(node: Node) -> bool:
	var scrap := node as ScrapNode
	if scrap == null or not is_instance_valid(scrap) or not scrap.is_inside_tree():
		return false
	if not scrap.is_in_group("resource_nodes") or scrap.harvest_spent() or scrap.is_harvesting():
		return false
	if scrap.untouchable:
		return false
	return scrap.get_script() == ScrapNode


func _wants_debris() -> bool:
	return route != null and route.lesson == CrewLesson.CUT


static func cuttable(node: Node, debris: bool) -> bool:
	if not debris:
		return workable(node)
	var slab := node as DebrisNode
	return slab != null and slab.is_inside_tree() and slab.is_in_group("resource_nodes") \
		and not slab.harvest_spent() and not slab.is_harvesting() and not slab.untouchable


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


static func diagnostic_owed(tree: SceneTree) -> bool:
	var log := tree.get_first_node_in_group(&"boot_log")
	return log != null and log.call("is_owed")

func _pilot_off_berth() -> bool:
	if pilot == null or not is_instance_valid(pilot) or not pilot.is_inside_tree():
		return false
	if diagnostic_owed(get_tree()):
		return false
	if pilot.has_method("docked_port"):
		return pilot.call("docked_port") == null
	return true


func _morning_said() -> bool:
	var chatter := get_tree().get_first_node_in_group(&"crew_chatter")
	if chatter and (int(chatter.get("morning_owed")) >= 0 or chatter.get("towed_owed")):
		return false
	return not RobotRadio.crew_channel.is_active()


func _start_escort() -> void:
	if route.escort_start_line != "":
		if _morning_said():
			_say_start()
		else:
			_start_line_owed = true
	NavSystem.track(NodeTrackingTarget.new(self, route.callsign, ESCORT_TRACK_RADIUS))


func _say_start() -> void:
	RobotRadio.crew(route.callsign, route.escort_start_line)


func _untrack() -> void:
	var target := NavSystem.get_target() if NavSystem.player_tracker else null
	if target is NodeTrackingTarget and (target as NodeTrackingTarget).node == self:
		NavSystem.clear()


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


func speed() -> float:
	return _velocity.length()


func fx_rng() -> RandomNumberGenerator:
	return _fx


func is_cutting() -> bool:
	if not _in_cut_reach():
		return false
	if phase == Phase.CUTTING and not on_own():
		return true
	return _timing != null


func _tick_fx(delta: float) -> void:
	_tick_engine(delta)
	if is_cutting() and _timing == null and _torch:
		_torch.aim(self, target_position(), target_position())
	if phase in [Phase.OUTBOUND, Phase.CUTTING, Phase.INBOUND]:
		_ping_in -= delta
		if _ping_in <= 0.0:
			ping()


func _tick_engine(delta: float) -> void:
	if _thruster == null:
		return
	var change := (_speed - _last_speed) / delta if delta > 0.0 else 0.0
	_last_speed = _speed
	var under_way := phase in [Phase.LEAVING, Phase.OUTBOUND, Phase.INBOUND, Phase.BERTHING, Phase.AWAY, Phase.TOWING, Phase.STANDING_OFF,
		Phase.FLANKING, Phase.HOLDING]
	if under_way and absf(change) > THRUST_CHANGE:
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
		var side := -1.0 if turn < 0.0 else 1.0
		_side_thruster.position = Vector2(0.0, 7.0 * side) * HULL_SCALE
		(_side_thruster.process_material as ParticleProcessMaterial).direction = Vector3(0.0, -side, 0.0)


func exhaust_power() -> float:
	return clampf(_speed / FULL_EXHAUST_SPEED, 0.0, 1.0)


func ping() -> void:
	_ping_in = _fx.randf_range(PING_GAP.x, PING_GAP.y)
	if _sonar and _sonar.is_inside_tree():
		_sonar.send(PING_STRENGTH)
		Sfx.play_at(&"ping", global_position, 0.0)


func pings_in_air() -> int:
	return _sonar.ring_count() if _sonar else 0


func sonar_point() -> Vector2:
	return global_position


func on_sonar_touched(_strength := 1.0, _clarity := -1.0) -> void:
	pass


func on_swept() -> void:
	if route == null or not is_inside_tree() or not CrewLines.PINGED.has(route.callsign):
		return
	if RobotRadio.crew_channel.is_active():
		return
	if lesson_running(get_tree()) and not in_lesson():
		return
	if diagnostic_owed(get_tree()):
		return
	var chatter := get_tree().get_first_node_in_group(&"crew_chatter")
	if chatter == null or not chatter.call("enabled"):
		return
	var now := Time.get_ticks_msec()
	if _last_reply_msec >= 0 and now - _last_reply_msec < int(PING_REPLY_GAP * 1000.0):
		return
	var text: Variant = CrewLines.take_unseen("ping_" + route.callsign.to_lower(), CrewLines.PINGED[route.callsign])
	if text == null:
		return
	_last_reply_msec = now
	RobotRadio.crew(route.callsign, text)


static func reset_ping_replies() -> void:
	_last_reply_msec = -1


func _draw() -> void:
	var blink := 1.8 + 0.9 * fposmod(route.callsign.hash() * 0.618034, 1.0)
	draw_hull(self, _color, phase != Phase.DOCKED or fmod(_clock, blink) < blink * 0.5)


static func draw_hull(canvas: CanvasItem, color: Color, lit: bool) -> void:
	canvas.draw_colored_polygon(_scaled(HULL), Colors.CREAM_SOFT.lerp(color, 0.35))
	canvas.draw_colored_polygon(_scaled(FLANK), color.darkened(0.55))
	canvas.draw_colored_polygon(_scaled(STRIPE), color)
	if lit:
		canvas.draw_circle(Vector2(-6.0, 3.6) * HULL_SCALE, 1.2, Colors.CREAM)


static func make_exhaust() -> GPUParticles2D:
	var p := GPUParticles2D.new()
	p.name = "ThrusterParticles"
	p.position = TAIL * HULL_SCALE + Vector2(-3.0, 0.0)
	p.amount = EXHAUST_AMOUNT
	p.lifetime = EXHAUST_LIFE
	p.emitting = false
	p.process_material = THRUSTER_MATERIAL.duplicate()
	p.show_behind_parent = true
	return p


static func _scaled(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(p * HULL_SCALE)
	return out
