extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## The prologue's crew ships (#261): CrewShip is a scripted ghost flying a CrewRoute (undock,
## out through its via points to the field, cut, home, back into the berth); it has no
## collision at all; its effects roll on their own generator, never RNG.rng; an escort holds
## for a pilot who falls behind. CrewFleet flies the day's roster only in the prologue's
## days and clears it when the storm comes (POST_STORM).

const STEP := 1.0 / 30.0

var _seen: PackedStringArray
var _radio_path: String


func before_test() -> void:
	_seen = RobotRadio.seen_ids()
	_radio_path = RobotRadio.save_path
	RobotRadio.save_path = ""  # never write the player's save


func after_test() -> void:
	RobotRadio.load_seen(_seen)
	RobotRadio.save_path = _radio_path
	NavSystem.clear()


## A route from a berth at the origin (nose down) to a bare point (no scrap to snap to).
func _route(field := Vector2(600, 0), via := PackedVector2Array([Vector2(300, 120)])) -> CrewRoute:
	var r := CrewRoute.make("OLLO", Vector2.ZERO, PI / 2.0, field)
	r.via = via
	r.snap_radius = 0.0
	r.cut_time = 2.0
	r.dock_time = 3.0
	r.runs = 1
	return r


func _ship(r: CrewRoute) -> CrewShip:
	var s := CrewShip.make(r, r.berth, r.berth_facing, Transform2D.IDENTITY)
	add_child(s)
	auto_free(s)
	s.set_process(false)  # stepped by hand
	return s


## Step `s` until `done` holds or `seconds` pass; returns whether it held.
func _run(s: CrewShip, done: Callable, seconds := 120.0, each := Callable()) -> bool:
	var t := 0.0
	while t < seconds:
		if done.call():
			return true
		s.advance(STEP)
		if each.is_valid():
			each.call()
		t += STEP
	return done.call()


func _collision_objects(n: Node) -> Array:
	var out := []
	if n is CollisionObject2D or n is CollisionShape2D or n is CollisionPolygon2D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_collision_objects(c))
	return out


func test_route_flies_out_through_its_via_points_cuts_and_docks() -> void:
	var r := _route()
	var s := _ship(r)
	assert_int(s.phase).is_equal(CrewShip.Phase.DOCKED)
	assert_vector(s.global_position).is_equal(Vector2.ZERO)
	var closest_to_via := [INF]
	var track := func() -> void:
		closest_to_via[0] = minf(closest_to_via[0], s.global_position.distance_to(r.via[0]))
	assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.CUTTING, 60.0, track)).is_true()
	assert_float(closest_to_via[0]).is_less(12.0)
	# Hovering off the field point, beam on it
	assert_float(s.global_position.distance_to(r.field)).is_between(r.hover_distance - 4.0, r.hover_distance + 4.0)
	assert_vector(s.target_position()).is_equal(r.field)
	assert_bool(s.is_cutting()).is_true()
	var docked := [false]
	s.docked_home.connect(func() -> void: docked[0] = true)
	assert_bool(_run(s, func() -> bool: return docked[0], 60.0)).is_true()
	assert_int(s.phase).is_equal(CrewShip.Phase.DOCKED)
	assert_int(s.runs_done).is_equal(1)
	assert_float(s.global_position.distance_to(r.berth)).is_less(0.6)
	assert_float(absf(angle_difference(s.rotation, r.berth_facing))).is_less(0.01)
	# One run asked for: it stays home
	assert_bool(s.is_home()).is_true()
	_run(s, func() -> bool: return false, 10.0)
	assert_int(s.phase).is_equal(CrewShip.Phase.DOCKED)


func test_flies_nose_first_and_eases_into_the_field() -> void:
	var s := _ship(_route(Vector2(1200, 0), PackedVector2Array()))
	_run(s, func() -> bool: return s.phase == CrewShip.Phase.OUTBOUND, 20.0)
	var top := [0.0]
	var facing_err := [0.0]
	var watch := func() -> void:
		top[0] = maxf(top[0], s.speed())
		if s.speed() > 60.0:
			facing_err[0] = maxf(facing_err[0], absf(angle_difference(s.rotation, s._velocity.angle())))
	_run(s, func() -> bool: return s.phase == CrewShip.Phase.CUTTING, 60.0, watch)
	assert_float(top[0]).is_less_equal(s.route.speed + 1.0)
	assert_float(top[0]).is_greater(s.route.speed * 0.8)
	assert_float(facing_err[0]).is_less(0.6)
	assert_float(s.speed()).is_less(CrewShip.MIN_SPEED + 2.0)  # eased in to a crawl


func test_loops_again_after_its_dock_time() -> void:
	var r := _route()
	r.runs = 0
	var s := _ship(r)
	var docked := [0]
	s.docked_home.connect(func() -> void: docked[0] += 1)
	assert_bool(_run(s, func() -> bool: return docked[0] == 2, 200.0)).is_true()
	assert_int(s.runs_done).is_equal(2)


func test_recall_brings_a_ship_out_home_to_stay() -> void:
	var r := _route()
	r.runs = 0
	r.cut_time = 60.0
	var s := _ship(r)
	_run(s, func() -> bool: return s.phase == CrewShip.Phase.CUTTING, 60.0)
	s.recall()
	assert_int(s.phase).is_equal(CrewShip.Phase.INBOUND)
	assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.DOCKED, 60.0)).is_true()
	assert_bool(s.is_home()).is_true()
	_run(s, func() -> bool: return false, 10.0)
	assert_int(s.phase).is_equal(CrewShip.Phase.DOCKED)
	s.release()
	assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.LEAVING, 10.0)).is_true()


func test_send_away_flies_off_and_is_gone() -> void:
	var s := _ship(_route())
	var gone := [false]
	s.gone_away.connect(func() -> void: gone[0] = true)
	s.send_away(Vector2(0, 900))
	assert_bool(_run(s, func() -> bool: return gone[0], 60.0)).is_true()
	assert_bool(s.is_queued_for_deletion()).is_true()


func test_a_ghost_has_no_collision_at_all() -> void:
	var s := _ship(_route())
	assert_array(_collision_objects(s)).is_empty()
	assert_bool((s as Node) is CollisionObject2D).is_false()


