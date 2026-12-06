extends GdUnitTestSuite

## SRV-7's store: what can be bought (the BOOST rig and the big CELL), when (day 1's first block
## in, until the storm), what owning gear means for an old save, and the dock menu's STORE page.

var _gs: GameState
var _ship: Ship
var _station: SpaceStation
var _dialogue: SpacePortDialogue


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	add_child(_ship)
	_station = load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	add_child(_station)
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	_gs.progress.record_delivery(40)  # day 1's first block: the store opens
	_gs.make_station_intact()
	await get_tree().process_frame
	_dialogue = load("res://ui/SpacePortDialogue.tscn").instantiate() as SpacePortDialogue
	add_child(_dialogue)
	_ship.drive.fuel = _ship.drive.max_fuel * 0.5
	_gs.stores = 2000


func after_test() -> void:
	_dialogue.free()
	await get_tree().process_frame  # the rows it replaced go at the frame's end
	_station.free()
	_ship.free()
	RobotRadio.reset()


func _open_store() -> void:
	_dialogue.open_dialogue(get_tree().get_first_node_in_group("space_ports") as SpacePort)
	_row("STORE")["action"].call()


func _row(label: String) -> Dictionary:
	for item in _dialogue._menu_items:
		if item["label"] == label:
			return item
	return {}


func _cost(id: String) -> int:
	return int(DockStore.item(id)["cost"])


## A ledger as an old save resumes it: stage `stage` kept, nothing bought.
func _resumed_at(stage: Progress.Stage) -> Progress:
	var store := Progress.MemoryStore.new()
	store.write(Progress.STAGE, PackedStringArray([Progress.Stage.keys()[stage]]))
	return Progress.new(store).resumed()


# --- What it sells -----------------------------------------------------------------------

func test_it_sells_exactly_the_boost_rig_and_the_big_cell() -> void:
	var ids := DockStore.ITEMS.map(func(it: Dictionary) -> String: return it["id"])
	assert_array(ids).contains_exactly([Gear.BOOST, Gear.CELL])
	for it in DockStore.ITEMS:
		assert_int(int(it["cost"])).is_greater(0)
		assert_str(it["who"]).is_not_empty()
		assert_str(it["says"]).is_not_empty()
	assert_str(DockStore.item(Gear.BOOST)["text"]).contains("Tears loose what thrust can't")


func test_the_boost_costs_more_than_the_big_cell() -> void:
	assert_int(_cost(Gear.BOOST)).is_greater(_cost(Gear.CELL))


# --- Buying ------------------------------------------------------------------------------

func test_buying_spends_credits_and_marks_the_gear_owned() -> void:
	_gs.progress.set_stage(Progress.Stage.DAY_2)
	var fitted: Array[String] = []
	var on_fit := func(id: String) -> void: fitted.append(id)
	EventBus.gear_fitted.connect(on_fit)
	assert_str(DockStore.buy(_gs, Gear.BOOST)).is_empty()
	EventBus.gear_fitted.disconnect(on_fit)
	assert_int(_gs.stores).is_equal(2000 - _cost(Gear.BOOST))
	assert_bool(_gs.progress.holds(Progress.OWNED_GEAR, Gear.BOOST)).is_true()
	assert_bool(DockStore.owns(_gs, Gear.BOOST)).is_true()
	assert_bool(DockStore.owns(_gs, Gear.CELL)).is_false()
	assert_array(fitted).is_equal([Gear.BOOST])


## The fitter says so on the crew channel (the chatter log), not only on the STORE page.
func test_buying_has_the_fitter_say_so_on_the_crew_channel() -> void:
	DockStore.buy(_gs, Gear.BOOST)
	var line := RobotRadio.crew_channel.current_line()
	assert_object(line).is_not_null()
	assert_str(line.callsign).is_equal("OLLO")
	assert_str(line.text).is_equal(DockStore.item(Gear.BOOST)["says"])
	DockStore.buy(_gs, Gear.CELL)
	var waiting := RobotRadio.crew_channel.pending()
	assert_int(waiting.size()).is_equal(1)
	assert_str((waiting[0]["line"] as RadioLine).callsign).is_equal("BEX")
	assert_str((waiting[0]["line"] as RadioLine).text).is_equal(DockStore.item(Gear.CELL)["says"])


func test_a_refused_buy_says_nothing_on_the_crew_channel() -> void:
	_gs.stores = 0
	DockStore.buy(_gs, Gear.BOOST)
	assert_bool(RobotRadio.crew_channel.is_active()).is_false()


