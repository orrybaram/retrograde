extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## The CALLOW's seeds traded to MOSS for the stone that held his hatch (chunk STONE_3 of the
## Veld Gate): the one reply they add to his talk, his word by how many hard knocks they took,
## one trade only however the talk ends, his hatch after it, and the stone off his berth, which
## is never lost and never two (MossCarrier.ensure_stone).

const SAVE_FILE := "user://seeds_trade_test_save.cfg"
const REPLY := "I've got something you might want."
const ROCK := "What's the rock by the hatch?"
const HATCH := "What's holding the hatch now?"

var _gs: GameState
var _ship: Ship
var _station: SpaceStation
var _dialogue: SpacePortDialogue
var _was_active: bool
var _was_file: String
var _saves := 0


func before_test() -> void:
	_was_active = Playtest.active
	_was_file = Pilots.save_file
	Playtest.active = true
	Pilots.save_file = SAVE_FILE
	RobotRadio.reset()
	MossCarrier.force = MossCarrier.Force.AUTO
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	add_child(_ship)
	_ship.global_position = Vector2(50000, 50000)
	_station = load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	add_child(_station)
	_gs.progress.set_stage(Progress.Stage.ORDINARY)
	Gear.start(_gs.progress)
	_gs.make_station_intact()
	Calendar.restore(2)
	TraderPage.forget()
	await get_tree().process_frame
	_carrier().refresh()
	_dialogue = load("res://ui/SpacePortDialogue.tscn").instantiate() as SpacePortDialogue
	add_child(_dialogue)
	_saves = 0
	_dialogue.purchased.connect(func() -> void: _saves += 1)


func after_test() -> void:
	_dialogue.free()
	for stone in _stones():
		stone.free()
	await get_tree().process_frame
	_station.free()
	_ship.free()
	RobotRadio.reset()
	Calendar.restore(Calendar.FIRST_DAY)
	Playtest.active = _was_active
	Pilots.save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


func _carrier() -> MossCarrier:
	return MossCarrier.find(get_tree())


func _talk() -> TalkLog:
	return _dialogue.trader_page().talk()


func _open() -> void:
	_dialogue.open_at_trader()
	_talk().skip()


func _replies() -> Array:
	return Array(_talk().replies())


## Picks the reply `text`, leaving his answer typing.
func _pick(text: String) -> void:
	var at := _replies().find(text)
	assert_int(at).override_failure_message("no reply %s in %s" % [text, _replies()]).is_not_negative()
	_talk()._choose(at)


func _stones() -> Array[ScrapBlock]:
	var out: Array[ScrapBlock] = []
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.chunk == GateChunks.STONE_3 and not block.is_queued_for_deletion():
			out.append(block)
	return out


func _traded() -> void:
	_gs.progress.hold_seeds(0)
	_gs.progress.flag(Progress.SEEDS_TRADED)


## The ring come by, and MOSS met once before today.
func _rock_noticed() -> void:
	_gs.progress.mark(Progress.IDENTIFIED_GATES, "Sun/Veld")
	_gs.progress.mark(Progress.MOSS_MET, "1")


func _rock_described() -> bool:
	return Said.t(MossTalk.ARRIVE_ROCK[0][1]) in Array(_talk().transcript())


# --- The stone by the hatch --------------------------------------------------------------

func test_the_rock_waits_for_the_ring_and_a_second_meeting() -> void:
	_gs.progress.mark(Progress.IDENTIFIED_GATES, "Sun/Veld")
	for i in 2:  # back aboard the same day is the same meeting
		_open()
		assert_bool(_rock_described()).is_false()
		assert_array(_replies()).not_contains([ROCK])
		_dialogue.close_dialogue()
	Calendar.restore(5)
	_open()
	assert_bool(_rock_described()).is_true()
	assert_array(_replies()).contains([ROCK])


func test_the_rock_waits_for_the_ring_however_often_they_meet() -> void:
	for day in [2, 5, 8]:
		Calendar.restore(day)
		_open()
		assert_bool(_rock_described()).is_false()
		assert_array(_replies()).not_contains([ROCK])
		_dialogue.close_dialogue()


func test_the_rock_is_described_until_asked_about() -> void:
	_rock_noticed()
	_open()
	assert_bool(_rock_described()).is_true()
	_pick(ROCK)
	_talk().skip()
	assert_str(_talk().last_said("MOSS")).contains("Not for sale")
	_dialogue.close_dialogue()
	Calendar.restore(5)
	_open()
	assert_bool(_rock_described()).is_false()
	assert_array(_replies()).contains([ROCK])


