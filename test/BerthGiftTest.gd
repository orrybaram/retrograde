extends GdUnitTestSuite

## The Foreman's day-2 berth gift (#263): topping the tally on DAY_2 holds roll call while the
## pilot picks one of three items in the chatter log, the item shows on the berth as it is
## cycled, and taking it keeps it in the ledger. Every way out of the pick lets roll call go.
## The decoration on the berth, and the debris piece the storm will make of it.

const SAVE_FILE := "user://berth_gift_test_save.cfg"

var _gs: GameState
var _gift: BerthGift
var _deco: BerthDecoration
var _was_active: bool
var _was_file: String


func before_test() -> void:
	_was_active = Playtest.active
	_was_file = Playtest._save_file
	Playtest.active = true
	Playtest._save_file = SAVE_FILE
	RobotRadio.silence()
	RollCall._holds.clear()
	Rest.clear()
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_gs.progress.set_stage(Progress.Stage.DAY_2)
	Calendar.restore(Calendar.FIRST_DAY + Progress.Stage.DAY_2)
	Almanac.prologue_probe = func() -> bool: return _gs.progress.in_prologue()
	_gift = auto_free(BerthGift.new()) as BerthGift
	add_child(_gift)
	_deco = auto_free(BerthDecoration.new()) as BerthDecoration
	add_child(_deco)
	_deco.refresh()


func after_test() -> void:
	Almanac.prologue_probe = Callable()
	Calendar.restore(Calendar.FIRST_DAY)
	RollCall._holds.clear()
	RobotRadio.silence()
	Rest.clear()
	Playtest.active = _was_active
	Playtest._save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


## The pilot is in the berth for the night, as Rest.run has them while roll call plays.
func _resting() -> void:
	Rest._resting = true


## The tally has been read on `stage` and the choice row is up (if it was offered).
func _tally(stage: int, topped: bool) -> void:
	EventBus.tally_read.emit(stage, topped)
	await get_tree().process_frame
	await get_tree().process_frame


