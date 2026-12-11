extends GdUnitTestSuite

## MOSS's stock and his TRADER page (#352): what he sells and at what price, buying (credits
## spent, the thing owned, a station good's day kept through a resumed ledger), his refusals
## in his own voice, the gate stone never sold at any count of credits, trading only while
## docked at his carrier, what owning gear means for an old save, and the page showing his
## word on the item under the cursor.

const SAVE_FILE := "user://trader_stock_test_save.cfg"

var _gs: GameState
var _ship: Ship
var _station: SpaceStation
var _dialogue: SpacePortDialogue
var _was_active: bool
var _was_file: String


func before_test() -> void:
	_was_active = Playtest.active
	_was_file = Playtest._save_file
	Playtest.active = true
	Playtest._save_file = SAVE_FILE
	RobotRadio.reset()
	MossCarrier.force = MossCarrier.Force.AUTO
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	add_child(_ship)
	_ship.global_position = Vector2(50000, 50000)  # well away, so MOSS doesn't hail it
	_station = load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	add_child(_station)
	_gs.progress.set_stage(Progress.Stage.DAY_2)
	Gear.start(_gs.progress)
	_gs.make_station_intact()
	Calendar.restore(2)
	await get_tree().process_frame
	MossCarrier.find(get_tree()).refresh()
	_dialogue = load("res://ui/SpacePortDialogue.tscn").instantiate() as SpacePortDialogue
	add_child(_dialogue)
	_gs.stores = 2000


func after_test() -> void:
	_dialogue.free()
	await get_tree().process_frame  # the rows it replaced go at the frame's end
	_station.free()
	_ship.free()
	RobotRadio.reset()
	Calendar.restore(Calendar.FIRST_DAY)
	Playtest.active = _was_active
	Playtest._save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


## Docks the ship at MOSS's carrier and opens his TRADER page.
func _open_trader() -> void:
	var carrier := MossCarrier.find(get_tree())
	carrier.settle()
	var berth := carrier.berth()
	_ship.global_position = berth.get_dock_position()
	assert_bool(_ship.dock_at(berth, true)).is_true()
	await get_tree().process_frame
	_dialogue.open_at_trader()
	_dialogue._show_page("trader")


func _row(label: String) -> Dictionary:
	for item in _dialogue._menu_items:
		if item["label"] == label:
			return item
	return {}


## Puts the cursor on the row labelled `label` and previews it, as the arrow keys would.
func _select(label: String) -> void:
	for i in _dialogue._menu_items.size():
		if _dialogue._menu_items[i]["label"] == label:
			_dialogue._selected_index = i
			_dialogue._trader_page.say("")
			_dialogue._update_menu_display()
			return
	fail("no row %s" % label)


func _cost(id: String) -> int:
	return int(TraderStock.item(id)["cost"])


func _buy(id: String) -> String:
	return TraderStock.buy(_gs, id, true, Calendar.day)


## SRV-7 has its observatory, as if bought (free): plants can be had.
func _with_globe() -> void:
	StationGoods.record(_gs.progress, StationGoods.OBSERVATORY, Calendar.day)


## Every line on the crew channel now and queued, as [callsign, text].
func _channel() -> Array:
	var out := []
	if RobotRadio.crew_channel.is_active():
		var l := RobotRadio.crew_channel.current_line()
		out.append([l.callsign, l.text])
	for p in RobotRadio.crew_channel.pending():
		out.append([(p["line"] as RadioLine).callsign, (p["line"] as RadioLine).text])
	return out


## A ledger as an old save resumes it: stage `stage` kept, nothing bought.
func _resumed_at(stage: Progress.Stage) -> Progress:
	var store := Progress.MemoryStore.new()
	store.write(Progress.STAGE, PackedStringArray([Progress.Stage.keys()[stage]]))
	return Progress.new(store).resumed()


# --- What he sells -----------------------------------------------------------------------