## Bought gear goes on the hull at once (HullGear), and comes off when the ledger loses it
## (the dev panel's toggle): the ship matches it every physics step.
func test_bought_gear_is_drawn_on_the_hull() -> void:
	assert_object(_ship.gs).is_same(_gs)
	await get_tree().physics_frame
	for id in Gear.ALL:
		assert_bool(HullGear.wears(_ship, id)).is_false()
	DockStore.buy(_gs, Gear.BOOST)
	assert_bool(HullGear.wears(_ship, Gear.BOOST)).is_true()
	assert_bool(HullGear.wears(_ship, Gear.CELL)).is_false()
	DockStore.buy(_gs, Gear.CELL)
	assert_bool(HullGear.wears(_ship, Gear.CELL)).is_true()
	_gs.progress.unmark(Progress.OWNED_GEAR, Gear.BOOST)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_bool(HullGear.wears(_ship, Gear.BOOST)).is_false()
	assert_bool(HullGear.wears(_ship, Gear.CELL)).is_true()


## The cell's light sits on top of the booster whichever was bought first, and blinks.
func test_the_cell_light_sits_on_the_booster_and_blinks() -> void:
	DockStore.buy(_gs, Gear.CELL)
	DockStore.buy(_gs, Gear.BOOST)
	var art := _ship.get_node("Body/%s" % HullGear.ART)
	assert_str(String(art.get_child(-1).name)).is_equal(Gear.CELL)
	var light := art.get_node(NodePath(Gear.CELL)) as Node2D
	HullGear.blink(_ship, 0.1)
	assert_bool(light.visible).is_true()
	HullGear.blink(_ship, HullGear.BLINK * 0.75)
	assert_bool(light.visible).is_false()


## The page shows the fitter's line and the channel carries it once, not twice.
func test_the_page_puts_the_fitters_line_on_the_channel_once() -> void:
	_open_store()
	_row("BOOST RIG")["action"].call()
	var said := RobotRadio.crew_channel.pending().size() + (1 if RobotRadio.crew_channel.is_active() else 0)
	assert_int(said).is_equal(1)
	assert_str(RobotRadio.crew_channel.current_line().callsign).is_equal("OLLO")


func test_one_is_never_paid_for_twice() -> void:
	DockStore.buy(_gs, Gear.BOOST)
	assert_str(DockStore.buy(_gs, Gear.BOOST)).contains("own")
	assert_int(_gs.stores).is_equal(2000 - _cost(Gear.BOOST))


func test_too_few_credits_buys_nothing() -> void:
	_gs.stores = 40
	assert_str(DockStore.buy(_gs, Gear.CELL)).is_equal("You need %d more CR." % (_cost(Gear.CELL) - 40))
	assert_int(_gs.stores).is_equal(40)
	assert_bool(DockStore.owns(_gs, Gear.CELL)).is_false()


func test_the_store_sells_nothing_else() -> void:
	assert_str(DockStore.buy(_gs, "lights")).is_not_empty()
	assert_int(_gs.stores).is_equal(2000)


# --- Store hours -------------------------------------------------------------------------

func test_it_is_closed_on_day_1_until_the_first_block_is_in() -> void:
	var gs := auto_free(GameState.new()) as GameState
	gs.progress.set_stage(Progress.Stage.DAY_1)
	assert_bool(DockStore.is_open(gs)).is_false()
	gs.stores = 2000
	assert_str(DockStore.buy(gs, Gear.BOOST)).is_equal("The store is closed.")
	gs.progress.record_delivery(30)
	assert_bool(DockStore.is_open(gs)).is_true()


func test_it_is_open_on_the_later_prologue_days() -> void:
	var gs := auto_free(GameState.new()) as GameState
	for stage in [Progress.Stage.DAY_2, Progress.Stage.DAY_3, Progress.Stage.DAY_4]:
		gs.progress.set_stage(stage)
		assert_bool(DockStore.is_open(gs)).override_failure_message(Progress.Stage.keys()[stage]).is_true()


func test_the_store_closes_with_the_storm() -> void:
	assert_bool(DockStore.is_open(_gs)).is_true()
	_gs.progress.flag(Progress.STORM_HIT)
	assert_bool(DockStore.is_open(_gs)).is_false()
	assert_str(DockStore.buy(_gs, Gear.BOOST)).is_not_empty()
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	assert_bool(DockStore.is_open(_gs)).is_false()


# --- Owning gear -------------------------------------------------------------------------

func test_a_new_game_owns_no_gear() -> void:
	var p := Progress.new()
	p.set_stage(Progress.Stage.DAY_1)
	for id in Gear.ALL:
		assert_bool(Gear.owns(p, id)).is_false()
	p.set_stage(Progress.Stage.DAY_2)
	assert_bool(Gear.owns(p, Gear.BOOST)).is_false()