func test_effects_never_draw_from_the_game_rng() -> void:
	var s := _ship(_route())
	assert_object(s.fx_rng()).is_not_same(RNG.rng)
	_run(s, func() -> bool: return s.phase == CrewShip.Phase.CUTTING, 60.0)
	var before := RNG.rng.state
	var fx_before := s.fx_rng().state
	_run(s, func() -> bool: return false, 1.5)  # the cut going on
	s.ping()  # rolls when the next one is due
	assert_int(RNG.rng.state).is_equal(before)
	assert_int(s.fx_rng().state).is_not_equal(fx_before)


func test_escort_waits_docked_for_the_pilot_then_holds_when_they_lag() -> void:
	var r := _route(Vector2(2000, 0), PackedVector2Array())
	r.runs = 0
	r.callsign = "TESTER"
	r.escort = true
	var s := _ship(r)
	# A pilot still docked: she waits at her berth
	var docked_pilot := _DockedPilot.new()
	add_child(docked_pilot)
	auto_free(docked_pilot)
	s.pilot = docked_pilot
	_run(s, func() -> bool: return false, 10.0)
	assert_int(s.phase).is_equal(CrewShip.Phase.DOCKED)
	# Undocked: she leads off, tracked
	docked_pilot.docked = false
	assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.OUTBOUND, 10.0)).is_true()
	assert_bool(s.escorting).is_true()
	assert_str(NavSystem.get_target().get_label()).is_equal("TESTER")
	# Keeping up (just behind her): she flies on
	var tail := func() -> void:
		docked_pilot.global_position = s.global_position - Vector2(150, 0)
	_run(s, func() -> bool: return s.global_position.x > 400.0, 30.0, tail)
	assert_bool(s.lagging).is_false()
	# Left far behind: she slows to a hold and waits there
	docked_pilot.global_position = s.global_position - Vector2(CrewShip.ESCORT_LAG + 200.0, 0)
	_run(s, func() -> bool: return false, 8.0)
	assert_bool(s.lagging).is_true()
	assert_float(s.speed()).is_less(0.5)
	var held_at := s.global_position
	_run(s, func() -> bool: return false, 5.0)
	assert_float(s.global_position.distance_to(held_at)).is_less(0.5)
	assert_int(s.phase).is_equal(CrewShip.Phase.OUTBOUND)
	# Caught up: she goes on, and over the scrap the escort is done and the tracker let go
	var done := [false]
	s.escort_done.connect(func() -> void: done[0] = true)
	assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.CUTTING, 60.0, tail)).is_true()
	assert_bool(s.lagging).is_false()
	assert_bool(done[0]).is_true()
	assert_object(NavSystem.get_target()).is_null()
	assert_bool(RobotRadio.has_seen(r.escort_key())).is_true()


## The morning's talk still on air as the pilot clears the berth: she moves off at once,
## and her start line waits until the talk is done (day 2: she was sat on the pad for it).
func test_escort_moves_off_at_once_and_says_her_line_after_the_morning() -> void:
	var r := _route(Vector2(2000, 0), PackedVector2Array())
	r.runs = 0
	r.callsign = "TESTER"
	r.escort = true
	r.escort_start_line = "On me."
	var s := _ship(r)
	var pilot := _DockedPilot.new()
	add_child(pilot)
	auto_free(pilot)
	s.pilot = pilot
	RobotRadio.crew_channel.clear()
	RobotRadio.crew("FOREMAN", "Morning.")
	pilot.docked = false
	_run(s, func() -> bool: return false, CrewShip.ESCORT_BEAT + 0.2)
	assert_int(s.phase).override_failure_message("off the pad while the morning is said").is_not_equal(CrewShip.Phase.DOCKED)
	assert_bool(s.escorting).is_true()
	assert_int(RobotRadio.crew_channel.pending_count()).override_failure_message("her line waits").is_equal(0)
	RobotRadio.crew_advance()  # the morning's last line is read
	s.advance(STEP)
	assert_bool(RobotRadio.crew_channel.is_active()).is_true()
	assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal("On me.")
	RobotRadio.crew_channel.clear()


## Day 1's escort points the pilot at the manual once their first block is in, and not before.
func test_dalla_says_where_the_manual_is_after_the_first_block() -> void:
	await _debris_pair()
	RobotRadio.load_seen([])
	RobotRadio.crew_channel.clear()
	_lesson(CrewLesson.CUT)
	var before := _crew_says()
	assert_array(before).is_not_empty()
	for text in before:
		assert_str(text).not_contains("manual")
	EventBus.scrap_delivered.emit(9)
	assert_str(_crew_says()[-1]).is_equal("Easy job. If you missed something, check out your manual, TAB.")
	RobotRadio.crew_channel.clear()


## Everything on the crew channel, read through to the end.
func _crew_says() -> Array[String]:
	var out: Array[String] = []
	while RobotRadio.crew_channel.is_active():
		out.append(RobotRadio.crew_channel.current_line().display_text())
		RobotRadio.crew_advance()
	return out


class _Flyer:
	extends _DockedPilot
	var freight: Node = null


## An escort giving `kind`, led out to its field with a pilot on its tail: [ship, pilot].
func _lesson(kind: StringName) -> Array:
	var r := _route(Vector2(2000, 0), PackedVector2Array())
	r.callsign = "TESTER"
	r.escort = true
	r.lesson = kind
	r.snap_radius = 1000.0
	var s := _ship(r)
	var pilot := _Flyer.new()
	pilot.docked = false
	add_child(pilot)
	auto_free(pilot)
	s.pilot = pilot
	var tail := func() -> void:
		pilot.global_position = s.global_position - Vector2(100, 0)
	assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.TEACHING, 90.0, tail)).is_true()
	return [s, pilot]


func _plain_pair() -> Array:
	var mine := _scrap_at(Vector2(2050, 0))
	var next := _scrap_at(Vector2(2400, 0))
	for p: ScrapNode in [mine, next]:
		p.is_trophy = false
	await get_tree().process_frame
	return [mine, next]


func _debris_at(at: Vector2) -> DebrisNode:
	var slab := load("res://entities/resources/Debris2.tscn").instantiate() as DebrisNode
	add_child(slab)
	auto_free(slab)
	slab.global_position = at
	return slab


func _debris_pair() -> Array:
	var pair := [_debris_at(Vector2(2050, 0)), _debris_at(Vector2(2400, 0))]
	await get_tree().process_frame
	return pair


func _hit(node: Node, final := true) -> void:
	EventBus.harvest_hit.emit(node, HarvestTiming.Grade.PERFECT, [] as Array[String], final)


