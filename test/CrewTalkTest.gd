extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## The moments aboard SRV-7 (CrewTalk): at most two a day, never one person twice, nothing read
## coming back, one passed up going to the back of the line, only people who are aboard, the
## story's moment for where things stand, the line the pilot comes in to, and all of it kept
## through a reload.

var _p: Progress
var _store: Progress.Store


func before_test() -> void:
	_store = Progress.MemoryStore.new()
	_p = Progress.new(_store)
	_p.set_stage(Progress.Stage.ORDINARY)
	_p.flag(Progress.SERVICE_KEY)  # the mechanical bay done with: these are the crew's (MechBayTest)


func _everyone(_who: String) -> bool:
	return true


func _nobody_flying(who: String) -> bool:
	return who in ["FOREMAN", "BEX"]


func _ids(day: int, is_in := _everyone) -> Array:
	return CrewTalk.moments(_p, day, is_in).map(func(m: Dictionary) -> String: return m["id"])


## Puts the day's moments up and reads every one, the list asked for again after each, as the
## page does. Returns what was read.
func _read_day(day: int, is_in := _everyone) -> Array:
	var read := []
	while true:
		var up := CrewTalk.moments(_p, day, is_in)
		CrewTalk.note_offered(_p, day, up)
		if up.is_empty():
			return read
		CrewTalk.hear(_p, day, up[0]["id"])
		read.append(up[0]["id"])
	return read


func test_a_day_has_its_own_number_of_chats() -> void:
	var counts := []
	for day in range(1, 7):
		counts.append(_read_day(day).size())
	assert_array(counts).contains_exactly([1, 2, 1, 0, 1, 2])


func test_nothing_read_comes_back() -> void:
	for is_in: Callable in [_everyone, _nobody_flying]:
		_p = Progress.new()
		_p.set_stage(Progress.Stage.ORDINARY)
		_p.flag(Progress.SERVICE_KEY)
		var read := []
		for day in range(1, 40):
			read.append_array(_read_day(day, is_in))
		var once := {}
		for id in read:
			once[id] = true
		assert_int(once.size()).is_equal(read.size())
		assert_int(read.size()).is_equal(CrewTalk.CHATS.filter(func(c: Dictionary) -> bool: return is_in.call(c["who"])).size())


func test_two_moments_at_most_and_never_one_person_twice() -> void:
	_p.flag(Progress.JOB_TOLD)
	for day in range(1, 40):
		var who := _read_day(day).map(func(id: String) -> String: return CrewTalk._moment(id)["who"])
		assert_int(who.size()).is_less_equal(CrewTalk.PER_DAY)
		if who.size() == 2:
			assert_str(who[0]).is_not_equal(who[1])


func test_the_story_takes_one_of_the_days_two() -> void:
	_p.flag(Progress.JOB_TOLD)
	assert_array(_ids(2)).contains_exactly(["story_job", "pot"])
	CrewTalk.hear(_p, 2, "story_job")
	assert_array(_ids(2)).contains_exactly(["pot"])


func test_a_chat_passed_up_goes_to_the_back_of_the_line() -> void:
	var first := CrewTalk.moments(_p, 1, _everyone)
	CrewTalk.note_offered(_p, 1, first)
	assert_array(_ids(1)).contains_exactly(["pot"])  # still there later the same day
	var seen := ["pot"]
	for day in range(2, 7):
		var up := CrewTalk.moments(_p, day, _everyone)
		CrewTalk.note_offered(_p, day, up)
		for m in up:
			assert_array(seen).not_contains([m["id"]])
			seen.append(m["id"])


func test_only_people_who_are_aboard() -> void:
	for day in range(1, 40):
		for id in _read_day(day, _nobody_flying):
			assert_array(["FOREMAN", "BEX"]).contains([CrewTalk._moment(id)["who"]])


func test_the_foreman_on_moss_waits_for_his_first_visit() -> void:
	for c in CrewTalk.CHATS:
		if c["id"] != "moss":
			CrewTalk.hear(_p, 1 + Calendar.FIRST_DAY * 100, c["id"])
	assert_array(_ids(1)).is_empty()
	assert_array(_ids(2)).contains_exactly(["moss"])