func test_the_stock_and_its_prices() -> void:
	var priced := {}
	for it in TraderStock.ITEMS:
		priced[it["label"]] = int(it["cost"])
		assert_str(it["remark"]).override_failure_message("a remark on %s" % it["label"]).is_not_empty()
	assert_dict(priced).is_equal({
		"BOOST RIG": 300, "OBSERVATORY": 500, "FERN": 120, "CLIMBING VINE": 220, "MARIGOLD": 300,
		"STRING LIGHTS": 180, "CASE OF BEER": 40, "MOUTHWASH": 5, "UNKNOWN STONE": 99999,
	})
	assert_str(TraderStock.ITEMS[0]["id"]).is_equal(Gear.BOOST)
	assert_str(TraderStock.item(Gear.BOOST)["text"]).contains("Tears loose what thrust can't")
	for id in StationGoods.ALL:
		assert_str(TraderStock.item(id)["sort"]).is_equal(TraderStock.GOODS)
		assert_str(TraderStock.item(id)["says"]).is_not_empty()


## The big CELL is off sale (#350); an old save that bought it keeps it.
func test_the_big_cell_is_not_sold() -> void:
	assert_dict(TraderStock.item(Gear.CELL)).is_empty()
	assert_str(_buy(Gear.CELL)).is_equal(CrewLines.MOSS_NO_SUCH)
	assert_bool(TraderStock.owns(_gs, Gear.CELL)).is_false()
	assert_int(_gs.stores).is_equal(2000)


# --- Buying ------------------------------------------------------------------------------

func test_buying_the_rig_spends_credits_and_fits_it() -> void:
	var fitted: Array[String] = []
	var on_fit := func(id: String) -> void: fitted.append(id)
	EventBus.gear_fitted.connect(on_fit)
	assert_str(_buy(Gear.BOOST)).is_empty()
	EventBus.gear_fitted.disconnect(on_fit)
	assert_int(_gs.stores).is_equal(2000 - 300)
	assert_bool(_gs.progress.holds(Progress.OWNED_GEAR, Gear.BOOST)).is_true()
	assert_bool(TraderStock.owns(_gs, Gear.BOOST)).is_true()
	assert_bool(_ship.has_boost()).is_true()
	assert_array(fitted).is_equal([Gear.BOOST])


## MOSS fits the rig himself and says so on the crew channel.
func test_buying_the_rig_has_moss_say_so_on_the_crew_channel() -> void:
	_buy(Gear.BOOST)
	var line := RobotRadio.crew_channel.current_line()
	assert_object(line).is_not_null()
	assert_str(line.callsign).is_equal("MOSS")
	assert_str(line.text).is_equal(TraderStock.item(Gear.BOOST)["says"])


func test_a_refused_buy_says_nothing_on_the_crew_channel() -> void:
	_gs.stores = 0
	_buy(Gear.BOOST)
	assert_bool(RobotRadio.crew_channel.is_active()).is_false()


## Bought gear goes on the hull at once (HullGear), and comes off when the ledger loses it
## (the dev panel's toggle): the ship matches it every physics step. The big cell is an old
## save's, granted.
func test_bought_gear_is_drawn_on_the_hull() -> void:
	assert_object(_ship.gs).is_same(_gs)
	await get_tree().physics_frame
	for id in Gear.ALL:
		assert_bool(HullGear.wears(_ship, id)).is_false()
	_buy(Gear.BOOST)
	assert_bool(HullGear.wears(_ship, Gear.BOOST)).is_true()
	assert_bool(HullGear.wears(_ship, Gear.CELL)).is_false()
	Gear.grant(_gs.progress, Gear.CELL)
	assert_bool(HullGear.wears(_ship, Gear.CELL)).is_true()
	_gs.progress.unmark(Progress.OWNED_GEAR, Gear.BOOST)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_bool(HullGear.wears(_ship, Gear.BOOST)).is_false()
	assert_bool(HullGear.wears(_ship, Gear.CELL)).is_true()