func test_the_lesson_shows_each_step_and_waits_for_the_pilot() -> void:
	var pair: Array = await _debris_pair()
	var e := _lesson(CrewLesson.CUT)
	var s: CrewShip = e[0]
	assert_bool(CrewShip.lesson_running(get_tree())).is_true()
	var mine: ScrapNode = s.target_scrap()
	var next: ScrapNode = pair[1] if mine == pair[0] else pair[0]
	# Several hits before it folds
	assert_bool(_run(s, func() -> bool: return mine.hits_left < ScrapNode.NORMAL_HITS, 10.0)).is_true()
	assert_int(s.lesson.step).is_equal(CrewLesson.Step.BREAK)
	assert_object(s.towed_block()).is_null()
	assert_bool(_run(s, func() -> bool: return s.lesson.step == CrewLesson.Step.BREAK_WAIT, 20.0)).is_true()
	assert_object(s.towed_block()).is_not_null()
	assert_bool(mine.harvest_spent()).is_true()
	assert_bool(mine is DebrisNode and next is DebrisNode).is_true()
	# Waits, however long
	_run(s, func() -> bool: return false, 90.0)
	assert_int(s.lesson.step).is_equal(CrewLesson.Step.BREAK_WAIT)
	_hit(next, false)
	_run(s, func() -> bool: return false, 2.0)
	assert_int(s.lesson.step).is_equal(CrewLesson.Step.BREAK_WAIT)
	var block := ScrapBlock.make(9, false)
	add_child(block)
	auto_free(block)
	_hit(next)
	assert_bool(_run(s, func() -> bool: return s.lesson.step == CrewLesson.Step.CLAMP_WAIT, 10.0)).is_true()
	_run(s, func() -> bool: return false, 60.0)
	assert_int(s.lesson.step).is_equal(CrewLesson.Step.CLAMP_WAIT)
	assert_bool(RobotRadio.has_seen(s.route.escort_key())).is_false()
	# The pilot's delivery is what ends it, and puts the salvage pages in the manual
	var gs := auto_free(GameState.new()) as GameState
	gs.set_process(false)
	add_child(gs)
	assert_bool(gs.progress.flagged(Progress.SALVAGE_TAUGHT)).is_false()
	EventBus.scrap_delivered.emit(9)
	assert_bool(s.lesson.is_running()).is_false()
	assert_bool(gs.progress.flagged(Progress.SALVAGE_TAUGHT)).is_true()
	assert_bool(RobotRadio.has_seen(s.route.escort_key())).is_true()
	_run(s, func() -> bool: return false, CrewShip.LESSON_TAIL + 1.0)
	assert_bool(CrewShip.lesson_running(get_tree())).is_false()


## Only the player's harvest shows a meter: hers runs the timing with no bar.
func test_her_cut_runs_the_timing_without_a_meter() -> void:
	await _debris_pair()
	var s: CrewShip = _lesson(CrewLesson.CUT)[0]
	var piece := s.target_scrap() as ScrapNode
	assert_bool(_run(s, func() -> bool: return s._timing != null, 10.0)).is_true()
	assert_bool(s.is_cutting()).is_true()
	assert_object(s.get_node_or_null("CutMeter")).is_null()
	assert_bool(_run(s, func() -> bool: return s._timing == null, 3.0)).is_true()
	assert_int(piece.hits_left).is_equal(ScrapNode.NORMAL_HITS - 1)
	# And takes a part off it, as the pilot's does
	assert_int(piece.cut_fx.lengths.size()).is_equal(1)


func test_after_the_first_lesson_she_works_on_alone_and_never_docks() -> void:
	await _debris_pair()
	_debris_at(Vector2(2700, 0))
	_debris_at(Vector2(2200, 500))
	var station := auto_free(Node2D.new()) as Node2D
	add_child(station)
	var intake := ScrapIntake.new()
	station.add_child(intake)
	var s: CrewShip = _lesson(CrewLesson.CUT)[0]
	assert_bool(_run(s, func() -> bool: return s.lesson.step == CrewLesson.Step.BREAK_WAIT, 30.0)).is_true()
	EventBus.scrap_delivered.emit(9)
	assert_bool(s.on_own()).is_true()
	# Her own block goes home, then she is back out for another, and another
	for i in 2:
		assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.UNLOADING, 120.0)).is_true()
		assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.OUTBOUND, 60.0)).is_true()
	assert_int(s.runs_done).is_equal(0)
	assert_bool(_run(s, func() -> bool: return s.towed_block() != null, 120.0)).is_true()
	s.recall()
	assert_object(s.towed_block()).is_null()
	assert_bool(_run(s, func() -> bool: return s.is_home(), 120.0)).is_true()


func test_the_exhaust_follows_the_speed() -> void:
	var s := _ship(_route(Vector2(1200, 0), PackedVector2Array()))
	_run(s, func() -> bool: return s.phase == CrewShip.Phase.LEAVING and s.speed() > 30.0, 20.0)
	var creeping := s.exhaust_power()
	_run(s, func() -> bool: return s.speed() > 180.0, 20.0)
	assert_float(creeping).is_less(0.15)
	assert_float(s.exhaust_power()).is_between(creeping * 2.0, 0.6)


func test_a_lost_block_gets_the_pilot_another_piece() -> void:
	var pair: Array = await _debris_pair()
	var spare := _debris_at(Vector2(2700, 0))
	var e := _lesson(CrewLesson.CUT)
	var s: CrewShip = e[0]
	_run(s, func() -> bool: return s.lesson.step == CrewLesson.Step.BREAK_WAIT, 30.0)
	_hit(pair[1])
	_run(s, func() -> bool: return s.lesson.step == CrewLesson.Step.CLAMP_WAIT, 10.0)
	# No block anywhere: lost
	assert_bool(_run(s, func() -> bool: return s.lesson.retrying, CrewLesson.LOST_AFTER + 2.0)).is_true()
	assert_object(s.neighbour_scrap()).is_not_null()
	assert_bool((s.neighbour_scrap() as ScrapNode).revealed).is_true()


func test_she_goes_after_her_piece_when_it_is_knocked_away() -> void:
	await _debris_pair()
	var s: CrewShip = _lesson(CrewLesson.CUT)[0]
	var mine := s.target_scrap() as ScrapNode
	mine.global_position += Vector2(0, 300)
	s.advance(STEP)
	assert_bool(s.is_cutting()).is_false()
	assert_bool(_run(s, func() -> bool: return mine.hits_left < ScrapNode.NORMAL_HITS, 15.0)).is_true()
	assert_float(s.global_position.distance_to(mine.global_position)).is_less(s._hover_off() + CrewShip.CUT_SLACK + 1.0)


