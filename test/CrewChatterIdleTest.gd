extends GdUnitTestSuite

## The crew's idle talk on shift (CrewChatter.play_idle, CrewLines.IDLE): an exchange is said
## whole and in order, the day's pool goes round once before anything repeats, and none
## plays once the storm has hit or day 3's shower has started building.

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
	_heard.append([line.callsign, line.text])


func _drain() -> void:
	while RobotRadio.crew_channel.is_active():
		RobotRadio.crew_advance()


func test_every_exchange_plays_whole_and_none_repeats_until_the_pool_is_through() -> void:
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	var pool: Array = CrewLines.IDLE[Progress.Stage.DAY_1]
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
	# The pool starts again only once it is through
	_heard.clear()
	_chatter.play_idle()
	_drain()
	assert_bool(_heard.is_empty()).is_false()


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
	assert_array(_heard).is_equal(CrewLines.STRAY)
	# Further out, still out there, and out again after a trip home: nothing more
	_chatter.stray_tick(CrewChatter.STRAY_AT * 2.0)
	_chatter.stray_tick(5000.0)
	_chatter.stray_tick(CrewChatter.STRAY_AT + 500.0)
	_drain()
	assert_array(_heard).is_equal(CrewLines.STRAY)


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
	assert_array(_heard).is_equal(CrewLines.TOWED[TowReach.Reach.MID][0])
	_heard.clear()
	_chatter.on_towed()
	_chatter.play_towed()
	_drain()
	assert_array(_heard).is_equal(CrewLines.TOWED[TowReach.Reach.MID][1])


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
		assert_array(_heard).is_equal(CrewLines.TOWED[step[0]][step[1]])
	assert_array(CrewLines.TOWED[TowReach.Reach.NEAR][0]).is_not_equal(CrewLines.TOWED[TowReach.Reach.FAR][0])


func test_nobody_is_left_to_rib_or_yell_after_the_storm() -> void:
	_gs.progress.set_stage(Progress.Stage.HEADING)
	_gs.progress.flag(Progress.STORM_HIT)
	_chatter.on_towed()
	assert_bool(_chatter.towed_owed).is_false()