## The cell's light sits on top of the booster whichever was bought first, and blinks.
func test_the_cell_light_sits_on_the_booster_and_blinks() -> void:
	Gear.grant(_gs.progress, Gear.CELL)
	_buy(Gear.BOOST)
	var art := _ship.get_node("Body/%s" % HullGear.ART)
	assert_str(String(art.get_child(-1).name)).is_equal(Gear.CELL)
	var light := art.get_node(NodePath(Gear.CELL)) as Node2D
	HullGear.blink(_ship, 0.1)
	assert_bool(light.visible).is_true()
	HullGear.blink(_ship, HullGear.BLINK * 0.75)
	assert_bool(light.visible).is_false()


func test_buying_a_fern_keeps_the_day_it_was_bought() -> void:
	Calendar.restore(5)
	_with_globe()
	var heard: Array[String] = []
	var on_bought := func(id: String) -> void: heard.append(id)
	EventBus.station_goods_bought.connect(on_bought)
	assert_str(_buy(StationGoods.FERN)).is_empty()
	EventBus.station_goods_bought.disconnect(on_bought)
	assert_int(_gs.stores).is_equal(2000 - 120)
	assert_bool(StationGoods.owns(_gs.progress, StationGoods.FERN)).is_true()
	assert_int(StationGoods.day_bought(_gs.progress, StationGoods.FERN)).is_equal(5)
	assert_int(StationGoods.days_owned(_gs.progress, StationGoods.FERN, 8)).is_equal(3)
	assert_bool(StationGoods.owns(_gs.progress, StationGoods.VINE)).is_false()
	assert_int(StationGoods.day_bought(_gs.progress, StationGoods.VINE)).is_equal(-1)
	assert_array(heard).is_equal([StationGoods.FERN])
	assert_bool(RobotRadio.crew_channel.is_active()).override_failure_message("goods say nothing on air").is_false()


func test_station_goods_survive_a_resumed_ledger() -> void:
	var store := Progress.MemoryStore.new()
	var p := Progress.new(store)
	p.set_stage(Progress.Stage.DAY_2)
	StationGoods.record(p, StationGoods.VINE, 2)
	StationGoods.record(p, StationGoods.OBSERVATORY, 5)
	assert_bool(StationGoods.record(p, StationGoods.VINE, 8)).override_failure_message("owned once").is_false()
	assert_bool(StationGoods.record(p, "gate_stone", 8)).is_false()
	var again := p.resumed()
	assert_int(StationGoods.day_bought(again, StationGoods.VINE)).is_equal(2)
	assert_int(StationGoods.day_bought(again, StationGoods.OBSERVATORY)).is_equal(5)
	assert_bool(StationGoods.owns(again, StationGoods.LIGHTS)).is_false()
	assert_array(StationGoods.owned(again)).is_equal(PackedStringArray([StationGoods.VINE, StationGoods.OBSERVATORY]))


## Every good (the globe first, so the plants can follow), then all of them owned, and
## nothing is paid for twice.
func test_each_item_is_owned_once() -> void:
	for id in [Gear.BOOST] + StationGoods.ALL:
		assert_str(_buy(id)).override_failure_message(id).is_empty()
	var left := _gs.stores
	assert_int(left).is_equal(2000 - 300 - 500 - 120 - 220 - 300 - 180)
	for id in [Gear.BOOST] + StationGoods.ALL:
		assert_str(_buy(id)).is_equal(CrewLines.MOSS_OWNED)
	assert_int(_gs.stores).is_equal(left)


# --- His refusals ------------------------------------------------------------------------

func test_too_few_credits_is_so_many_short() -> void:
	_with_globe()
	_gs.stores = 40
	assert_str(_buy(Gear.BOOST)).is_equal("You're 260 short.")
	assert_str(_buy(StationGoods.FERN)).is_equal("You're 80 short.")
	assert_int(_gs.stores).is_equal(40)
	assert_bool(TraderStock.owns(_gs, Gear.BOOST)).is_false()
	assert_bool(TraderStock.owns(_gs, StationGoods.FERN)).is_false()