func test_on_day_one_no_cut_until_dalla_explains_it_and_no_trophies() -> void:
	RobotRadio.load_seen(PackedStringArray())
	var gs := auto_free(GameState.new()) as GameState
	add_child(gs)
	gs.progress.set_stage(Progress.Stage.DAY_1)
	var pair: Array = await _plain_pair()
	var piece := pair[0] as ScrapNode
	piece.is_trophy = true
	piece.reveal(false)
	assert_bool(piece.is_trophy).is_false()
	assert_int(piece.hits_left).is_equal(ScrapNode.NORMAL_HITS)
	assert_bool(piece.cut_explained()).is_false()
	await _debris_pair()
	var s: CrewShip = _lesson(CrewLesson.CUT)[0]
	assert_bool(piece.cut_explained()).is_false()
	assert_bool(_run(s, func() -> bool: return s.lesson.step == CrewLesson.Step.BREAK_WAIT, 30.0)).is_true()
	assert_bool((s.neighbour_scrap() as ScrapNode).cut_explained()).is_true()
	# Day 2 has its trophies
	gs.progress.set_stage(Progress.Stage.ORDINARY)
	var spare := _scrap_at(Vector2(2700, 0))
	spare.is_trophy = true
	spare.reveal(false)
	assert_bool(spare.is_trophy).is_true()


func test_the_first_lesson_passes_over_scrap_and_trophies() -> void:
	var trophy := _scrap_at(Vector2(2010, 0))
	trophy.is_trophy = true
	var pair: Array = await _debris_pair()
	var s: CrewShip = _lesson(CrewLesson.CUT)[0]
	assert_bool(s.target_scrap() in pair).is_true()
	assert_bool(s.neighbour_scrap() in pair).is_true()


func test_the_lesson_waits_for_the_sight_lines_and_they_play_once() -> void:
	await _debris_pair()
	var r := _route(Vector2(2000, 0), PackedVector2Array())
	r.callsign = "TESTER"
	r.escort = true
	r.lesson = CrewLesson.CUT
	r.snap_radius = 1000.0
	r.sight_lines = ["Look at that.", "Cold."] as Array[StringName]
	r.sight_key = &"test_sight"
	var s := _ship(r)
	var pilot := _Flyer.new()
	pilot.docked = false
	add_child(pilot)
	auto_free(pilot)
	s.pilot = pilot
	RobotRadio.silence()
	var tail := func() -> void:
		pilot.global_position = s.global_position - Vector2(100, 0)
	_run(s, func() -> bool: return s.phase == CrewShip.Phase.TEACHING, 90.0, tail)
	assert_bool(RobotRadio.has_seen(&"test_sight")).is_true()
	_run(s, func() -> bool: return false, 5.0)
	assert_bool(s.lesson.is_running()).is_false()
	assert_bool(s.in_lesson()).is_true()
	while RobotRadio.crew_channel.is_active():
		RobotRadio.crew_advance()
	_run(s, func() -> bool: return false, 0.2)
	assert_int(s.lesson.step).is_equal(CrewLesson.Step.BREAK)
	RobotRadio.silence()


func test_a_recall_ends_a_lesson() -> void:
	await _debris_pair()
	var s: CrewShip = _lesson(CrewLesson.CUT)[0]
	_run(s, func() -> bool: return s.lesson.step == CrewLesson.Step.BREAK_WAIT, 30.0)
	s.recall()
	assert_bool(s.in_lesson()).is_false()
	assert_object(s.towed_block()).is_null()
	assert_bool(_run(s, func() -> bool: return s.is_home(), 90.0)).is_true()


func test_an_escort_already_done_does_not_wait_again() -> void:
	var r := _route()
	r.callsign = "TESTER"
	r.escort = true
	RobotRadio.mark_seen(r.escort_key())
	var s := _ship(r)
	var pilot := _DockedPilot.new()
	add_child(pilot)
	auto_free(pilot)
	s.pilot = pilot
	assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.LEAVING, 5.0)).is_true()
	assert_bool(s.escorting).is_false()


func test_an_escort_whose_neighbour_piece_was_felled_still_finishes() -> void:
	var r := _route(Vector2(600, 0), PackedVector2Array())
	r.callsign = "TESTER"
	r.escort = true
	var s := _ship(r)
	var pilot := _DockedPilot.new()
	pilot.docked = false
	add_child(pilot)
	auto_free(pilot)
	s.pilot = pilot
	var tail := func() -> void:
		pilot.global_position = s.global_position - Vector2(100, 0)
	assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.OUTBOUND, 10.0, tail)).is_true()
	# The pilot fells the piece Dalla meant to hand them before she gets there
	var piece := Node2D.new()
	add_child(piece)
	s._neighbour = piece
	piece.free()
	assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.CUTTING, 60.0, tail)).is_true()
	assert_bool(RobotRadio.has_seen(r.escort_key())).is_true()


func _scrap_at(at: Vector2) -> ScrapNode:
	var piece := load("res://entities/resources/Scrap1.tscn").instantiate() as ScrapNode
	add_child(piece)
	auto_free(piece)
	piece.global_position = at
	# Pieces roll a trophy now and then: plain, unless a test says otherwise
	piece.is_trophy = false
	piece.hits_left = ScrapNode.NORMAL_HITS
	return piece


## A crew ship working `field` (snapping to scrap there), stepped by hand.
func _worker(callsign: String, field: Vector2) -> CrewShip:
	var r := _route(field, PackedVector2Array())
	r.callsign = callsign
	r.snap_radius = 1000.0
	return _ship(r)


## An escort to `field` (snapping to scrap there) with an undocked pilot on its tail; returns
## [ship, pilot]. Not yet stepped, so it is still waiting at its berth.
func _escort(field: Vector2) -> Array:
	var r := _route(field, PackedVector2Array())
	r.callsign = "TESTER"
	r.escort = true
	r.snap_radius = 1000.0
	var s := _ship(r)
	var pilot := _DockedPilot.new()
	add_child(pilot)
	auto_free(pilot)
	s.pilot = pilot
	return [s, pilot]


## Steps the escort out to the field with the pilot on its tail; whether it got there.
func _lead_to_the_field(s: CrewShip, pilot: _DockedPilot) -> bool:
	pilot.docked = false
	var tail := func() -> void:
		pilot.global_position = s.global_position - Vector2(100, 0)
	return _run(s, func() -> bool: return s.phase == CrewShip.Phase.CUTTING, 90.0, tail)


