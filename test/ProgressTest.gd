extends GdUnitTestSuite


const KIND := Progress.IDENTIFIED_GATES


func test_a_new_ledger_holds_nothing() -> void:
	var ledger := Progress.new()
	assert_bool(ledger.holds(KIND, "Sun/Veld")).is_false()
	assert_array(Array(ledger.list(KIND))).is_empty()


func test_a_marked_fact_holds() -> void:
	var ledger := Progress.new()
	assert_bool(ledger.mark(KIND, "Sun/Veld")).is_true()
	assert_bool(ledger.holds(KIND, "Sun/Veld")).is_true()
	assert_bool(ledger.holds(KIND, "Sun/Crom")).is_false()


func test_a_fact_is_marked_once() -> void:
	var ledger := Progress.new()
	ledger.mark(KIND, "Sun/Veld")
	assert_bool(ledger.mark(KIND, "Sun/Veld")).is_false()
	assert_array(Array(ledger.list(KIND))).contains_exactly(["Sun/Veld"])


func test_an_empty_key_is_never_marked() -> void:
	var ledger := Progress.new()
	assert_bool(ledger.mark(KIND, "")).is_false()
	assert_array(Array(ledger.list(KIND))).is_empty()


func test_a_kind_lists_in_the_order_it_was_marked() -> void:
	var ledger := Progress.new()
	for key in ["Sun/Crom", "Sun/Veld", "Sun/Veld/Rook"]:
		ledger.mark(KIND, key)
	assert_array(Array(ledger.list(KIND))).contains_exactly(["Sun/Crom", "Sun/Veld", "Sun/Veld/Rook"])


func test_a_list_cannot_take_a_fact_away() -> void:
	var ledger := Progress.new()
	ledger.mark(KIND, "Sun/Veld")
	var listed := ledger.list(KIND)
	listed.clear()
	assert_bool(ledger.holds(KIND, "Sun/Veld")).is_true()


func test_marks_round_trip_through_the_store() -> void:
	var store := Progress.MemoryStore.new()
	var ledger := Progress.new(store)
	ledger.mark(KIND, "Sun/Crom")
	ledger.mark(KIND, "Sun/Veld")
	var resumed := Progress.new(store).resumed()
	assert_bool(resumed.holds(KIND, "Sun/Crom")).is_true()
	assert_array(Array(resumed.list(KIND))).contains_exactly(["Sun/Crom", "Sun/Veld"])


func test_a_resumed_ledger_adds_to_the_store() -> void:
	var store := Progress.MemoryStore.new()
	Progress.new(store).mark(KIND, "Sun/Crom")
	Progress.new(store).resumed().mark(KIND, "Sun/Veld")
	assert_array(Array(Progress.new(store).resumed().list(KIND))).contains_exactly(["Sun/Crom", "Sun/Veld"])


func test_a_fresh_ledger_holds_nothing_from_the_last_game() -> void:
	var ledger := Progress.new()
	ledger.mark(KIND, "Sun/Veld")
	assert_array(Array(ledger.fresh().list(KIND))).is_empty()


func test_resuming_from_an_empty_store_holds_nothing() -> void:
	assert_array(Array(Progress.new().resumed().list(KIND))).is_empty()


# Must stay in memory, or a test GameState writes the player's save.
func test_a_game_state_keeps_its_progress_in_memory() -> void:
	var gs := auto_free(GameState.new()) as GameState
	gs.progress.mark(KIND, "Sun/Veld")
	assert_bool(gs.progress.resumed().holds(KIND, "Sun/Veld")).is_true()
	gs.reset_all_state()
	assert_bool(gs.progress.holds(KIND, "Sun/Veld")).is_false()


func test_kinds_are_kept_apart() -> void:
	var ledger := Progress.new()
	ledger.mark(Progress.POWERED_GATES, "Sun/Veld")
	assert_bool(ledger.holds(Progress.POWERED_GATES, "Sun/Veld")).is_true()
	assert_bool(ledger.holds(Progress.IDENTIFIED_GATES, "Sun/Veld")).is_false()


func test_count_is_how_many_a_kind_holds() -> void:
	var ledger := Progress.new()
	assert_int(ledger.count(Progress.POWERED_GATES)).is_equal(0)
	ledger.mark(Progress.POWERED_GATES, "Sun/Veld")
	ledger.mark(Progress.POWERED_GATES, "Sun/Crom")
	ledger.mark(Progress.POWERED_GATES, "Sun/Crom")
	assert_int(ledger.count(Progress.POWERED_GATES)).is_equal(2)


func test_a_single_key_kind_is_flagged_once() -> void:
	var ledger := Progress.new()
	assert_bool(ledger.flagged(Progress.CORE_STARTED)).is_false()
	assert_bool(ledger.flag(Progress.CORE_STARTED)).is_true()
	assert_bool(ledger.flag(Progress.CORE_STARTED)).is_false()
	assert_bool(ledger.flagged(Progress.CORE_STARTED)).is_true()
	assert_int(ledger.count(Progress.CORE_STARTED)).is_equal(1)