func test_the_gate_stone_is_never_for_sale() -> void:
	for credits in [0, 99998, 99999, 1000000]:
		_gs.stores = credits
		assert_str(TraderStock.refusal(_gs, TraderStock.STONE, true)).is_equal(CrewLines.MOSS_NOT_FOR_SALE)
		assert_str(_buy(TraderStock.STONE)).is_equal(CrewLines.MOSS_NOT_FOR_SALE)
		assert_int(_gs.stores).is_equal(credits)
		assert_bool(TraderStock.owns(_gs, TraderStock.STONE)).is_false()
	assert_int(_gs.progress.count(Progress.STATION_GOODS)).is_equal(0)


func test_he_trades_only_with_the_ship_at_his_berth() -> void:
	assert_str(TraderStock.buy(_gs, StationGoods.FERN, false, 2)).is_equal(CrewLines.MOSS_CLOSED)
	assert_int(_gs.stores).is_equal(2000)
	assert_bool(_dialogue.aboard()).override_failure_message("not docked").is_false()


func test_he_stops_trading_with_the_storm() -> void:
	_gs.progress.flag(Progress.STORM_HIT)
	assert_bool(TraderStock.is_open(_gs, true)).is_false()
	assert_str(_buy(Gear.BOOST)).is_not_empty()
	assert_int(_gs.stores).is_equal(2000)


func test_he_doesnt_carry_anything_else() -> void:
	assert_str(_buy("lights")).is_equal(CrewLines.MOSS_NO_SUCH)
	assert_int(_gs.stores).is_equal(2000)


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
## buying still has to buy, and MOSS still sells it to them.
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


# --- The globe first -------------------------------------------------------------------

## Plants want the observatory: MOSS won't sell one before it is bought, and they are dim.
func test_no_plants_before_the_globe() -> void:
	for id in StationGoods.PLANTS:
		assert_str(_buy(id)).override_failure_message(id).is_equal(CrewLines.MOSS_NEEDS_GLASS)
	assert_int(_gs.stores).is_equal(2000)
	assert_str(_buy(StationGoods.LIGHTS)).override_failure_message("the lights need no glass").is_empty()
	assert_str(_buy(StationGoods.OBSERVATORY)).is_empty()
	assert_int(_gs.stores).is_equal(2000 - 180 - 500)
	assert_str(_buy(StationGoods.FERN)).is_empty()


func test_the_plants_are_dim_until_the_globe_is_bought() -> void:
	await _open_trader()
	assert_bool(_row("FERN")["dim"]).is_true()
	assert_bool(_row("OBSERVATORY")["dim"]).is_false()
	_select("OBSERVATORY")
	_dialogue._activate_selection()
	assert_str(_row("OBSERVATORY")["right"]).is_equal("OWNED")
	assert_bool(_row("FERN")["dim"]).is_false()


# --- Supplies ----------------------------------------------------------------------------

## One case of beer a visit, and the crew answer it on the channel, each case its own line.
func test_one_case_of_beer_a_visit_and_the_crew_answer() -> void:
	assert_str(_buy(TraderStock.BEER)).is_empty()
	assert_int(_gs.stores).is_equal(2000 - 40)
	assert_array(_channel()).contains([CrewLines.BEER_CREW[0]])
	assert_str(_buy(TraderStock.BEER)).is_equal(CrewLines.MOSS_BEER_GONE)
	assert_int(_gs.stores).is_equal(2000 - 40)
	Calendar.restore(5)
	RobotRadio.reset()
	assert_str(_buy(TraderStock.BEER)).override_failure_message("a new case next visit").is_empty()
	assert_array(_channel()).contains([CrewLines.BEER_CREW[1]])
	assert_int(TraderStock.bought(_gs.progress, TraderStock.BEER)).is_equal(2)
	assert_bool(TraderStock.owns(_gs, TraderStock.BEER)).is_false()


