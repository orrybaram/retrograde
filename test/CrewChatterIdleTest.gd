extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## The crew's idle talk on shift (CrewChatter.play_idle, CrewLines.IDLE): an exchange is said
## whole and in order, nothing repeats across days or reloads, the channel stays quiet once a
## pool is spent, and none plays once the storm has hit or day 3's shower has started building.

var _gs: GameState
var _chatter: CrewChatter
var _heard: Array = []


func before_test() -> void:
	RobotRadio.reset()
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_chatter = auto_free(CrewChatter.new()) as CrewChatter
	_chatter.set_process(false)
	add_child(_chatter)
	_heard.clear()
	RobotRadio.crew_line_started.connect(_on_line)


func after_test() -> void:
	RobotRadio.crew_line_started.disconnect(_on_line)
	RobotRadio.reset()


func _on_line(line: RadioLine, _vars: Dictionary) -> void:
	_heard.append([line.callsign, line.display_text()])


func _drain() -> void:
	while RobotRadio.crew_channel.is_active():
		RobotRadio.crew_advance()


func test_every_exchange_plays_whole_and_none_repeats_until_the_pool_is_through() -> void:
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	var pool: Array = Said.t(CrewLines.IDLE[Progress.Stage.DAY_1])
	var expected := []
	for exchange in pool:
		for line in exchange:
			expected.append(line)
	for i in pool.size():
		_chatter.play_idle()
		_drain()
	assert_int(_heard.size()).is_equal(expected.size())
	for line in expected:
		assert_array(_heard).contains([line])
	# Each two-line exchange comes in its own order, back to back
	for exchange in pool:
		if exchange.size() < 2:
			continue
		var at := _heard.find(exchange[0])
		assert_array(_heard[at + 1]).is_equal(exchange[1])
	# Once the pool is through, nothing repeats: the crew stay quiet
	_heard.clear()
	_chatter.play_idle()
	_drain()
	assert_array(_heard).is_empty()


func test_heard_idle_lines_do_not_repeat_after_reload_or_across_shared_stages() -> void:
	_gs.progress.set_stage(Progress.Stage.JOB)
	var pool: Array = CrewLines.pool(CrewLines.IDLE, Progress.Stage.JOB)
	for i in 4:
		_chatter.play_idle()
		_drain()
	var before_reload := _heard.duplicate()
	var saved_seen := RobotRadio.seen_ids()
	# Simulate a reload onto a later stage that shares ORDINARY's pool
	RobotRadio.reset()
	RobotRadio.load_seen(saved_seen)
	_gs.progress.set_stage(Progress.Stage.OPEN)
	var fresh_chatter := auto_free(CrewChatter.new()) as CrewChatter
	fresh_chatter.set_process(false)
	add_child(fresh_chatter)
	_heard.clear()
	for i in pool.size() + 2:
		fresh_chatter.play_idle()
		_drain()
	for line in before_reload:
		assert_array(_heard).not_contains([line])
	var total_lines := 0
	for exchange in pool:
		total_lines += exchange.size()
	assert_int(before_reload.size() + _heard.size()).is_equal(total_lines)


func test_the_wait_is_rolled_again_after_each_line() -> void:
	_gs.progress.set_stage(Progress.Stage.ORDINARY)
	_chatter.idle_in = 0.0
	_chatter.play_idle()
	assert_float(_chatter.idle_in).is_between(CrewChatter.IDLE_GAP.x, CrewChatter.IDLE_GAP.y)


func test_no_idle_talk_after_the_storm_or_once_the_shower_builds() -> void:
	_gs.progress.set_stage(Progress.Stage.HEADING)
	_gs.progress.flag(Progress.STORM_HIT)
	assert_bool(_chatter.idle_open()).is_false()


func test_none_after_the_prologue() -> void:
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	assert_bool(_chatter.idle_open()).is_false()
	_chatter.play_idle()
	_drain()
	assert_array(_heard).is_empty()


# --- Looking after the pilot ----------------------------------------------------------------

