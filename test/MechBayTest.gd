extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## SRV-7's mechanical bay (MechBay) among the day's moments (CrewTalk): there from the first quiet
## day until the Foreman's service key goes in, after the story, taking one of the day's two, and
## kept through a reload. What it gives the manual's lock (Manual.key_columns) is here too.
## Walking about in it is StationPageTest's.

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


func test_it_stays_until_the_key_and_then_is_gone() -> void:
	for day in range(MechBay.FIRST_DAY, 40):
		assert_array(_ids(day)).contains([MechBay.ID])
		assert_int(_ids(day).size()).is_less_equal(CrewTalk.PER_DAY)
	for spot in MechBay.SPOTS:
		MechBay.do(_p, spot["id"])
	MechBay.do(_p, MechBay.KICK["id"])
	assert_array(_ids(9)).override_failure_message("all of it found, the key not in: still there").contains([MechBay.ID])
	_p.flag(Progress.SERVICE_KEY)
	for day in range(1, 40):
		assert_array(_ids(day)).not_contains([MechBay.ID])


func test_the_story_comes_first_and_it_takes_the_other_place() -> void:
	_p.flag(Progress.JOB_TOLD)
	assert_array(_ids(6)).contains_exactly(["story_job", MechBay.ID])


## On a day with two chats it stands in for one of them.
func test_it_is_one_of_the_days_two() -> void:
	assert_array(_ids(6)).contains([MechBay.ID])
	assert_int(_ids(6).size()).is_equal(2)


func test_the_drawer_waits_for_every_spot_and_every_spot_stays() -> void:
	var ids := func() -> Array: return MechBay.offers(_p).map(func(o: Dictionary) -> String: return o["id"])
	var texts := func() -> Array: return MechBay.offers(_p).map(func(o: Dictionary) -> String: return Said.t(o["text"]))
	assert_array(Said.t(MechBay.enter_lines(_p))).is_equal(Said.t(MechBay.ENTER))
	assert_array(ids.call()).contains_exactly(["tarp", "drawers", "lockers", "bench", "coat", "leave"])
	for spot in ["coat", "lockers", "tarp", "bench", "drawers"]:
		assert_array(ids.call()).not_contains(["kick"])
		MechBay.do(_p, spot)
		_p = _p.resumed()
		assert_array(Said.t(MechBay.enter_lines(_p))).is_equal(Said.t(MechBay.ENTER_AGAIN))
	assert_array(ids.call()).contains_exactly(["tarp", "drawers", "lockers", "bench", "coat", "kick", "leave"])
	assert_array(texts.call()).contains(["Look under the bench again", "Give the bottom drawer a kick"])
	MechBay.do(_p, "kick")
	_p = _p.resumed()
	assert_array(texts.call()).contains(["Look in the bottom drawer again"])
	assert_array(Said.t(MechBay.enter_lines(_p))).is_equal(Said.t(MechBay.ENTER_OPEN))


## Nothing in the bay is marked: the pilot reads it, not a list.
func test_no_line_marks_a_word() -> void:
	for spot in MechBay.SPOTS + [MechBay.KICK, MechBay.LEAVE]:
		for line in Said.t(spot["lines"]):
			assert_str(line[1]).not_contains("*")
	for line in Said.t(MechBay.ENTER + MechBay.ENTER_AGAIN + MechBay.ENTER_OPEN):
		assert_str(line[1]).not_contains("*")


## The lock offers the manual's pair, then a word and a number from each find in the order found:
## the lockers give none, and the columns end six and six.
func test_what_the_lock_offers() -> void:
	assert_array(Manual.key_columns(_p)).is_equal(Manual.KEY_START)
	for spot in ["bench", "lockers", "coat"]:
		MechBay.do(_p, spot)
	assert_array(Manual.key_columns(_p)).is_equal([["ADMIN", "PASSWORD", "BOSS", "PICKLE", "FOREMAN"], ["1234", "0000", "1", "3", "214"]])
	for spot in ["tarp", "drawers", "kick", "bench"]:
		MechBay.do(_p, spot)
	var cols := Manual.key_columns(_p.resumed())
	assert_array(cols).is_equal([["ADMIN", "PASSWORD", "BOSS", "PICKLE", "FOREMAN", "CUTTER", "FORK", "R.I.P."], ["1234", "0000", "1", "3", "214", "11", "40", "1039"]])


## The key's halves are in different spots, and the wrong number is in a third.
func test_the_halves_are_apart() -> void:
	assert_array(MechBay.finds("bench")).contains([Manual.KEY[0]]).not_contains([Manual.KEY[1]])
	assert_array(MechBay.finds("coat")).contains([Manual.KEY[1]]).not_contains([Manual.KEY[0]])
	assert_array(MechBay.finds("lockers")).is_empty()


func test_the_storm_takes_it() -> void:
	_p.set_stage(Progress.Stage.POST_STORM)
	assert_array(_ids(9)).contains_exactly(["galley"])