func _press(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	_gift._unhandled_input(ev)


# --- When it is offered --------------------------------------------------------------------

func test_topping_day_two_offers_the_gift_and_holds_roll_call() -> void:
	_resting()
	await _tally(Progress.Stage.DAY_2, true)
	assert_bool(_gift.is_offering()).is_true()
	assert_bool(RollCall.is_held()).is_true()
	assert_str(RobotRadio.crew_channel.current_line().callsign).is_equal("FOREMAN")
	assert_str(RobotRadio.crew_channel.current_line().display_text()).contains("Something for your berth")
	assert_int(_gift.phase).is_equal(BerthGift.Phase.CHOOSING)


func test_no_gift_on_day_one_or_when_day_two_was_not_topped() -> void:
	_resting()
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	await _tally(Progress.Stage.DAY_1, true)
	assert_bool(_gift.is_offering()).is_false()
	_gs.progress.set_stage(Progress.Stage.DAY_2)
	await _tally(Progress.Stage.DAY_2, false)
	assert_bool(_gift.is_offering()).is_false()
	assert_bool(RollCall.is_held()).is_false()
	assert_bool(RobotRadio.crew_channel.is_active()).is_false()


func test_the_gift_is_offered_once() -> void:
	_resting()
	await _tally(Progress.Stage.DAY_2, true)
	_gift.pick()
	RobotRadio.silence()
	await _tally(Progress.Stage.DAY_2, true)
	assert_bool(_gift.is_offering()).is_false()
	assert_bool(RollCall.is_held()).is_false()
	assert_bool(BerthGift.earned(_gs, Progress.Stage.DAY_2, true)).is_false()


# --- The pick ------------------------------------------------------------------------------

func test_cycling_shows_each_item_on_the_berth_round_the_three() -> void:
	_resting()
	await _tally(Progress.Stage.DAY_2, true)
	assert_str(_deco.kind).is_equal(BerthDecoration.LIGHTS)
	assert_bool(_deco.is_showing()).is_true()
	_press(&"menu_right")
	assert_str(_deco.kind).is_equal(BerthDecoration.PENNANT)
	_press(&"turn_right")
	assert_str(_deco.kind).is_equal(BerthDecoration.FERN)
	_press(&"menu_right")
	assert_str(_deco.kind).is_equal(BerthDecoration.LIGHTS)
	_press(&"menu_left")
	assert_str(_deco.kind).is_equal(BerthDecoration.FERN)
	assert_str(_gift.current()).is_equal(BerthDecoration.FERN)
	# Only a preview: nothing is kept until it is taken
	assert_str(BerthDecoration.chosen(_gs.progress)).is_empty()


func test_taking_it_keeps_it_plays_the_reaction_and_lets_roll_call_go() -> void:
	_resting()
	await _tally(Progress.Stage.DAY_2, true)
	_press(&"menu_right")
	RobotRadio.silence()  # the offer has been read
	_press(&"action")
	assert_bool(_gift.is_offering()).is_false()
	assert_bool(RollCall.is_held()).is_false()
	assert_str(BerthDecoration.chosen(_gs.progress)).is_equal(BerthDecoration.PENNANT)
	assert_str(RobotRadio.crew_channel.current_line().callsign).is_equal("FOREMAN")
	assert_str(RobotRadio.crew_channel.current_line().display_text()).contains("pennant")
	# The berth keeps it once the preview is gone
	assert_str(_deco.previewing()).is_empty()
	assert_str(_deco.kind).is_equal(BerthDecoration.PENNANT)
	assert_bool(_deco.is_showing()).is_true()


func test_each_item_has_a_crew_reaction() -> void:
	for kind in BerthDecoration.KINDS:
		assert_bool(CrewLines.GIFT_REACTION.has(kind)).is_true()
		assert_bool(BerthDecoration.NAMES.has(kind)).is_true()
	assert_str(CrewLines.GIFT_REACTION[BerthDecoration.LIGHTS][0][0]).is_equal("DALLA")
	assert_str(CrewLines.GIFT_REACTION[BerthDecoration.FERN][0][0]).is_equal("BEX")


func test_the_pick_ignores_presses_until_the_choice_is_up_and_after_it_is_taken() -> void:
	_press(&"action")
	assert_str(BerthDecoration.chosen(_gs.progress)).is_empty()
	_resting()
	await _tally(Progress.Stage.DAY_2, true)
	_press(&"action")
	_press(&"menu_right")
	assert_str(BerthDecoration.chosen(_gs.progress)).is_equal(BerthDecoration.LIGHTS)
	assert_str(_deco.kind).is_equal(BerthDecoration.LIGHTS)


## Roll call itself: the gift holds it after the tally, and the forecast follows the pick.
func test_roll_call_waits_for_the_pick_then_reads_the_forecast() -> void:
	_resting()
	_gs.progress.record_delivery(20)
	_gs.progress.record_block(true)
	var state := {"done": false}
	var runner := func() -> void:
		await RollCall.run(get_tree(), func() -> bool: return Rest.is_resting())
		state.done = true
	runner.call()
	var heard: Array = []
	for i in 800:
		while RobotRadio.crew_channel.is_active():
			heard.append(RobotRadio.crew_channel.current_line().display_text())
			RobotRadio.crew_advance()
		if _gift.phase == BerthGift.Phase.CHOOSING or state.done:
			break
		await get_tree().process_frame
	assert_bool(_gift.phase == BerthGift.Phase.CHOOSING).is_true()
	assert_str(heard[-1]).contains("Something for your berth")
	for i in 20:
		await get_tree().process_frame
	assert_bool(state.done).is_false()
	_press(&"turn_left")  # the fern
	_press(&"menu_accept")
	for i in 800:
		while RobotRadio.crew_channel.is_active():
			heard.append(RobotRadio.crew_channel.current_line().display_text())
			RobotRadio.crew_advance()
		if state.done:
			break
		await get_tree().process_frame
	assert_bool(state.done).is_true()
	assert_str(heard[-2]).contains("fern")
	assert_str(heard[-1]).contains("Shower")
	assert_str(BerthDecoration.chosen(_gs.progress)).is_equal(BerthDecoration.FERN)


# --- Every way out lets roll call go ------------------------------------------------------

func _offered() -> void:
	_resting()
	await _tally(Progress.Stage.DAY_2, true)
	assert_bool(RollCall.is_held()).is_true()


func _assert_let_go() -> void:
	assert_bool(_gift.is_offering()).is_false()
	assert_bool(RollCall.is_held()).override_failure_message("roll call still held").is_false()
	assert_str(BerthDecoration.chosen(_gs.progress)).is_empty()
	assert_str(_deco.previewing()).is_empty()
	assert_bool(_deco.is_showing()).is_false()


func test_a_rest_cut_off_lets_roll_call_go() -> void:
	await _offered()
	Rest.clear()  # a new game, a load
	await get_tree().process_frame
	_assert_let_go()


func test_the_story_leaving_day_two_lets_roll_call_go() -> void:
	await _offered()
	_gs.progress.set_stage(Progress.Stage.DAY_3)
	_assert_let_go()


func test_a_relaunch_lets_roll_call_go() -> void:
	await _offered()
	EventBus.ship_respawned.emit()
	_assert_let_go()


func test_quitting_to_the_menu_lets_roll_call_go() -> void:
	await _offered()
	get_tree().call_group(BerthGift.GROUP, "cancel")  # what Main does on QUIT TO MENU
	_assert_let_go()


func test_the_gift_node_leaving_the_tree_lets_roll_call_go() -> void:
	await _offered()
	remove_child(_gift)
	assert_bool(RollCall.is_held()).is_false()
	add_child(_gift)


func test_a_cancelled_pick_is_offered_again_from_the_same_save() -> void:
	await _offered()
	Rest.clear()
	await get_tree().process_frame
	RobotRadio.silence()
	await _offered()
	assert_bool(_gift.is_offering()).is_true()


# --- Kept --------------------------------------------------------------------------------

func test_the_pick_survives_a_save_and_a_load() -> void:
	_gs.progress = Progress.new(Progress.FileStore.new(SAVE_FILE))
	_gs.progress.set_stage(Progress.Stage.DAY_2)
	Save.save(_gs, null, SAVE_FILE)
	_resting()
	await _tally(Progress.Stage.DAY_2, true)
	_press(&"menu_right")
	_press(&"menu_right")
	_press(&"action")
	# Written through at once, and in a full save
	var loaded := Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	assert_str(BerthDecoration.chosen(loaded)).is_equal(BerthDecoration.FERN)
	Save.save(_gs, null, SAVE_FILE)
	loaded = Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	assert_str(BerthDecoration.chosen(loaded)).is_equal(BerthDecoration.FERN)
	# A new game's ledger has none
	assert_str(BerthDecoration.chosen(loaded.fresh())).is_empty()


func test_an_old_save_has_no_decoration() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("sections", "seated", PackedStringArray(["fuel_tank"]))
	cfg.set_value("progress", Progress.TOPPED_TALLY, PackedStringArray([Progress.TOPPED_TALLY]))
	cfg.save(SAVE_FILE)
	var loaded := Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	assert_str(BerthDecoration.chosen(loaded)).is_empty()
	_gs.progress = loaded
	_deco.refresh()
	assert_bool(_deco.is_showing()).is_false()


func test_the_new_kind_goes_on_the_end_of_the_ledger() -> void:
	# After TOPPED_TALLY, with only later tickets' kinds (STORM_HIT, #264) after it
	var at := Progress.KINDS.find(Progress.BERTH_GIFT)
	assert_int(Progress.KINDS.find(Progress.TOPPED_TALLY)).is_equal(at - 1)
	assert_int(Progress.KINDS.find(Progress.STORM_HIT)).is_equal(at + 1)


# --- The decoration ----------------------------------------------------------------------

func test_the_berth_shows_the_gift_in_the_prologue_and_nothing_after_the_storm() -> void:
	assert_bool(_deco.is_showing()).is_false()
	_gs.progress.mark(Progress.BERTH_GIFT, BerthDecoration.LIGHTS)
	assert_bool(_deco.is_showing()).is_true()
	assert_str(_deco.kind).is_equal(BerthDecoration.LIGHTS)
	_gs.progress.set_stage(Progress.Stage.DAY_3)
	assert_bool(_deco.is_showing()).is_true()
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	assert_bool(_deco.is_showing()).is_false()


func test_the_station_carries_a_berth_decoration_by_the_dock() -> void:
	var station := auto_free(load("res://entities/structures/SpaceStation.tscn").instantiate()) as SpaceStation
	var deco := station.get_node_or_null("BerthDecoration") as BerthDecoration
	assert_object(deco).is_not_null()
	assert_vector(deco.position).is_equal(Vector2(340, 92))


func test_the_animation_runs_on_its_own_clock_not_the_game_rng() -> void:
	_gs.progress.mark(Progress.BERTH_GIFT, BerthDecoration.LIGHTS)
	var before := RNG.rng.state
	for i in 5:
		await get_tree().process_frame
	assert_int(RNG.rng.state).is_equal(before)
	assert_float(_deco._time).is_greater(0.0)


# --- Debris ------------------------------------------------------------------------------

func test_the_storm_can_make_debris_of_it_that_drifts_and_tumbles() -> void:
	_gs.progress.mark(Progress.BERTH_GIFT, BerthDecoration.PENNANT)
	_deco.position = Vector2(100, 50)
	var space := auto_free(Node2D.new()) as Node2D
	add_child(space)
	var piece := _deco.spawn_debris(space)
	assert_object(piece).is_not_null()
	assert_bool(piece.debris).is_true()
	assert_str(piece.kind).is_equal(BerthDecoration.PENNANT)
	assert_object(piece.get_parent()).is_same(space)
	assert_vector(piece.global_position).is_equal_approx(
			_deco.to_global(BerthDecoration.anchor(BerthDecoration.PENNANT)), Vector2(0.01, 0.01))
	assert_bool(piece.is_in_group(BerthDecoration.DEBRIS_GROUP)).is_true()
	assert_bool(piece.is_in_group(BerthDecoration.GROUP)).is_false()
	# The berth is bare from then on, though the ledger still holds what it was
	assert_bool(_deco.is_showing()).is_false()
	_deco.refresh()
	assert_bool(_deco.is_showing()).is_false()
	var at := piece.position
	var turn := piece.rotation
	for i in 10:
		await get_tree().process_frame
	assert_vector(piece.position).is_not_equal(at)
	assert_float(piece.rotation).is_greater(turn)


func test_nothing_on_the_berth_makes_no_debris() -> void:
	var space := auto_free(Node2D.new()) as Node2D
	add_child(space)
	assert_object(_deco.spawn_debris(space)).is_null()
	assert_int(space.get_child_count()).is_equal(0)


func test_debris_of_each_kind() -> void:
	for kind in BerthDecoration.KINDS:
		var piece := auto_free(BerthDecoration.make_debris(kind, Vector2(5, 0), 1.0)) as BerthDecoration
		assert_bool(piece.debris).is_true()
		assert_str(piece.kind).is_equal(kind)
		assert_vector(piece.velocity).is_equal(Vector2(5, 0))
		assert_float(piece.spin).is_equal(1.0)


# --- The chatter log's choice row ----------------------------------------------------------

func test_the_chatter_log_shows_the_choice_and_keeps_its_other_behaviour() -> void:
	var log: CrewLog = auto_free(CrewLog.new())
	add_child(log)
	assert_bool(log.is_choosing()).is_false()
	assert_array(Array(log.choice_texts())).is_empty()
	_resting()
	await _tally(Progress.Stage.DAY_2, true)
	for i in 400:
		if log.is_choosing():
			break
		await get_tree().process_frame
	assert_bool(log.is_choosing()).is_true()
	assert_array(Array(log.choice_texts())).is_equal(["<  STRING LIGHTS  >", BerthGift.hint()])
	assert_str(log.row_texts()[-1]).contains("Something for your berth")
	_press(&"menu_right")
	assert_str(log.choice_texts()[0]).is_equal("<  CREW PENNANT  >")
	# The channel going quiet does not take the log down while the choice is up
	RobotRadio.silence()
	await get_tree().create_timer(CrewLog.FADE_TIME + 0.1).timeout
	assert_bool(log.visible).is_true()
	_press(&"action")
	assert_bool(log.is_choosing()).is_false()