func test_the_crew_yell_at_a_stray_pilot_once_and_never_again() -> void:
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	_chatter.stray_tick(CrewChatter.STRAY_AT - 100.0)
	assert_array(_heard).is_empty()
	_chatter.stray_tick(CrewChatter.STRAY_AT + 500.0)
	_drain()
	assert_array(_heard).is_equal(Said.t(CrewLines.STRAY))
	# Further out, still out there, and out again after a trip home: nothing more
	_chatter.stray_tick(CrewChatter.STRAY_AT * 2.0)
	_chatter.stray_tick(5000.0)
	_chatter.stray_tick(CrewChatter.STRAY_AT + 500.0)
	_drain()
	assert_array(_heard).is_equal(Said.t(CrewLines.STRAY))


## The TALLOW is the pilot's to find from day 1: no yell on the way out to her, signal or not.
func test_nobody_yells_at_a_pilot_out_by_the_tallow() -> void:
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	var home := auto_free(Node2D.new()) as Node2D
	home.add_to_group("space_stations")
	add_child(home)
	assert_float(_chatter.distance_out(Vector2(12000, 0))).is_equal_approx(12000.0, 1.0)
	var tallow := auto_free(Node2D.new()) as Node2D
	tallow.add_to_group("big_derelicts")
	tallow.position = Vector2(10000, 0)
	add_child(tallow)
	assert_float(_chatter.distance_out(Vector2(12000, 0))).is_equal_approx(2000.0, 1.0)
	assert_float(_chatter.distance_out(Vector2(-12000, 0))).is_equal_approx(12000.0, 1.0)


func test_a_tow_gets_the_pilot_an_earful_and_the_next_a_different_one() -> void:
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	_chatter.on_towed()
	assert_bool(_chatter.towed_owed).is_true()
	_chatter.play_towed()
	_drain()
	assert_array(_heard).is_equal(Said.t(CrewLines.TOWED[TowReach.Reach.MID][0]))
	_heard.clear()
	_chatter.on_towed()
	_chatter.play_towed()
	_drain()
	assert_array(_heard).is_equal(Said.t(CrewLines.TOWED[TowReach.Reach.MID][1]))


## Dead in sight of the bay, out in the ring and past it: each its own earful, each going
## round its own lines.
func test_the_earful_is_for_how_far_out_the_ship_died() -> void:
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	# [reach, which of its exchanges]: a far tow doesn't move the near lines on
	for step in [[TowReach.Reach.NEAR, 0], [TowReach.Reach.FAR, 0], [TowReach.Reach.NEAR, 1]]:
		_heard.clear()
		_chatter.on_towed(step[0])
		_chatter.play_towed()
		_drain()
		assert_array(_heard).is_equal(Said.t(CrewLines.TOWED[step[0]][step[1]]))
	assert_array(Said.t(CrewLines.TOWED[TowReach.Reach.NEAR][0])).is_not_equal(Said.t(CrewLines.TOWED[TowReach.Reach.FAR][0]))


func test_nobody_is_left_to_rib_or_yell_after_the_storm() -> void:
	_gs.progress.set_stage(Progress.Stage.HEADING)
	_gs.progress.flag(Progress.STORM_HIT)
	_chatter.on_towed()
	assert_bool(_chatter.towed_owed).is_false()


func test_tow_ribbing_persists_across_reload_and_goes_quiet_once_spent() -> void:
	_gs.progress.set_stage(Progress.Stage.ORDINARY)
	var pool: Array = Said.t(CrewLines.TOWED[TowReach.Reach.NEAR])
	_chatter.on_towed(TowReach.Reach.NEAR)
	_chatter.play_towed()
	_drain()
	assert_array(_heard).is_equal(pool[0])
	var saved_seen := RobotRadio.seen_ids()
	RobotRadio.reset()
	RobotRadio.load_seen(saved_seen)
	var resumed := auto_free(CrewChatter.new()) as CrewChatter
	resumed.set_process(false)
	add_child(resumed)
	for i in range(1, pool.size()):
		_heard.clear()
		resumed.on_towed(TowReach.Reach.NEAR)
		assert_bool(resumed.towed_owed).is_true()
		resumed.play_towed()
		_drain()
		assert_array(_heard).is_equal(pool[i])
	# Spent: no repeat on the next tow at that reach
	_heard.clear()
	resumed.on_towed(TowReach.Reach.NEAR)
	assert_bool(resumed.towed_owed).is_false()
	resumed.play_towed()
	_drain()
	assert_array(_heard).is_empty()