func test_the_storys_moment_follows_the_ledger() -> void:
	assert_str(CrewTalk.story_id(_p)).is_equal("")
	_p.flag(Progress.JOB_TOLD)
	assert_str(CrewTalk.story_id(_p)).is_equal("story_job")
	_p.mark(Progress.OWNED_GEAR, Gear.CELL)
	assert_str(CrewTalk.story_id(_p)).is_equal("story_cell")
	# The morning he gives the heading, before he has said it
	_p.set_stage(Progress.Stage.HEADING)
	assert_str(CrewTalk.story_id(_p)).is_equal("")
	_p.flag(Progress.SIGNAL_FOUND)
	assert_str(CrewTalk.story_id(_p)).is_equal("story_signal")
	_p.mark(Progress.ARTIFACT_OUT, "TALLOW")
	assert_str(CrewTalk.story_id(_p)).is_equal("story_stone")
	_p.mark(Progress.FITTED_STONES, str(GateChunks.STONE_1))
	assert_str(CrewTalk.story_id(_p)).is_equal("story_fitted")
	for id in GateChunks.COUNT:
		_p.mark(Progress.FITTED_STONES, str(id))
	assert_str(CrewTalk.story_id(_p)).is_equal("")  # no holes left


## Older saves had the stone taken in at the bay: it never went in the ring.
func test_an_old_save_with_the_job_done_has_no_stone_to_talk_about() -> void:
	_p.mark(Progress.ARTIFACT_OUT, "TALLOW")
	_p.flag(Progress.TALLOW_DONE)
	assert_str(CrewTalk.story_id(_p)).is_equal("")


func test_the_storys_moments_are_never_with_someone_who_flies() -> void:
	for id in CrewTalk.STORY:
		assert_bool(CrewTalk.STORY[id]["who"] in CrewDays.BERTHS).is_false()


## Every exchange opens on the part of the ship it is in, each with its own line and reply.
func test_every_moment_opens_on_its_place_in_its_own_words() -> void:
	var openings := {}
	var replies := {}
	var all: Array = Said.t(CrewTalk.CHATS + [CrewTalk.GALLEY] + CrewTalk.STORY.values())
	for m in all:
		assert_str(m["lines"][0][0]).is_equal("")
		assert_str((m["lines"][0][1] as String).to_upper()).starts_with("THE " + m["place"])
		openings[m["lines"][0][1]] = true
		replies[m["text"]] = true
	assert_int(openings.size()).is_equal(all.size())
	assert_int(replies.size()).is_equal(all.size())


func test_the_scene_is_long_once_then_the_days_then_short() -> void:
	assert_array(Said.t(CrewTalk.arrive(_p, 1))).is_equal(Said.t(CrewTalk.ARRIVE_FIRST))
	assert_array(Said.t(CrewTalk.arrive(_p, 1))).is_equal(Said.t(CrewTalk.ARRIVE_AGAIN))
	assert_str(Said.t(CrewTalk.arrive(_p, 2))[0][1]).is_equal(Said.t(CrewTalk.DAYS[1]["arrive"]))
	assert_array(Said.t(CrewTalk.arrive(_p, 2))).is_equal(Said.t(CrewTalk.ARRIVE_AGAIN))


func test_a_reload_brings_nothing_back_and_gives_no_more() -> void:
	CrewTalk.arrive(_p, 1)
	assert_array(_read_day(1)).contains_exactly(["pot"])
	_p = _p.resumed()
	assert_array(_ids(1)).is_empty()
	assert_array(Said.t(CrewTalk.arrive(_p, 1))).is_equal(Said.t(CrewTalk.ARRIVE_AGAIN))


func test_after_the_storm_there_is_only_the_galley_once() -> void:
	_p.set_stage(Progress.Stage.POST_STORM)
	assert_array(Said.t(CrewTalk.arrive(_p, 9))).is_equal(Said.t(CrewTalk.ARRIVE_EMPTY))
	assert_array(_ids(9)).contains_exactly(["galley"])
	CrewTalk.hear(_p, 9, "galley")
	assert_array(_ids(9)).is_empty()
	assert_array(_ids(10)).is_empty()