func test_an_escort_keeps_its_pair_from_crew_flying_out_first() -> void:
	# A piece already worked before the escort starts, and the pieces round her field
	var worked := _scrap_at(Vector2(2000, 0))
	var mine := _scrap_at(Vector2(2250, 0))
	var next := _scrap_at(Vector2(2500, 0))
	var spare := _scrap_at(Vector2(2750, 0))
	await get_tree().process_frame
	var early := _worker("OLLO", Vector2(2000, 0))
	early.assign_target(worked)
	var e := _escort(Vector2(2000, 0))
	var s: CrewShip = e[0]
	# The pilot sits docked a while; another ship sets out for the same field meanwhile
	_run(s, func() -> bool: return false, 10.0)
	assert_int(s.phase).is_equal(CrewShip.Phase.DOCKED)
	var late := _worker("OLLO", Vector2(2000, 0))
	late._pick_target()
	assert_object(late.target_scrap()).is_same(spare)
	# She still has a pair to lead the pilot to, and hands one over lit and tracked
	assert_bool(_lead_to_the_field(s, e[1])).is_true()
	assert_object(s.target_scrap()).is_same(mine)
	assert_object(s.neighbour_scrap()).is_same(next)
	assert_bool(next.revealed).is_true()
	var target := NavSystem.get_target() as NodeTrackingTarget
	assert_object(target).is_not_null()
	assert_object(target.node).is_same(next)


func test_an_escort_with_no_pair_left_still_hands_the_pilot_a_piece() -> void:
	# Every piece but one is already worked by another ship: no pair to lead to
	var worked := _scrap_at(Vector2(2000, 0))
	var other := _scrap_at(Vector2(2300, 0))
	await get_tree().process_frame
	var early := _worker("OLLO", Vector2(2000, 0))
	early.assign_target(worked)
	var e := _escort(Vector2(2000, 0))
	var s: CrewShip = e[0]
	assert_bool(_lead_to_the_field(s, e[1])).is_true()
	assert_object(s.target_scrap()).is_same(other)
	# "Take the one next to it" stays true: the nearest other piece, lit and tracked
	assert_object(s.neighbour_scrap()).is_same(worked)
	assert_bool(worked.revealed).is_true()
	var target := NavSystem.get_target() as NodeTrackingTarget
	assert_object(target).is_not_null()
	assert_object(target.node).is_same(worked)


# --- CrewFleet ---------------------------------------------------------------------------

func _fleet(gs: GameState) -> CrewFleet:
	var station := auto_free(Node2D.new()) as Node2D
	add_child(station)
	var planet := auto_free(Node2D.new()) as Node2D
	planet.position = Vector2(6000, 0)
	add_child(planet)
	var fleet := auto_free(CrewFleet.new()) as CrewFleet
	fleet.station = station
	fleet.planet = planet
	fleet.pilot = station
	add_child(fleet)
	return fleet


func _gs(stage: Progress.Stage) -> GameState:
	var gs := auto_free(GameState.new()) as GameState
	add_child(gs)
	gs.progress.set_stage(stage)
	return gs


func test_fleet_flies_only_in_the_prologue_days() -> void:
	var gs := _gs(Progress.Stage.POST_STORM)
	var fleet := _fleet(gs)
	fleet.sync()
	assert_array(fleet.ships()).is_empty()
	for stage in [Progress.Stage.DAY_1, Progress.Stage.ORDINARY, Progress.Stage.HEADING, Progress.Stage.OPEN]:
		gs.progress.set_stage(stage)
		fleet.sync()
		assert_int(fleet.ships().size()).is_equal(CrewDays.routes(stage).size())
		assert_int(fleet.stage()).is_equal(stage)
		for s in fleet.ships():
			assert_array(_collision_objects(s)).is_empty()
	assert_object(fleet.ship("dalla")).is_not_null()
	assert_object(fleet.ship("FOREMAN")).override_failure_message("the Foreman is on the bridge").is_null()
	assert_object(fleet.ship("BEX")).override_failure_message("Bex is in the tower").is_null()


func test_fleet_is_cleared_when_the_storm_comes() -> void:
	var gs := _gs(Progress.Stage.DAY_1)
	var fleet := _fleet(gs)
	fleet.sync()
	assert_int(fleet.ships().size()).is_equal(2)
	var ships := fleet.ships()
	gs.progress.set_stage(Progress.Stage.POST_STORM)  # EventBus.prologue_stage_changed
	await get_tree().process_frame
	await get_tree().process_frame
	assert_array(fleet.ships()).is_empty()
	for s in ships:
		assert_bool(is_instance_valid(s)).is_false()
	assert_int(fleet.stage()).is_equal(-1)


func test_dalla_leads_on_day_one_only_and_the_rest_fly_their_own_loops() -> void:
	var day1 := CrewDays.routes(Progress.Stage.DAY_1)
	var callsigns := []
	for r in day1:
		callsigns.append(r.callsign)
		assert_bool(r.escort).is_equal(r.callsign == "DALLA")
	assert_array(callsigns).contains_exactly_in_any_order(["DALLA", "OLLO"])
	# From then on nobody leads: she goes with them to the TALLOW, and works her own field otherwise
	for stage in [Progress.Stage.JOB, Progress.Stage.ORDINARY, Progress.Stage.STONE_OUT, Progress.Stage.OPEN]:
		for r in CrewDays.routes(stage):
			assert_bool(r.escort or r.flank).is_false()
			assert_str(String(r.lesson)).is_empty()
		assert_int(CrewDays.routes(stage).size()).is_equal(2)
	for stage in [Progress.Stage.HEADING, Progress.Stage.REMIND]:
		for r in CrewDays.routes(stage):
			assert_bool(r.escort).is_false()
			assert_bool(r.flank).is_equal(r.callsign == "DALLA")
	assert_array(CrewDays.routes(Progress.Stage.POST_STORM)).is_empty()


func test_fleet_recall_all_reports_everyone_home() -> void:
	var gs := _gs(Progress.Stage.ORDINARY)
	var fleet := _fleet(gs)
	fleet.sync()
	for s in fleet.ships():
		s.set_process(false)
	# Get them all out
	for i in 600:
		for s in fleet.ships():
			s.advance(STEP)
	var home := [false]
	fleet.all_home.connect(func() -> void: home[0] = true)
	fleet.recall_all()
	for i in 3600:
		if home[0]:
			break
		for s in fleet.ships():
			s.advance(STEP)
	assert_bool(home[0]).is_true()
	assert_bool(fleet.are_all_home()).is_true()


