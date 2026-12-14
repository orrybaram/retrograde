extends GdUnitTestSuite

## SRV-7's mechanical bay (MechBay) among the day's moments (CrewTalk): there from the first quiet
## day until the disc is found, after the story, taking one of the day's two, and kept through a
## reload. Walking about in it is StationPageTest's.

var _p: Progress


func before_test() -> void:
	_p = Progress.new(Progress.MemoryStore.new())
	_p.set_stage(Progress.Stage.ORDINARY)


func _ids(day: int) -> Array:
	return CrewTalk.moments(_p, day, func(_who: String) -> bool: return true).map(
		func(m: Dictionary) -> String: return m["id"])


func test_it_comes_up_on_the_first_quiet_day() -> void:
	var quiet := -1
	for day in range(Calendar.FIRST_DAY, 10):
		if CrewTalk._day(day)["chats"] == 0:
			quiet = day
			break
	assert_int(quiet).is_equal(MechBay.FIRST_DAY)
	for day in range(1, MechBay.FIRST_DAY):
		assert_array(_ids(day)).not_contains([MechBay.ID])
	assert_array(_ids(MechBay.FIRST_DAY)).contains_exactly([MechBay.ID])


func test_it_stays_until_the_disc_and_then_is_gone() -> void:
	for day in range(MechBay.FIRST_DAY, 40):
		assert_array(_ids(day)).contains([MechBay.ID])
		assert_int(_ids(day).size()).is_less_equal(CrewTalk.PER_DAY)
	MechBay.do(_p, MechBay.LOAD["id"])
	for day in range(1, 40):
		assert_array(_ids(day)).not_contains([MechBay.ID])


func test_the_story_comes_first_and_it_takes_the_other_place() -> void:
	_p.flag(Progress.JOB_TOLD)
	assert_array(_ids(6)).contains_exactly(["story_job", MechBay.ID])
	MechBay.do(_p, MechBay.LOAD["id"])
	CrewTalk.hear(_p, 6, MechBay.ID)
	CrewTalk.hear(_p, 6, "story_job")
	assert_array(_ids(6)).override_failure_message("two today already").is_empty()


## On a day with two chats it stands in for one of them, found or not.
func test_it_is_one_of_the_days_two() -> void:
	assert_int(_ids(6).size()).is_equal(2)
	MechBay.do(_p, MechBay.LOAD["id"])
	CrewTalk.hear(_p, 6, MechBay.ID)
	assert_int(_ids(6).size()).is_equal(1)


func test_the_drawer_waits_for_every_spot_and_is_kept() -> void:
	var ids := func() -> Array: return MechBay.offers(_p).map(func(o: Dictionary) -> String: return o["id"])
	assert_array(MechBay.enter_lines(_p)).is_equal(MechBay.ENTER)
	for spot in ["lockers", "tarp", "drawers"]:
		assert_array(ids.call()).contains([spot]).not_contains(["kick"])
		MechBay.do(_p, spot)
		_p = _p.resumed()
		if spot != "drawers":
			assert_array(MechBay.enter_lines(_p)).is_equal(MechBay.ENTER_AGAIN)
	assert_array(MechBay.enter_lines(_p)).is_equal(MechBay.ENTER_STUCK)
	assert_array(ids.call()).contains_exactly(["kick", "leave"])
	MechBay.do(_p, "kick")
	_p = _p.resumed()
	assert_array(ids.call()).contains_exactly(["load", "leave"])
	assert_array(MechBay.enter_lines(_p)).is_equal(MechBay.ENTER_DISC)
	assert_array(_ids(9)).override_failure_message("found, not loaded: still there").contains([MechBay.ID])


func test_the_storm_takes_it() -> void:
	_p.set_stage(Progress.Stage.POST_STORM)
	assert_array(_ids(9)).contains_exactly(["galley"])