func test_a_cleared_kind_holds_nothing() -> void:
	var store := Progress.MemoryStore.new()
	var ledger := Progress.new(store)
	ledger.mark(Progress.SIGHTED_BODIES, "Sun/Veld")
	ledger.flag(Progress.VOID_CHARTED)
	ledger.mark(KIND, "Sun/Veld")
	ledger.clear(Progress.SIGHTED_BODIES)
	ledger.clear(Progress.VOID_CHARTED)
	assert_bool(ledger.holds(Progress.SIGHTED_BODIES, "Sun/Veld")).is_false()
	assert_bool(ledger.flagged(Progress.VOID_CHARTED)).is_false()
	var resumed := Progress.new(store).resumed()
	assert_array(Array(resumed.list(Progress.SIGHTED_BODIES))).is_empty()
	assert_bool(resumed.flagged(Progress.VOID_CHARTED)).is_false()
	assert_bool(resumed.holds(KIND, "Sun/Veld")).is_true()


func test_every_kind_round_trips_through_the_store() -> void:
	var store := Progress.MemoryStore.new()
	var ledger := Progress.new(store)
	for kind in Progress.KINDS:
		ledger.mark(kind, "key_" + kind)
	var resumed := Progress.new(store).resumed()
	for kind in Progress.KINDS:
		assert_array(Array(resumed.list(kind))).contains_exactly(["key_" + kind])


func test_the_derelict_kinds_are_listed() -> void:
	for kind in [Progress.BOARDED_DERELICTS, Progress.OPENED_DOORS, Progress.READ_COMPUTERS]:
		assert_bool(kind in Progress.KINDS).is_true()


func test_a_new_fact_is_announced() -> void:
	var heard: Array = []
	var on_marked := func(kind: String, key: String) -> void: heard.append([kind, key])
	EventBus.progress_marked.connect(on_marked)
	var ledger := Progress.new()
	ledger.mark(Progress.READ_COMPUTERS, "derelict_01")
	ledger.mark(Progress.READ_COMPUTERS, "derelict_01")
	EventBus.progress_marked.disconnect(on_marked)
	assert_array(heard).contains_exactly([[Progress.READ_COMPUTERS, "derelict_01"]])


const SAVE_FILE := "user://progress_test_save.cfg"


func after_test() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


func _legacy_save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 42)
	cfg.set_value("visited", "planets", PackedStringArray(["Veld/Rook", "Sun/Veld"]))
	cfg.set_value("gates", "identified", PackedStringArray(["Sun/Veld", "Sun/Crom"]))
	cfg.set_value("gates", "powered", PackedStringArray(["Sun/Veld"]))
	cfg.set_value("finds", "identified_wrecks", PackedStringArray(["hauler_Veld"]))
	cfg.set_value("automatons", "met", PackedStringArray([Names.GUIDE]))
	cfg.set_value("sections", "seated", PackedStringArray([Sections.FUEL_TANK, Sections.SOLAR_ARRAY_2]))
	cfg.set_value("sections", "fitted", PackedStringArray(["cargo_bay"]))
	cfg.set_value("sections", "core_started", true)
	cfg.set_value("sections", "cradled", PackedStringArray())
	cfg.set_value("ore", "regrow", {"Veld:0": 30.0})
	cfg.save(SAVE_FILE)


func test_a_save_from_before_the_ledger_loads_with_every_record() -> void:
	_legacy_save()
	var ledger := Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	assert_array(Array(ledger.list(Progress.VISITED_BODIES))).is_equal(["Veld/Rook", "Sun/Veld"])
	assert_array(Array(ledger.list(Progress.IDENTIFIED_GATES))).is_equal(["Sun/Veld", "Sun/Crom"])
	assert_array(Array(ledger.list(Progress.POWERED_GATES))).is_equal(["Sun/Veld"])
	assert_array(Array(ledger.list(Progress.IDENTIFIED_WRECKS))).is_equal(["hauler_Veld"])
	assert_array(Array(ledger.list(Progress.MET_AUTOMATONS))).is_equal([Names.GUIDE])
	assert_array(Array(ledger.list(Progress.SEATED_SECTIONS))).is_equal(
		[Sections.FUEL_TANK, Sections.SOLAR_ARRAY_2])
	assert_array(Array(ledger.list(Progress.FITTED_COMPONENTS))).is_equal(["cargo_bay"])
	assert_bool(ledger.flagged(Progress.CORE_STARTED)).is_true()


func test_a_save_from_before_the_ledger_continues_with_every_record() -> void:
	_legacy_save()
	var gs := auto_free(GameState.new()) as GameState
	gs.progress = Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	gs.repair_station()
	assert_int(gs.titan_influence()).is_equal(1)
	assert_bool(gs.station_whole()).is_true()
	assert_array(Automatons.met(gs)).contains_exactly([Automatons.GUIDE])