## MOSS has no end of mouthwash: buy it as often as the credits go, his line changing as you
## do, and the crew wonder about it once.
func test_mouthwash_never_runs_out() -> void:
	var each: Array = TraderStock.item(TraderStock.MOUTHWASH)["says_each"]
	for i in 12:
		assert_str(_buy(TraderStock.MOUTHWASH)).override_failure_message("bottle %d" % i).is_empty()
		assert_str(TraderStock.says(_gs, TraderStock.MOUTHWASH)).is_equal(each[mini(i, each.size() - 1)])
	assert_int(_gs.stores).is_equal(2000 - 12 * 5)
	assert_int(TraderStock.bought(_gs.progress, TraderStock.MOUTHWASH)).is_equal(12)
	var crew := _channel().filter(func(l: Array) -> bool: return l[0] != MossCarrier.CALLSIGN)
	assert_array(crew).is_equal([CrewLines.MOUTHWASH_CREW])


func test_supplies_are_kept_through_a_resumed_ledger() -> void:
	_buy(TraderStock.MOUTHWASH)
	_buy(TraderStock.MOUTHWASH)
	_buy(TraderStock.BEER)
	var again := _gs.progress.resumed()
	assert_int(TraderStock.bought(again, TraderStock.MOUTHWASH)).is_equal(2)
	assert_int(TraderStock.bought_on(again, TraderStock.BEER, Calendar.day)).is_equal(1)


func test_the_page_shows_the_beer_gone_once_bought() -> void:
	await _open_trader()
	assert_str(_row("CASE OF BEER")["right"]).is_equal("40 CR")
	_select("CASE OF BEER")
	_dialogue._activate_selection()
	assert_str(_row("CASE OF BEER")["right"]).is_equal("GONE")
	assert_bool(_row("CASE OF BEER")["dim"]).is_true()
	_select("MOUTHWASH")
	_dialogue._activate_selection()
	_dialogue._activate_selection()
	assert_str(_row("MOUTHWASH")["right"]).is_equal("5 CR")
	assert_str(_dialogue.trader_remark()).is_equal(TraderStock.item(TraderStock.MOUTHWASH)["says_each"][1])


# --- The TRADER page ---------------------------------------------------------------------

func test_the_page_lists_the_stock_with_prices_and_back() -> void:
	_with_globe()
	await _open_trader()
	var labels := _dialogue._menu_items.map(func(i: Dictionary) -> String: return i["label"])
	assert_array(labels).is_equal(["BOOST RIG", "OBSERVATORY", "FERN", "CLIMBING VINE", "MARIGOLD",
		"STRING LIGHTS", "CASE OF BEER", "MOUTHWASH", "UNKNOWN STONE", "BACK"])
	assert_str(_row("UNKNOWN STONE")["right"]).is_equal("99,999 CR")
	assert_str(_row("FERN")["right"]).is_equal("120 CR")
	assert_bool(_row("UNKNOWN STONE")["dim"]).is_true()
	assert_bool(_row("FERN")["dim"]).is_false()
	assert_str(_dialogue._page_header.text).is_equal(TerminalWindow.spaced("TRADER"))
	assert_str(_dialogue._trader_page.greeting()).is_equal("\n".join(PackedStringArray(CrewLines.MOSS_TRADER_GREETING[0])))
	_row("BACK")["action"].call()
	assert_str(_dialogue._page).is_equal("hub")


## What can't be afforded is dim, but the cursor still lands on it so MOSS has his say.
func test_too_dear_is_dim_but_selectable() -> void:
	_with_globe()
	_gs.stores = 150
	await _open_trader()
	assert_bool(_row("BOOST RIG")["dim"]).is_true()
	assert_bool(_row("BOOST RIG")["enabled"]).is_true()
	assert_bool(_row("FERN")["dim"]).is_false()
	_dialogue._move_selection(1)
	_dialogue._move_selection(1)
	assert_str(_dialogue.selected_label()).is_equal("FERN")