func test_an_old_save_past_day_2_owns_the_boost_and_past_day_3_the_cell() -> void:
	assert_bool(Gear.owns(_resumed_at(Progress.Stage.DAY_2), Gear.BOOST)).is_false()
	assert_bool(Gear.owns(_resumed_at(Progress.Stage.DAY_3), Gear.BOOST)).is_true()
	assert_bool(Gear.owns(_resumed_at(Progress.Stage.DAY_3), Gear.CELL)).is_false()
	for stage in [Progress.Stage.DAY_4, Progress.Stage.POST_STORM]:
		for id in Gear.ALL:
			assert_bool(Gear.owns(_resumed_at(stage), id)).is_true()


## A new game keeps gear in the ledger alone: a pilot who reaches DAY_3 or DAY_4 without
## buying still has to buy, and the store still sells it to them.
func test_a_new_game_past_day_2_still_has_to_buy_its_gear() -> void:
	var p := Progress.new()
	p.set_stage(Progress.Stage.DAY_1)
	Gear.start(p)
	for stage in [Progress.Stage.DAY_3, Progress.Stage.DAY_4]:
		p.set_stage(stage)
		for id in Gear.ALL:
			assert_bool(Gear.owns(p, id)).is_false()
	assert_bool(Gear.owns(p.resumed(), Gear.BOOST)).is_false()


## A new game warped past where gear was needed is given it, and can take it back off.
func test_a_new_game_started_past_day_3_is_given_the_gear_it_skipped() -> void:
	var p := Progress.new()
	p.set_stage(Progress.Stage.DAY_4)
	Gear.start(p)
	for id in Gear.ALL:
		assert_bool(Gear.owns(p, id)).is_true()
	p.unmark(Progress.OWNED_GEAR, Gear.BOOST)
	assert_bool(Gear.owns(p, Gear.BOOST)).is_false()


## A bare ledger (tests, labs) is POST_STORM: it owns everything, as the game was before the store.
func test_a_bare_ledger_owns_all_gear() -> void:
	for id in Gear.ALL:
		assert_bool(Gear.owns(Progress.new(), id)).is_true()


func test_bought_gear_is_kept_in_the_save() -> void:
	var store := Progress.MemoryStore.new()
	var p := Progress.new(store)
	p.set_stage(Progress.Stage.DAY_2)
	Gear.grant(p, Gear.CELL)
	var again := p.resumed()
	assert_bool(Gear.owns(again, Gear.CELL)).is_true()
	assert_bool(Gear.owns(again, Gear.BOOST)).is_false()


func test_an_old_saves_berth_decorations_are_ignored() -> void:
	var store := Progress.MemoryStore.new()
	store.write("berth_gift", PackedStringArray(["lights", "fern"]))
	store.write(Progress.STAGE, PackedStringArray(["DAY_2"]))
	var p := Progress.new(store).resumed()
	assert_int(p.count(Progress.OWNED_GEAR)).is_equal(0)
	assert_bool(Progress.KINDS.has("berth_gift")).is_false()


# --- The STORE page ----------------------------------------------------------------------

func test_the_page_buys_and_the_crew_react() -> void:
	_open_store()
	var saved := [0]
	_dialogue.purchased.connect(func() -> void: saved[0] += 1)
	_row("BOOST RIG")["action"].call()
	assert_str(_dialogue._store_page._note.text).contains("OLLO")
	assert_int(saved[0]).is_equal(1)
	_row("BOOST RIG")["action"].call()
	assert_int(saved[0]).is_equal(1)
	assert_str(_row("BOOST RIG")["right"]).is_equal("OWNED")
	assert_str(_row("BIG CELL")["right"]).is_equal("%d CR" % _cost(Gear.CELL))
	_row("BACK")["action"].call()
	assert_str(_dialogue._page).is_equal("hub")


func test_the_card_draws_the_row_under_the_cursor() -> void:
	_open_store()
	_dialogue._selected_index = 0
	_dialogue._preview_selection()
	assert_str(_dialogue._store_page.shown_art()).is_equal(Gear.BOOST)
	assert_str(_dialogue._store_page.shown_text()).not_contains("{key:")
	_dialogue._selected_index = 1
	_dialogue._preview_selection()
	assert_str(_dialogue._store_page.shown_art()).is_equal(Gear.CELL)


func test_there_is_no_store_row_on_day_1_before_the_first_block() -> void:
	_gs.progress = Progress.new()
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	_gs.make_station_intact()
	_dialogue.open_dialogue(get_tree().get_first_node_in_group("space_ports") as SpacePort)
	assert_bool(_row("STORE").is_empty()).is_true()
	_dialogue.close_dialogue()
	_gs.progress.record_delivery(25)
	_dialogue.open_dialogue(get_tree().get_first_node_in_group("space_ports") as SpacePort)
	assert_bool(_row("STORE").is_empty()).is_false()


func test_there_is_no_store_row_after_the_storm() -> void:
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	_dialogue.open_dialogue(get_tree().get_first_node_in_group("space_ports") as SpacePort)
	assert_bool(_row("STORE").is_empty()).is_true()