func test_marks_are_written_where_older_saves_kept_them() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 42)
	cfg.save(SAVE_FILE)
	var ledger := Progress.new(Progress.FileStore.new(SAVE_FILE))
	ledger.mark(Progress.VISITED_BODIES, "Sun/Veld")
	ledger.mark(Progress.MET_AUTOMATONS, Names.GUIDE)
	ledger.mark(Progress.SEATED_SECTIONS, Sections.FUEL_TANK)
	ledger.flag(Progress.CORE_STARTED)
	cfg.load(SAVE_FILE)
	assert_int(cfg.get_value("stats", "stores")).is_equal(42)
	assert_array(Array(cfg.get_value("visited", "planets"))).is_equal(["Sun/Veld"])
	assert_array(Array(cfg.get_value("automatons", "met"))).is_equal([Names.GUIDE])
	assert_array(Array(cfg.get_value("sections", "seated"))).is_equal([Sections.FUEL_TANK])
	assert_bool(cfg.get_value("sections", "core_started")).is_true()


func test_a_full_save_of_the_ledger_resumes_whole() -> void:
	var ledger := Progress.new()
	for kind in Progress.KINDS:
		if kind != Progress.CORE_STARTED:
			ledger.mark(kind, "key_" + kind)
	var cfg := ConfigFile.new()
	for kind in Progress.KINDS:
		Progress.FileStore.put(cfg, kind, ledger.list(kind))
	cfg.save(SAVE_FILE)
	assert_bool(cfg.get_value("sections", "core_started")).is_false()
	var resumed := Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	for kind in Progress.KINDS:
		assert_array(Array(resumed.list(kind))).is_equal(Array(ledger.list(kind)))


func test_a_save_from_before_the_records_holds_none() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 7)
	cfg.set_value("sections", "core_started", false)
	cfg.save(SAVE_FILE)
	var ledger := Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	for kind in Progress.KINDS:
		assert_int(ledger.count(kind)).is_equal(0)


func test_no_save_file_is_made_by_a_mark() -> void:
	var ledger := Progress.new(Progress.FileStore.new(SAVE_FILE))
	ledger.flag(Progress.CORE_STARTED)
	ledger.mark(Progress.SEATED_SECTIONS, Sections.FUEL_TANK)
	assert_bool(FileAccess.file_exists(SAVE_FILE)).is_false()


func test_a_ledger_with_no_stage_is_post_storm() -> void:
	var ledger := Progress.new()
	assert_int(ledger.stage()).is_equal(Progress.Stage.POST_STORM)
	assert_bool(ledger.in_prologue()).is_false()
	assert_int(Progress.new(Progress.MemoryStore.new()).resumed().stage()).is_equal(Progress.Stage.POST_STORM)


func test_the_stage_round_trips_through_the_store_and_is_announced() -> void:
	var heard: Array = []
	var on_stage := func(stage: int) -> void: heard.append(stage)
	EventBus.prologue_stage_changed.connect(on_stage)
	var store := Progress.MemoryStore.new()
	var ledger := Progress.new(store)
	ledger.set_stage(Progress.Stage.ORDINARY)
	ledger.set_stage(Progress.Stage.ORDINARY)
	EventBus.prologue_stage_changed.disconnect(on_stage)
	assert_array(heard).contains_exactly([Progress.Stage.ORDINARY])
	var resumed := Progress.new(store).resumed()
	assert_int(resumed.stage()).is_equal(Progress.Stage.ORDINARY)
	assert_bool(resumed.in_prologue()).is_true()


func test_the_stage_in_the_save_file() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 1)
	cfg.save(SAVE_FILE)
	assert_int(Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed().stage()).is_equal(Progress.Stage.POST_STORM)
	Progress.new(Progress.FileStore.new(SAVE_FILE)).set_stage(Progress.Stage.HEADING)
	cfg.load(SAVE_FILE)
	assert_array(Array(cfg.get_value("progress", Progress.STAGE))).is_equal(["HEADING"])
	assert_int(Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed().stage()).is_equal(Progress.Stage.HEADING)
	assert_int(Progress.stage_named(PackedStringArray(["DAY_9"]))).is_equal(Progress.Stage.POST_STORM)


func test_old_days_read_as_todays_stages() -> void:
	for pair in [["DAY_1", Progress.Stage.DAY_1], ["DAY_2", Progress.Stage.ORDINARY],
			["DAY_3", Progress.Stage.HEADING], ["DAY_4", Progress.Stage.OPEN],
			["POST_STORM", Progress.Stage.POST_STORM]]:
		assert_int(Progress.stage_named(PackedStringArray([pair[0]]))).override_failure_message(pair[0]).is_equal(pair[1])


func test_the_tallow_job_is_done_once_and_kept() -> void:
	var store := Progress.MemoryStore.new()
	var ledger := Progress.new(store)
	assert_bool(ledger.finish_tallow()).override_failure_message("not after the storm").is_false()
	ledger.set_stage(Progress.Stage.HEADING)
	assert_bool(ledger.outcome_met()).is_false()
	assert_bool(ledger.finish_tallow()).is_true()
	assert_bool(ledger.finish_tallow()).override_failure_message("once").is_false()
	assert_bool(Progress.new(store).resumed().outcome_met()).is_true()