## Turning in never waits on a flight home: whoever was out is docked or landing at once, and
## which of the two is rolled.
func test_a_recall_puts_the_crew_in_their_berths_or_just_landing() -> void:
	var fleet := _fleet(_gs(Progress.Stage.ORDINARY))
	var docked := 0
	var landing := 0
	for night in 20:
		fleet.sync()
		for s in fleet.ships():
			s.set_process(false)
			assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.OUTBOUND and not s.is_at_berth(), 30.0)).is_true()
			for i in 90:
				s.advance(STEP)
		var rolls := RNG.rng.state
		fleet.recall_all()
		assert_int(RNG.rng.state).is_equal(rolls)
		for s in fleet.ships():
			if s.is_docked():
				docked += 1
				continue
			landing += 1
			assert_int(s.phase).is_equal(CrewShip.Phase.BERTHING)
			assert_float(s.global_position.distance_to(s.berth_position)).is_less_equal(s.route.exit_distance + 0.5)
			assert_bool(_run(s, s.is_home, 3.0)).is_true()
		assert_bool(fleet.are_all_home()).is_true()
	assert_int(docked).is_greater(0)
	assert_int(landing).is_greater(0)


## A pilot that is docked until told otherwise (Ship.docked_port's contract).
class _DockedPilot extends Node2D:
	var docked := true

	func docked_port() -> Node2D:
		return self if docked else null


# --- Looks like the pilot's ship: engine, cut, ping (#crew-look) ---------------------------

## Stands in for CrewChatter: chatter on.
class _Chatter extends Node:
	func enabled() -> bool:
		return true


## Hears every ring, like scrap would.
class _Listener extends Node2D:
	var touched := 0
	func sonar_point() -> Vector2:
		return global_position
	func on_sonar_touched(_strength := 1.0, _clarity := -1.0) -> void:
		touched += 1


func test_it_flies_on_the_pilots_own_thruster_particles() -> void:
	var s := _ship(_route())
	var thruster := s.get_node("ThrusterParticles") as GPUParticles2D
	assert_object(thruster).is_not_null()
	assert_object(s.get_node("SideThrusterParticles")).is_not_null()
	assert_bool(thruster.emitting).is_false()
	_run(s, func() -> bool: return s.phase == CrewShip.Phase.OUTBOUND and s.speed() > 20.0, 30.0)
	assert_bool(thruster.emitting).is_true()
	# Its own copy: steering its jet never steers the pilot's
	assert_object(thruster.process_material).is_not_same(CrewShip.THRUSTER_MATERIAL)


func test_the_main_jet_burns_only_while_the_speed_changes() -> void:
	var s := _ship(_route(Vector2(3000, 0), PackedVector2Array()))
	var thruster := s.get_node("ThrusterParticles") as GPUParticles2D
	var jet := thruster.process_material as ParticleProcessMaterial
	# Speeding up out of the berth: the jet blows out the tail
	assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.OUTBOUND and s.speed() > 60.0, 30.0)).is_true()
	assert_bool(thruster.emitting).is_true()
	assert_float(jet.direction.x).is_less(0.0)
	# At cruise it coasts dark
	var last := [s.speed()]
	var steady := func() -> bool:
		var held: bool = s.speed() > 100.0 and absf(s.speed() - last[0]) < 0.001
		last[0] = s.speed()
		return held and not thruster.emitting
	assert_bool(_run(s, steady, 60.0)).is_true()
	# Braking for the field: the jet blows out the nose
	assert_bool(_run(s, func() -> bool: return thruster.emitting, 60.0)).is_true()
	assert_float(jet.direction.x).is_greater(0.0)


func test_over_the_field_it_pings_and_the_ring_finds_nothing() -> void:
	var s := _ship(_route())
	var ear: _Listener = auto_free(_Listener.new())
	ear.add_to_group("sonar_listeners")
	add_child(ear)
	var pulses := [0]
	var count := func(_at: Vector2) -> void: pulses[0] += 1
	EventBus.sonar_pulsed.connect(count)
	_run(s, func() -> bool: return s.phase == CrewShip.Phase.CUTTING, 60.0)
	ear.global_position = s.global_position + Vector2(40, 0)
	assert_int(s.pings_in_air()).is_greater(0)
	await await_millis(400)
	EventBus.sonar_pulsed.disconnect(count)
	assert_int(pulses[0]).is_equal(0)
	assert_int(ear.touched).is_equal(0)


func test_the_pilots_sweep_gets_one_reply_per_gap() -> void:
	RobotRadio.reset()
	CrewShip.reset_ping_replies()
	var chatter: _Chatter = auto_free(_Chatter.new())
	chatter.add_to_group(&"crew_chatter")
	add_child(chatter)
	var s := _ship(_route())
	var heard: Array = []
	var on_line := func(line: RadioLine, _v: Dictionary) -> void: heard.append(line.callsign)
	RobotRadio.crew_line_started.connect(on_line)
	s.on_swept()
	s.on_swept()
	s.on_sonar_touched(1.0)
	RobotRadio.crew_line_started.disconnect(on_line)
	assert_array(heard).is_equal(["OLLO"])
	assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal(Said.t(CrewLines.PINGED["OLLO"][0]))
	CrewShip.reset_ping_replies()
	RobotRadio.reset()


func test_a_lesson_giver_answers_a_ping_only_when_the_channel_is_quiet() -> void:
	RobotRadio.reset()
	CrewShip.reset_ping_replies()
	var chatter: _Chatter = auto_free(_Chatter.new())
	chatter.add_to_group(&"crew_chatter")
	add_child(chatter)
	var r := _route()
	r.callsign = "DALLA"
	r.lesson = CrewLesson.CUT
	var dalla := _ship(r)
	dalla.escorting = true
	var ollo := _ship(_route())
	ollo.on_swept()
	assert_bool(RobotRadio.crew_channel.is_active()).override_failure_message("the lesson is Dalla's").is_false()
	RobotRadio.crew("DALLA", "Talking.")
	dalla.on_swept()
	assert_int(RobotRadio.crew_channel.pending_count()).is_equal(0)
	RobotRadio.crew_advance()
	dalla.on_swept()
	assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal(Said.t(CrewLines.PINGED["DALLA"][0]))
	CrewShip.reset_ping_replies()
	RobotRadio.reset()