func test_the_seeds_traded_before_the_rock_was_noticed() -> void:
	_gs.progress.hold_seeds(0)
	_open()
	_pick(REPLY)
	_talk().skip()
	assert_array(Array(_talk().transcript())).contains([Said.t(MossTalk.SEEDS_STONE_UNSEEN)])
	assert_str(_talk().last_said("MOSS")).is_equal(Said.t(MossTalk.SEEDS_UNASKED))


# --- The reply ---------------------------------------------------------------------------

func test_without_the_seeds_his_talk_is_as_ever() -> void:
	_open()
	assert_array(_replies()).is_equal(["What've you got?", "Who are you, exactly?",
		"What's with all the plants?", "I should get back."])
	_pick("What's with all the plants?")
	_talk().skip()
	assert_array(_replies()).is_equal(["What've you got?", "Who are you, exactly?",
		"What's with all the plants?", "Why does it smell like mint in here?", "I should get back."])


## What he has been asked stays dim on a later visit, where he answers it again in full, and what
## it brought up is still there. His stock never dims.
func test_what_was_asked_is_dim_from_then_on() -> void:
	var saves := [0]
	_dialogue.purchased.connect(func() -> void: saves[0] += 1)
	_open()
	assert_array(Array(_talk().dimmed())).is_empty()
	_pick("What's with all the plants?")
	assert_int(saves[0]).is_equal(1)
	_talk().skip()
	assert_array(Array(_talk().dimmed())).contains_exactly(["What's with all the plants?"])
	_dialogue.close_dialogue()
	Calendar.restore(5)
	_open()
	assert_array(Array(_talk().dimmed())).contains_exactly(["What's with all the plants?"])
	assert_array(_replies()).contains(["Why does it smell like mint in here?"])
	_pick("What's with all the plants?")
	_talk().skip()
	assert_str(_talk().last_said("MOSS")).is_equal(Said.t(MossTalk.ANSWERS["plants"][1][1]))


func test_found_but_not_home_is_no_reply() -> void:
	_gs.progress.flag(Progress.SEEDS_FOUND)
	_open()
	assert_array(_replies()).not_contains([REPLY])


func test_the_seeds_add_one_reply_before_leaving() -> void:
	_gs.progress.hold_seeds(0)
	_open()
	assert_array(_replies()).is_equal(["What've you got?", "Who are you, exactly?",
		"What's with all the plants?", REPLY, "I should get back."])


# --- His word on them ----------------------------------------------------------------------

func test_his_word_by_the_knocks_they_took() -> void:
	var words := {0: MossTalk.SEEDS_WHOLE, 1: MossTalk.SEEDS_SHAKEN, 3: MossTalk.SEEDS_SHAKEN,
		4: MossTalk.SEEDS_BATTERED, 40: MossTalk.SEEDS_BATTERED}
	for bumps: int in words:
		assert_str(Said.t(MossTalk.seeds_word(bumps))).override_failure_message("%d bumps" % bumps).is_equal(Said.t(words[bumps]))


func test_the_trade_says_the_ledgers_count() -> void:
	_gs.progress.hold_seeds(4)
	_rock_noticed()
	_open()
	_pick(ROCK)
	_talk().skip()
	_pick(REPLY)
	_talk().skip()
	var said := Array(_talk().transcript())
	assert_array(said).contains(["MOSS: " + Said.t(MossTalk.SEEDS_BATTERED)])
	assert_str(_talk().last_said("MOSS")).is_equal("Not for credits, I said.")


## He has no history with them, and nobody explains: not the pod's ship nor the Gate is named.
func test_nothing_is_explained() -> void:
	for bumps in [0, 2, 5]:
		var text := str(Said.t(MossTalk.seeds_lines(bumps) + MossTalk.seeds_lines(bumps, false, false))).to_upper()
		for word in ["CALLOW", "GATE", "VELD", "REMEMBER"]:
			assert_str(text).not_contains(word)


# --- Once ------------------------------------------------------------------------------------

func test_the_trade_is_whole_before_a_word_is_typed() -> void:
	_gs.progress.hold_seeds(0)
	_open()
	_pick(REPLY)
	assert_bool(_talk().busy()).is_true()
	assert_bool(_gs.progress.flagged(Progress.SEEDS_TRADED)).is_true()
	assert_bool(_gs.progress.flagged(Progress.SEEDS_HELD)).override_failure_message("held stays, or the pod refills").is_true()
	assert_int(_stones().size()).is_equal(1)
	assert_int(_saves).is_equal(1)