func test_delivery_reactions_never_repeat_across_days_or_reloads_and_go_quiet_once_spent() -> void:
	Playtest.active = false
	_gs.progress.set_stage(Progress.Stage.ORDINARY)
	var first_pool: Array = Said.t(CrewLines.FIRST_DELIVERY[Progress.Stage.ORDINARY])
	var later_pool: Array = Said.t(CrewLines.DELIVERY[Progress.Stage.ORDINARY])
	var seen_first: Array = []
	for day in range(2, 2 + first_pool.size() + 2):
		Calendar.restore(day)
		_gs.progress.start_day(Progress.Stage.ORDINARY)
		_heard.clear()
		_gs.progress.record_delivery(10)
		_chatter._on_delivered()
		_drain()
		if day - 2 < first_pool.size():
			assert_array(_heard).is_equal([first_pool[day - 2]])
			assert_array(seen_first).not_contains([_heard[0]])
			seen_first.append(_heard[0])
		else:
			assert_array(_heard).is_empty()
	# Later deliveries on shift: survive reload and stop once the pool is spent
	var seen_later: Array = []
	for i in later_pool.size() + 3:
		if i == 2:
			var saved_seen := RobotRadio.seen_ids()
			RobotRadio.reset()
			RobotRadio.load_seen(saved_seen)
			_chatter = auto_free(CrewChatter.new()) as CrewChatter
			_chatter.set_process(false)
			add_child(_chatter)
		_heard.clear()
		_gs.progress.record_delivery(10)
		_chatter._since_reaction = CrewChatter.REACTION_GAP
		_chatter._on_delivered()
		_drain()
		if i < later_pool.size():
			assert_array(_heard).is_equal([later_pool[i]])
			assert_array(seen_later).not_contains([_heard[0]])
			seen_later.append(_heard[0])
		else:
			assert_array(_heard).is_empty()


func test_no_chatter_pool_has_duplicate_lines_or_colliding_keys() -> void:
	for pair: Array in [
		["idle_d1", CrewLines.IDLE[Progress.Stage.DAY_1]],
		["idle_ord", CrewLines.IDLE[Progress.Stage.ORDINARY]],
		["idle_head", CrewLines.IDLE[Progress.Stage.HEADING]],
		["first_d1", CrewLines.FIRST_DELIVERY[Progress.Stage.DAY_1]],
		["first_ord", CrewLines.FIRST_DELIVERY[Progress.Stage.ORDINARY]],
		["first_head", CrewLines.FIRST_DELIVERY[Progress.Stage.HEADING]],
		["deliv_d1", CrewLines.DELIVERY[Progress.Stage.DAY_1]],
		["deliv_ord", CrewLines.DELIVERY[Progress.Stage.ORDINARY]],
		["deliv_head", CrewLines.DELIVERY[Progress.Stage.HEADING]],
		["ping_dalla", CrewLines.PINGED["DALLA"]],
		["ping_ollo", CrewLines.PINGED["OLLO"]],
		["towed_near", CrewLines.TOWED[TowReach.Reach.NEAR]],
		["towed_mid", CrewLines.TOWED[TowReach.Reach.MID]],
		["towed_far", CrewLines.TOWED[TowReach.Reach.FAR]],
		["beer", CrewLines.BEER_CREW],
		["dalla_aboard", CrewLines.DALLA_ABOARD],
		["dalla_back_out", CrewLines.DALLA_BACK_OUT],
	]:
		var keys := {}
		var label: String = pair[0]
		var entries: Array = pair[1]
		for entry in entries:
			var k := CrewLines.seen_key(label, entry)
			assert_bool(keys.has(k)).override_failure_message("%s duplicate: %s" % [label, str(entry)]).is_false()
			keys[k] = true


## Saves from before the translation files: a line heard then is still heard now.
func test_old_saves_still_know_what_was_heard() -> void:
	assert_str(String(CrewLines.seen_key("ping_dalla", CrewLines.PINGED["DALLA"][0]))).is_equal("crew_ping_dalla_a27440e2f286")
	assert_str(String(CrewLines.seen_key("idle", CrewLines.IDLE[Progress.Stage.DAY_1][0]))).is_equal("crew_idle_c7cf529d2bd4")
	assert_str(String(CrewLines.seen_key("storm", CrewLines.STORM[0]))).is_equal("crew_storm_6232f301a45d")
