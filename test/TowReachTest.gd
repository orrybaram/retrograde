extends GdUnitTestSuite

## How far out a towed ship died (TowReach) picks what the crew and UNIT-7 say about it.


func test_reach_bands_by_distance_from_home() -> void:
	assert_int(TowReach.of(0.0)).is_equal(TowReach.Reach.NEAR)
	assert_int(TowReach.of(TowReach.NEAR - 1.0)).is_equal(TowReach.Reach.NEAR)
	assert_int(TowReach.of(TowReach.NEAR)).is_equal(TowReach.Reach.MID)
	assert_int(TowReach.of(TowReach.FAR - 1.0)).is_equal(TowReach.Reach.MID)
	assert_int(TowReach.of(TowReach.FAR)).is_equal(TowReach.Reach.FAR)
	assert_int(TowReach.of(50000.0)).is_equal(TowReach.Reach.FAR)


## The far edge is where the crew start yelling at strays.
func test_far_is_where_straying_starts() -> void:
	assert_float(TowReach.FAR).is_equal(CrewChatter.STRAY_CLEAR)


func test_unit_7_has_its_own_word_for_each_reach() -> void:
	var near := RobotRadio.towed_message(TowReach.Reach.NEAR)
	var mid := RobotRadio.towed_message(TowReach.Reach.MID)
	var far := RobotRadio.towed_message(TowReach.Reach.FAR)
	assert_object(mid).is_same(RobotRadio.MSG_TOWED)
	assert_str(String(near.id)).is_equal("towed_near")
	assert_str(String(far.id)).is_equal("towed_far")
	for conv: RadioConversation in [near, mid, far]:
		assert_bool(conv.once).is_false()
		assert_int(conv.lines.size()).is_greater(0)


func test_the_crew_have_lines_for_every_reach() -> void:
	assert_int(CrewLines.TOWED.size()).is_equal(TowReach.Reach.size())
	for pool: Array in CrewLines.TOWED:
		assert_int(pool.size()).is_greater(0)