func test_leaving_mid_sentence_neither_loses_the_stone_nor_gives_two() -> void:
	_gs.progress.hold_seeds(0)
	_open()
	_pick(REPLY)
	_dialogue.close_dialogue()
	_open()
	assert_array(_replies()).not_contains([REPLY])
	assert_int(_stones().size()).is_equal(1)
	_dialogue.trader_page()._trade_seeds()
	assert_int(_stones().size()).is_equal(1)
	assert_int(_saves).is_equal(1)


func test_his_hatch_after_the_trade_now_and_on_later_visits() -> void:
	_gs.progress.hold_seeds(0)
	_rock_noticed()
	_open()
	_pick(ROCK)
	_talk().skip()
	_pick(REPLY)
	_talk().skip()
	assert_array(_replies()).not_contains([ROCK, REPLY])
	_pick(HATCH)
	_talk().skip()
	assert_str(_talk().last_said("MOSS")).is_equal(Said.t(MossTalk.ANSWERS["hatch"][1][1]))
	Calendar.restore(5)
	_dialogue.close_dialogue()
	_open()
	assert_array(_replies()).contains([HATCH])
	assert_array(_replies()).not_contains([ROCK, REPLY])


func test_the_trade_is_kept_in_the_ledger_of_a_save() -> void:
	var store := Progress.MemoryStore.new()
	var ledger := Progress.new(store)
	ledger.hold_seeds(2)
	ledger.flag(Progress.SEEDS_TRADED)
	var back := Progress.new(store).resumed()
	assert_bool(back.flagged(Progress.SEEDS_TRADED)).is_true()
	assert_int(back.seed_bumps()).is_equal(2)


# --- The stone ---------------------------------------------------------------------------------

func test_no_stone_before_the_trade() -> void:
	_gs.progress.hold_seeds(0)
	EventBus.planets_restored.emit()
	assert_array(_stones()).is_empty()


func test_the_stone_hangs_clear_of_everything_by_the_berth() -> void:
	_traded()
	_carrier().ensure_stone()
	var stone := _stones()[0]
	assert_bool(stone.lodged).is_true()
	assert_vector(stone.global_position).is_equal_approx(_carrier().to_global(MossCarrier.STONE_AT), Vector2(0.5, 0.5))
	var reach := 60.0
	assert_bool(MossCarrier.BOUNDS.grow(reach).has_point(MossCarrier.STONE_AT)).is_false()
	# Off to the side of the way out, and in sight of it
	assert_float(MossCarrier.STONE_AT.x - MossCarrier.BERTH_AT.x).is_greater(120.0)
	assert_float(MossCarrier.STONE_AT.distance_to(MossCarrier.BERTH_AT)).is_less(350.0)
	# Out of sight of SRV-7's bays, so nothing about it is said where it hangs
	for node in get_tree().get_nodes_in_group("scrap_intakes"):
		assert_float(stone.global_position.distance_to((node as ScrapIntake).intake_point(stone))).is_greater(600.0)


func test_the_stone_is_made_again_whether_he_is_in_or_not() -> void:
	_traded()
	Calendar.restore(3)
	_carrier().refresh()
	assert_bool(_carrier().present).is_false()
	EventBus.planets_restored.emit()
	assert_int(_stones().size()).is_equal(1)
	EventBus.planets_restored.emit()
	assert_int(_stones().size()).override_failure_message("never a second").is_equal(1)


func test_a_lodged_stone_from_a_save_is_lodged_again() -> void:
	_traded()
	_carrier().ensure_stone()
	var row := _stones()[0].to_row()
	_stones()[0].free()
	row["lodged_y"] = 265.0  # a save from when he parked under SRV-7
	var back := Freight.from_row(self, row) as ScrapBlock
	assert_object(back.lodged_in).is_null()
	EventBus.planets_restored.emit()
	assert_int(_stones().size()).is_equal(1)
	assert_object(back.lodged_in).is_same(_carrier())
	assert_vector(back.lodged_offset).is_equal_approx(MossCarrier.STONE_AT, Vector2(0.5, 0.5))


func test_a_stone_taken_away_stays_where_it_was_left() -> void:
	_traded()
	var stone := ScrapBlock.make_chunk(GateChunks.STONE_3)
	add_child(stone)
	stone.global_position = Vector2(9000, 0)
	EventBus.planets_restored.emit()
	assert_int(_stones().size()).is_equal(1)
	assert_bool(stone.lodged).is_false()


func test_a_fitted_stone_is_never_made_again() -> void:
	_traded()
	_gs.progress.mark(Progress.FITTED_STONES, str(GateChunks.STONE_3))
	EventBus.planets_restored.emit()
	assert_array(_stones()).is_empty()