func test_ping_replies_do_not_repeat_across_days_and_go_quiet_once_spent() -> void:
	RobotRadio.reset()
	CrewShip.reset_ping_replies()
	var chatter: _Chatter = auto_free(_Chatter.new())
	chatter.add_to_group(&"crew_chatter")
	add_child(chatter)
	var pool: Array = CrewLines.PINGED["OLLO"]
	var said: Array[String] = []
	for i in pool.size() + 2:
		# A newly built ship each shift (and reload halfway) still remembers what Ollo already said
		if i == 2:
			var saved_seen := RobotRadio.seen_ids()
			RobotRadio.reset()
			RobotRadio.load_seen(saved_seen)
		var ollo := _ship(_route())
		CrewShip.reset_ping_replies()
		ollo.on_swept()
		if RobotRadio.crew_channel.is_active():
			said.append(RobotRadio.crew_channel.current_line().display_text())
			RobotRadio.crew_advance()
	assert_array(said).is_equal(Said.t(pool))
	# Ollo is spent, so a sweep doesn't burn the reply cooldown and Dalla can still answer
	var r := _route()
	r.callsign = "DALLA"
	var dalla := _ship(r)
	CrewShip.reset_ping_replies()
	var ollo_spent := _ship(_route())
	ollo_spent.on_swept()
	assert_bool(RobotRadio.crew_channel.is_active()).is_false()
	dalla.on_swept()
	assert_bool(RobotRadio.crew_channel.is_active()).is_true()
	assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal(Said.t(CrewLines.PINGED["DALLA"][0]))
	CrewShip.reset_ping_replies()
	RobotRadio.reset()


func test_crew_echo_green_on_the_scope() -> void:
	var s := _ship(_route())
	assert_that(CrewShipMinimapTarget.new(s).echo_color()).is_equal(Colors.FRIENDLY)
	assert_that(DebrisMinimapTarget.new(null).echo_color()).is_equal(Colors.SCOPE_ECHO)


func test_a_ship_whose_field_is_empty_cuts_a_piece_further_out() -> void:
	# Nothing within its snap radius of the field, one piece within twice it
	var far := _scrap_at(Vector2(4000, 0))
	await get_tree().process_frame
	var s := _worker("OLLO", Vector2(2000, 0))
	assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.CUTTING, 90.0)).is_true()
	assert_object(s.target_scrap()).is_same(far)
	far.queue_free()


func test_a_ship_with_no_scrap_anywhere_near_never_cuts_empty_space() -> void:
	var s := _worker("OLLO", Vector2(2000, 0))
	var cut := [false]
	var watch := func() -> void:
		if s.phase == CrewShip.Phase.CUTTING:
			cut[0] = true
	assert_bool(_run(s, func() -> bool: return s.runs_done >= 1, 120.0, watch)).is_true()
	assert_bool(cut[0]).override_failure_message("cut a bare point").is_false()


func test_anyone_still_out_after_the_wait_is_put_in_their_berth() -> void:
	var fleet := _fleet(_gs(Progress.Stage.ORDINARY))
	fleet.sync()
	for s in fleet.ships():
		s.set_process(false)
	fleet.recall_all()
	fleet.ships()[0]._set_phase(CrewShip.Phase.INBOUND)
	assert_bool(fleet.are_all_home()).is_false()
	fleet.put_all_home()
	assert_bool(fleet.are_all_home()).is_true()


func test_the_artifact_stays_put_until_boosted_and_survives_a_save_row() -> void:
	var piece := ScrapBlock.make_artifact()
	piece.buried = true
	piece.pull_threshold = BuriedArtifact.THRESHOLD
	add_child(piece)
	auto_free(piece)
	assert_bool(piece.pull(1.0, 60.0)).is_false()  # the Aux, for a minute
	var again := ScrapBlock.blank_from_row(piece.to_row())
	auto_free(again)
	assert_bool(again.artifact).is_true()
	assert_bool(piece.pull(2.667, BuriedArtifact.PULL_TIME + 0.1)).is_true()  # the Burn


## Day 3 (#291): a flank route stays docked until sent; flank_to flies it at the pilot's side,
## the pilot leading, and it holds back for a pilot who falls behind.
func test_a_flank_route_waits_docked_then_flies_at_the_pilots_side() -> void:
	var r := CrewDays.routes(Progress.Stage.HEADING)[0]
	r = r.duplicate()
	r.berth = Vector2.ZERO
	var s := _ship(r)
	var pilot := auto_free(Node2D.new()) as Node2D
	add_child(pilot)
	s.pilot = pilot
	pilot.global_position = Vector2(300, 0)
	for i in 600:
		s.advance(STEP)
	assert_int(s.phase).override_failure_message("waits for the day's script").is_equal(CrewShip.Phase.DOCKED)
	var goal := auto_free(Node2D.new()) as Node2D
	add_child(goal)
	goal.global_position = Vector2(8000, 0)
	s.flank_to(goal)
	assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.FLANKING, 30.0)).is_true()
	# The pilot leads out; she keeps to their side
	for i in 900:
		pilot.global_position += Vector2(120.0 * STEP, 0.0)
		s.advance(STEP)
	var wide := CrewShip.FLANK_WANDER_SIDE + 30.0
	assert_float(s.global_position.distance_to(pilot.global_position)).is_between(CrewShip.FLANK_SIDE - wide, CrewShip.FLANK_SIDE + wide)
	assert_float(absf(s.global_position.x - pilot.global_position.x)).override_failure_message("alongside, not ahead").is_less(CrewShip.FLANK_WANDER_AHEAD + 40.0)
	# The pilot turns back: she holds where she is
	var held := s.global_position
	for i in 300:
		pilot.global_position -= Vector2(200.0 * STEP, 0.0)
		s.advance(STEP)
	assert_float(s.global_position.distance_to(held)).is_less(60.0)
	assert_bool(s.flank_waiting).is_true()
	s.go_home()
	assert_int(s.phase).is_equal(CrewShip.Phase.INBOUND)