func test_the_page_shows_his_word_on_the_item_under_the_cursor() -> void:
	await _open_trader()
	assert_str(_dialogue.selected_label()).is_equal("BOOST RIG")
	assert_str(_dialogue.trader_remark()).is_equal(TraderStock.item(Gear.BOOST)["remark"])
	assert_str(_dialogue._trader_page.shown_text()).contains("Fits the Burn").not_contains("{key:")
	_select("FERN")
	assert_str(_dialogue.trader_remark()).is_equal(TraderStock.item(StationGoods.FERN)["remark"])
	assert_str(_dialogue._trader_page.shown_text()).is_empty()
	_select("UNKNOWN STONE")
	assert_str(_dialogue.trader_remark()).is_equal(TraderStock.item(TraderStock.STONE)["remark"])


func test_the_page_buys_and_moss_answers() -> void:
	_with_globe()
	await _open_trader()
	assert_bool(_dialogue.aboard()).is_true()
	var saved := [0]
	_dialogue.purchased.connect(func() -> void: saved[0] += 1)
	_select("FERN")
	_dialogue._activate_selection()
	assert_int(saved[0]).is_equal(1)
	assert_str(_dialogue.trader_remark()).is_equal(TraderStock.item(StationGoods.FERN)["says"])
	assert_str(_row("FERN")["right"]).is_equal("OWNED")
	assert_str(_dialogue.selected_label()).is_equal("FERN")
	_dialogue._activate_selection()
	assert_int(saved[0]).is_equal(1)
	assert_str(_dialogue.trader_remark()).is_equal(CrewLines.MOSS_OWNED)
	# Moving on, he talks about what's under the cursor again
	_dialogue._move_selection(1)
	assert_str(_dialogue.trader_remark()).is_equal(TraderStock.item(StationGoods.VINE)["remark"])


func test_the_page_refuses_the_stone_and_a_short_purse() -> void:
	_gs.stores = 1000000
	await _open_trader()
	_select("UNKNOWN STONE")
	_dialogue._activate_selection()
	assert_str(_dialogue.trader_remark()).is_equal(CrewLines.MOSS_NOT_FOR_SALE)
	assert_int(_gs.stores).is_equal(1000000)
	_gs.stores = 10
	_select("OBSERVATORY")
	_dialogue._activate_selection()
	assert_str(_dialogue.trader_remark()).is_equal("You're 490 short.")


## The rig bought from the page: the channel carries MOSS's line once, not twice.
func test_the_page_puts_the_rigs_line_on_the_channel_once() -> void:
	await _open_trader()
	_row("BOOST RIG")["action"].call()
	var says: String = TraderStock.item(Gear.BOOST)["says"]
	var lines: Array[RadioLine] = []
	if RobotRadio.crew_channel.is_active():
		lines.append(RobotRadio.crew_channel.current_line())
	for p in RobotRadio.crew_channel.pending():
		lines.append(p["line"] as RadioLine)
	var said := lines.filter(func(l: RadioLine) -> bool: return l.text == says)
	assert_int(said.size()).is_equal(1)
	assert_str(said[0].callsign).is_equal("MOSS")


## SRV-7's dock menu has no STORE row on any day (#350).
func test_the_dock_menu_has_no_store_row() -> void:
	for stage in [Progress.Stage.DAY_1, Progress.Stage.DAY_2, Progress.Stage.DAY_3, Progress.Stage.DAY_4, Progress.Stage.POST_STORM]:
		_gs.progress.set_stage(stage)
		_dialogue.open_dialogue(get_tree().get_first_node_in_group("space_ports") as SpacePort)
		assert_bool(_row("SHIP").is_empty() and _row("REST").is_empty()) \
			.override_failure_message("the hub is up").is_false()
		assert_bool(_row("STORE").is_empty()).override_failure_message(Progress.Stage.keys()[stage]).is_true()
		assert_bool(_row("TRADER").is_empty()).is_true()
		_dialogue.close_dialogue()