## On a wing, not bolted to it: over a long straight run her place beside the pilot drifts,
## in and out and fore and aft, never sitting still.
func test_a_flank_drifts_about_the_pilots_side() -> void:
	var r := CrewDays.routes(Progress.Stage.HEADING)[0]
	r = r.duplicate()
	r.berth = Vector2.ZERO
	var s := _ship(r)
	var pilot := auto_free(Node2D.new()) as Node2D
	add_child(pilot)
	s.pilot = pilot
	pilot.global_position = Vector2(300, 0)
	var goal := auto_free(Node2D.new()) as Node2D
	add_child(goal)
	goal.global_position = Vector2(80000, 0)
	s.flank_to(goal)
	assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.FLANKING, 30.0)).is_true()
	for i in 600:
		pilot.global_position += Vector2(120.0 * STEP, 0.0)
		s.advance(STEP)
	var out := Vector2(INF, -INF)
	var along := Vector2(INF, -INF)
	for i in 3000:
		pilot.global_position += Vector2(120.0 * STEP, 0.0)
		s.advance(STEP)
		var d := s.global_position - pilot.global_position
		out = Vector2(minf(out.x, absf(d.y)), maxf(out.y, absf(d.y)))
		along = Vector2(minf(along.x, d.x), maxf(along.y, d.x))
	assert_float(out.y - out.x).override_failure_message("drifts in and out").is_greater(25.0)
	assert_float(along.y - along.x).override_failure_message("drifts fore and aft").is_greater(25.0)
	assert_float(out.x).override_failure_message("never on top of the pilot").is_greater(60.0)


func test_flank_point_is_beside_the_pilot_and_never_ahead_of_them() -> void:
	var goal := Vector2(1000, 0)
	var p := CrewShip.flank_point(Vector2(0, 200), Vector2(0, 0), goal)
	assert_vector(p).is_equal_approx(Vector2(0, CrewShip.FLANK_SIDE), Vector2(0.01, 0.01))
	p = CrewShip.flank_point(Vector2(0, -50), Vector2(0, 0), goal)
	assert_vector(p).is_equal_approx(Vector2(0, -CrewShip.FLANK_SIDE), Vector2(0.01, 0.01))
	# Pilot fallen back past the slack: she holds
	var from := Vector2(500, 100)
	assert_vector(CrewShip.flank_point(from, Vector2(100, 0), goal)).is_equal(from)


## Day 1's way out with Dalla takes the pilot by Rook's side, far below, inside its outer ring
## (so Sightings plays its reveal) but clear of its disc. Rook is 3100 px out along +x; at half
## parallax it sits halfway between the ship and where its orbit puts it, so it reads at half
## the true distance.
func test_day_one_passes_rooks_ring_far_below() -> void:
	var dalla: CrewRoute = CrewDays.routes(Progress.Stage.DAY_1)[0]
	var rook := Vector2(3100.0, 0.0)
	# Rook: 1600 authored, far_zoom 2 (HomeSystem.tscn)
	var far_radius := 1600.0 * PlanetDescent.far_scale(1600.0) * 2.0
	var points: Array[Vector2] = [Vector2.ZERO]
	points.append_array(Array(dalla.via))
	points.append(dalla.field)
	var nearest := INF
	for i in points.size() - 1:
		var at := Geometry2D.get_closest_point_to_segment(rook, points[i], points[i + 1])
		nearest = minf(nearest, at.distance_to(rook))
	var seen := nearest * PlanetDescent.FAR_PARALLAX
	assert_float(seen).is_less(far_radius * 2.7 * 0.85)
	assert_float(seen).is_greater(far_radius * 1.2)


func test_a_hauling_run_stacks_three_blocks_and_brings_them_to_the_bay() -> void:
	for at in [Vector2(2000, 0), Vector2(2150, 120), Vector2(2100, -150), Vector2(2300, 60)]:
		_scrap_at(at)
	await get_tree().process_frame
	var station := auto_free(Node2D.new()) as Node2D
	add_child(station)
	station.global_position = Vector2(0, 400)
	var intake := ScrapIntake.new()
	station.add_child(intake)
	var gs := auto_free(GameState.new()) as GameState
	add_child(gs)
	var stores := gs.stores
	var s := _worker("OLLO", Vector2(2000, 0))
	s.route.haul = 3
	assert_bool(_run(s, func() -> bool: return s.hauled_blocks().size() == 3, 240.0)).override_failure_message("three blocks stacked").is_true()
	var blocks := s.hauled_blocks()
	# Stacked nose to tail along the nose, not on top of each other
	var along := Vector2.from_angle(s.rotation)
	assert_float((blocks[1].global_position - blocks[0].global_position).dot(along)).is_greater(20.0)
	assert_float((blocks[2].global_position - blocks[1].global_position).dot(along)).is_greater(20.0)
	assert_bool(_run(s, func() -> bool: return s.phase == CrewShip.Phase.UNLOADING, 240.0)).is_true()
	assert_bool(_run(s, func() -> bool: return s.hauled_blocks().is_empty(), 30.0)).override_failure_message("all three let go").is_true()
	for b in blocks:
		assert_bool(b.is_in_group(ScrapIntake.CREW_TOW)).override_failure_message("taken by the bay").is_false()
	assert_int(gs.stores).override_failure_message("the pilot is paid nothing").is_equal(stores)
	assert_bool(_run(s, func() -> bool: return s.is_home(), 240.0)).override_failure_message("and he docks").is_true()


func test_a_recall_drops_a_hauled_stack() -> void:
	for at in [Vector2(2000, 0), Vector2(2150, 120), Vector2(2100, -150)]:
		_scrap_at(at)
	await get_tree().process_frame
	var s := _worker("OLLO", Vector2(2000, 0))
	s.route.haul = 3
	assert_bool(_run(s, func() -> bool: return s.hauled_blocks().size() >= 2, 240.0)).is_true()
	var blocks := s.hauled_blocks()
	s.recall()
	assert_array(s.hauled_blocks()).is_empty()
	await get_tree().process_frame
	for b in blocks:
		assert_bool(is_instance_valid(b)).is_false()


func test_ollo_hauls_three_every_prologue_day() -> void:
	for stage in [Progress.Stage.DAY_1, Progress.Stage.ORDINARY, Progress.Stage.HEADING, Progress.Stage.OPEN]:
		var ollo := CrewDays.routes(stage).filter(func(r: CrewRoute) -> bool: return r.callsign == "OLLO")
		assert_int(ollo.size()).is_equal(1)
		assert_int((ollo[0] as CrewRoute).haul).is_equal(3)
		for r: CrewRoute in CrewDays.routes(stage):
			if r.callsign != "OLLO":
				assert_int(r.haul).is_equal(0)


func test_a_hauling_run_leaves_the_good_scrap_alone() -> void:
	var good := _scrap_at(Vector2(2000, 0))
	good.is_trophy = true
	var plain := _scrap_at(Vector2(2250, 0))
	await get_tree().process_frame
	var s := _worker("OLLO", Vector2(2000, 0))
	s.route.haul = 3
	assert_bool(_run(s, func() -> bool: return s.target_scrap() != null, 60.0)).is_true()
	assert_object(s.target_scrap()).is_same(plain)
