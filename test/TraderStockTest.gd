extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## MOSS's stock and his page (#352): what he sells and at what price, buying (credits spent,
## the thing owned, a station good's day kept through a resumed ledger), his refusals in his
## own voice, trading only while docked at his carrier, what owning gear means for an old
## save, and his page: coming aboard and talking as a text adventure, his stock on its own
## screen, his word on what was bought back in the talk.

const SAVE_FILE := "user://trader_stock_test_save.cfg"

var _gs: GameState
var _ship: Ship
var _station: SpaceStation
var _dialogue: SpacePortDialogue
var _was_active: bool
var _was_file: String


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
	_ship.global_position = Vector2(50000, 50000)  # well away, so MOSS doesn't hail it
	_station = load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	add_child(_station)
	_gs.progress.set_stage(Progress.Stage.ORDINARY)
	Gear.start(_gs.progress)
	_gs.make_station_intact()
	Calendar.restore(2)
	TraderPage.forget()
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
	Pilots.save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


## Docks the ship at MOSS's carrier, which opens his page, and lets the scene type out.
func _open_trader() -> void:
	var carrier := MossCarrier.find(get_tree())
	var berth := carrier.berth()
	_ship.global_position = berth.get_dock_position()
	assert_bool(_ship.dock_at(berth, true)).is_true()
	await get_tree().process_frame
	_dialogue.open_at_trader()
	_page().talk().skip()


func _page() -> TraderPage:
	return _dialogue.trader_page()


## A menu key, through the dialogue as a player's press would go.
func _press(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	_dialogue._input(ev)
	_page().talk().skip()


## Says the reply reading `text`.
func _say(text: String) -> void:
	var at := Array(_page().talk().replies()).find(text)
	assert_int(at).override_failure_message("no reply %s in %s" % [text, _page().talk().replies()]).is_not_negative()
	while _page().talk().selected() != at:
		_press(&"menu_down")
	_press(&"menu_accept")


## Asks what he's got, which brings up the stock.
func _open_stock() -> void:
	_say("What've you got?")
	assert_int(_page().mode).is_equal(TraderPage.Mode.STOCK)


## The stock's row for `label`, as shown.
func _row(label: String) -> Dictionary:
	return _page().stock().row(Array(_page().stock().labels()).find(label))


## The cursor onto the row labelled `label`, then ENTER.
func _buy_row(label: String) -> void:
	var at := Array(_page().stock().labels()).find(label)
	assert_int(at).override_failure_message("no row %s" % label).is_not_negative()
	while _page().stock().selected() != at:
		_press(&"menu_down")
	_press(&"menu_accept")


func _cost(id: String) -> int:
	return int(TraderStock.item(id)["cost"])


func _buy(id: String) -> String:
	return TraderStock.buy(_gs, id, true, Calendar.day)


## SRV-7 has its observatory, as if bought (free).
func _with_globe() -> void:
	StationGoods.record(_gs.progress, StationGoods.OBSERVATORY, Calendar.day)


## Every line on the crew channel now and queued, as [callsign, text].
func _channel() -> Array:
	var out := []
	if RobotRadio.crew_channel.is_active():
		var l := RobotRadio.crew_channel.current_line()
		out.append([l.callsign, l.display_text()])
	for p in RobotRadio.crew_channel.pending():
		out.append([(p["line"] as RadioLine).callsign, (p["line"] as RadioLine).display_text()])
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
		priced[Loc.t(it["label"])] = int(it["cost"])
		assert_str(it["text"]).override_failure_message("what %s is" % it["label"]).is_not_empty()
	assert_dict(priced).is_equal({
		"BIG CELL": 300, "DATA DISK": 100, "FERN": 120, "CLIMBING VINE": 220,
		"MARIGOLD": 300, "CASE OF BEER": 40, "MOUTHWASH": 5,
	})
	assert_str(TraderStock.ITEMS[0]["id"]).is_equal(Gear.CELL)
	assert_dict(TraderStock.item(StationGoods.OBSERVATORY)).override_failure_message("found, not sold").is_empty()
	for id in StationGoods.PLANTS:
		assert_str(TraderStock.item(id)["sort"]).is_equal(TraderStock.GOODS)
		assert_str(TraderStock.item(id)["says"]).is_not_empty()


## The manual's pages with a pilot's marks on them: bought once, and kept in the save.
func test_the_marked_pages_are_bought_once() -> void:
	_gs.stores = 500
	var p := _gs.progress
	assert_bool(Manual.is_marked(Manual.page(Manual.TOWING), p)).is_false()
	assert_str(_buy(TraderStock.MARKED_PAGES)).is_empty()
	assert_int(_gs.stores).is_equal(400)
	assert_bool(TraderStock.owns(_gs, TraderStock.MARKED_PAGES)).is_true()
	assert_bool(Manual.is_marked(Manual.page(Manual.TOWING), p)).is_true()
	assert_bool(Manual.is_marked(Manual.page(Manual.CONTROLS), p)).is_false()
	assert_str(_buy(TraderStock.MARKED_PAGES)).is_not_empty()
	assert_int(_gs.stores).is_equal(400)
	assert_bool(p.resumed().flagged(Progress.MANUAL_MARKED)).is_true()


## The big CELL is on sale: half again the Aux cell.
func test_the_big_cell_is_sold() -> void:
	var full := _gs.cell_capacity()
	assert_str(_buy(Gear.CELL)).is_empty()
	assert_bool(TraderStock.owns(_gs, Gear.CELL)).is_true()
	assert_int(_gs.stores).is_equal(2000 - 300)
	assert_float(_gs.cell_capacity()).is_greater(full)
	assert_str(_buy(Gear.CELL)).is_equal(Said.t(CrewLines.MOSS_OWNED))


## The boost is every ship's own, behind its regulator (Regulator): no money buys it.
func test_the_boost_is_not_for_sale() -> void:
	_gs.stores = 1000000
	assert_str(_buy(Gear.BOOST)).is_equal(Said.t(CrewLines.MOSS_NO_SUCH))
	assert_int(_gs.stores).is_equal(1000000)
	assert_bool(_ship.has_boost()).is_false()


# --- Buying ------------------------------------------------------------------------------

func test_buying_the_cell_spends_credits_and_fits_it() -> void:
	var fitted: Array[String] = []
	var on_fit := func(id: String) -> void: fitted.append(id)
	EventBus.gear_fitted.connect(on_fit)
	assert_str(_buy(Gear.CELL)).is_empty()
	EventBus.gear_fitted.disconnect(on_fit)
	assert_int(_gs.stores).is_equal(2000 - 300)
	assert_bool(_gs.progress.holds(Progress.OWNED_GEAR, Gear.CELL)).is_true()
	assert_array(fitted).is_equal([Gear.CELL])


## MOSS answers gear in the talk aboard, not on the crew channel.
func test_buying_gear_says_nothing_on_the_crew_channel() -> void:
	_buy(Gear.CELL)
	assert_bool(RobotRadio.crew_channel.is_active()).is_false()


func test_a_refused_buy_says_nothing_on_the_crew_channel() -> void:
	_gs.stores = 0
	_buy(Gear.CELL)
	assert_bool(RobotRadio.crew_channel.is_active()).is_false()


## Bought gear goes on the hull at once (HullGear), and comes off when the ledger loses it
## (the dev panel's toggle): the ship matches it every physics step. Opening the boost adds
## nothing to it.
func test_bought_gear_is_drawn_on_the_hull() -> void:
	assert_object(_ship.gs).is_same(_gs)
	await get_tree().physics_frame
	Gear.grant(_gs.progress, Gear.BOOST)
	assert_bool(HullGear.wears(_ship, Gear.BOOST)).is_false()
	assert_bool(HullGear.wears(_ship, Gear.CELL)).is_false()
	_buy(Gear.CELL)
	assert_bool(HullGear.wears(_ship, Gear.CELL)).is_true()
	_gs.progress.unmark(Progress.OWNED_GEAR, Gear.CELL)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_bool(HullGear.wears(_ship, Gear.CELL)).is_false()


func test_the_cell_light_blinks() -> void:
	_buy(Gear.CELL)
	var art := _ship.get_node("Body/%s" % HullGear.ART)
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
	p.set_stage(Progress.Stage.ORDINARY)
	StationGoods.record(p, StationGoods.VINE, 2)
	StationGoods.record(p, StationGoods.OBSERVATORY, 5)
	assert_bool(StationGoods.record(p, StationGoods.VINE, 8)).override_failure_message("owned once").is_false()
	assert_bool(StationGoods.record(p, "gate_stone", 8)).is_false()
	var again := p.resumed()
	assert_int(StationGoods.day_bought(again, StationGoods.VINE)).is_equal(2)
	assert_int(StationGoods.day_bought(again, StationGoods.OBSERVATORY)).is_equal(5)
	assert_bool(StationGoods.owns(again, StationGoods.LIGHTS)).is_false()
	assert_array(StationGoods.owned(again)).is_equal(PackedStringArray([StationGoods.VINE, StationGoods.OBSERVATORY]))


## Every piece of gear and every good, then all of them owned, and nothing is paid for twice.
func test_each_item_is_owned_once() -> void:
	_gs.stores = 20000
	var once := [Gear.CELL] + StationGoods.PLANTS
	for id in once:
		assert_str(_buy(id)).override_failure_message(id).is_empty()
	var left := _gs.stores
	assert_int(left).is_equal(20000 - 300 - 120 - 220 - 300)
	for id in once:
		assert_str(_buy(id)).is_equal(Said.t(CrewLines.MOSS_OWNED))
	assert_int(_gs.stores).is_equal(left)


# --- His refusals ------------------------------------------------------------------------

func test_too_few_credits_is_so_many_short() -> void:
	_with_globe()
	_gs.stores = 40
	assert_str(_buy(Gear.CELL)).is_equal("You're 260 short.")
	assert_str(_buy(StationGoods.FERN)).is_equal("You're 80 short.")
	assert_int(_gs.stores).is_equal(40)
	assert_bool(TraderStock.owns(_gs, Gear.CELL)).is_false()
	assert_bool(TraderStock.owns(_gs, StationGoods.FERN)).is_false()


## The rock by his hatch is talked about, never sold: it isn't in the stock.
func test_the_gate_stone_is_not_in_the_stock() -> void:
	_gs.stores = 1000000
	assert_str(_buy("gate_stone")).is_equal(Said.t(CrewLines.MOSS_NO_SUCH))
	assert_int(_gs.stores).is_equal(1000000)


func test_he_trades_only_with_the_ship_at_his_berth() -> void:
	assert_str(TraderStock.buy(_gs, StationGoods.FERN, false, 2)).is_equal(Said.t(CrewLines.MOSS_CLOSED))
	assert_int(_gs.stores).is_equal(2000)
	assert_bool(_dialogue.aboard()).override_failure_message("not docked").is_false()


func test_he_stops_trading_with_the_storm() -> void:
	_gs.progress.flag(Progress.STORM_HIT)
	assert_bool(TraderStock.is_open(_gs, true)).is_false()
	assert_str(_buy(Gear.CELL)).is_not_empty()
	assert_int(_gs.stores).is_equal(2000)


## Nor the string lights any more.
func test_he_doesnt_carry_anything_else() -> void:
	assert_str(_buy("lights")).is_equal(Said.t(CrewLines.MOSS_NO_SUCH))
	assert_str(_buy(StationGoods.LIGHTS)).is_equal(Said.t(CrewLines.MOSS_NO_SUCH))
	assert_int(_gs.stores).is_equal(2000)


# --- Owning gear -------------------------------------------------------------------------

func test_a_new_game_owns_no_gear() -> void:
	var p := Progress.new()
	p.set_stage(Progress.Stage.DAY_1)
	for id in Gear.ALL:
		assert_bool(Gear.owns(p, id)).is_false()
	p.set_stage(Progress.Stage.ORDINARY)
	assert_bool(Gear.owns(p, Gear.BOOST)).is_false()


## A save from before gear was sold, left on old day `day`.
func _old_save(day: String) -> Progress:
	var store := Progress.MemoryStore.new()
	store.write(Progress.STAGE, PackedStringArray([day]))
	return Progress.new(store).resumed()


func test_an_old_save_past_day_2_owns_the_boost_and_past_day_3_the_cell() -> void:
	assert_bool(Gear.owns(_old_save("DAY_2"), Gear.BOOST)).is_false()
	assert_bool(Gear.owns(_old_save("DAY_3"), Gear.BOOST)).is_true()
	assert_bool(Gear.owns(_old_save("DAY_3"), Gear.CELL)).is_false()
	for day in ["DAY_4", "POST_STORM"]:
		for id in Gear.ALL:
			assert_bool(Gear.owns(_old_save(day), id)).override_failure_message("%s %s" % [day, id]).is_true()


## A new game keeps gear in the ledger alone: a pilot who gets there without the cell or the
## boost still hasn't got them.
func test_a_new_game_past_day_2_is_not_given_its_gear() -> void:
	var p := Progress.new()
	p.set_stage(Progress.Stage.DAY_1)
	Gear.start(p)
	for stage in [Progress.Stage.HEADING, Progress.Stage.OPEN]:
		p.set_stage(stage)
		for id in Gear.ALL:
			assert_bool(Gear.owns(p, id)).is_false()
	assert_bool(Gear.owns(p.resumed(), Gear.BOOST)).is_false()


## A new game started past the storm is given it, and can take it back off.
func test_a_new_game_started_past_the_storm_is_given_the_gear_it_skipped() -> void:
	var p := Progress.new()
	p.set_stage(Progress.Stage.POST_STORM)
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
	p.set_stage(Progress.Stage.ORDINARY)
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


# --- Plants before the globe -------------------------------------------------------------

## A plant can be had before the observatory: it floats about the crew cabin till then.
func test_plants_before_the_globe() -> void:
	for id in StationGoods.PLANTS:
		assert_str(_buy(id)).override_failure_message(id).is_empty()
	assert_int(_gs.stores).is_equal(2000 - 120 - 220 - 300)
	assert_bool(StationGoods.owns(_gs.progress, StationGoods.OBSERVATORY)).is_false()


# --- Supplies ----------------------------------------------------------------------------

## One case of beer a visit, and the crew answer it on the channel, each case its own line.
func test_one_case_of_beer_a_visit_and_the_crew_answer() -> void:
	assert_str(_buy(TraderStock.BEER)).is_empty()
	assert_int(_gs.stores).is_equal(2000 - 40)
	assert_array(_channel()).contains([Said.t(CrewLines.BEER_CREW[0])])
	assert_str(_buy(TraderStock.BEER)).is_equal(Said.t(CrewLines.MOSS_BEER_GONE))
	assert_int(_gs.stores).is_equal(2000 - 40)
	Calendar.restore(5)
	RobotRadio.reset()
	assert_str(_buy(TraderStock.BEER)).override_failure_message("a new case next visit").is_empty()
	assert_array(_channel()).contains([Said.t(CrewLines.BEER_CREW[1])])
	assert_int(TraderStock.bought(_gs.progress, TraderStock.BEER)).is_equal(2)
	assert_bool(TraderStock.owns(_gs, TraderStock.BEER)).is_false()
	for visit in range(2, CrewLines.BEER_CREW.size() + 2):
		Calendar.restore(2 + visit * 3)
		RobotRadio.reset()
		assert_str(_buy(TraderStock.BEER)).is_empty()
		if visit < CrewLines.BEER_CREW.size():
			assert_array(_channel()).contains([Said.t(CrewLines.BEER_CREW[visit])])
		else:
			assert_array(_channel()).is_empty()


## MOSS has no end of mouthwash: buy it as often as the credits go, his line changing as you
## do, and the crew wonder about it once.
func test_mouthwash_never_runs_out() -> void:
	var each: Array = TraderStock.item(TraderStock.MOUTHWASH)["says_each"]
	for i in 12:
		assert_str(_buy(TraderStock.MOUTHWASH)).override_failure_message("bottle %d" % i).is_empty()
		assert_str(TraderStock.says(_gs, TraderStock.MOUTHWASH)).is_equal(Loc.t(each[mini(i, each.size() - 1)]))
	assert_int(_gs.stores).is_equal(2000 - 12 * 5)
	assert_int(TraderStock.bought(_gs.progress, TraderStock.MOUTHWASH)).is_equal(12)
	var crew := _channel().filter(func(l: Array) -> bool: return l[0] != MossCarrier.CALLSIGN)
	assert_array(crew).is_equal([Said.t(CrewLines.MOUTHWASH_CREW)])


func test_supplies_are_kept_through_a_resumed_ledger() -> void:
	_buy(TraderStock.MOUTHWASH)
	_buy(TraderStock.MOUTHWASH)
	_buy(TraderStock.BEER)
	var again := _gs.progress.resumed()
	assert_int(TraderStock.bought(again, TraderStock.MOUTHWASH)).is_equal(2)
	assert_int(TraderStock.bought_on(again, TraderStock.BEER, Calendar.day)).is_equal(1)


# --- His page ------------------------------------------------------------------------------

## Aboard the first time: the scene types out, then his greeting, then the replies.
func test_aboard_the_scene_his_greeting_and_the_replies() -> void:
	var carrier := MossCarrier.find(get_tree())
	_ship.global_position = carrier.berth().get_dock_position()
	assert_bool(_ship.dock_at(carrier.berth(), true)).is_true()
	await get_tree().process_frame
	_dialogue.open_at_trader()
	assert_str(_dialogue._page).is_equal("trader")
	assert_bool(_page().talk().busy()).override_failure_message("typing").is_true()
	assert_array(_page().talk().replies()).override_failure_message("no replies while it types").is_empty()
	_press(&"menu_accept")  # a tap finishes the typing
	await get_tree().process_frame
	var said := _page().talk().transcript()
	assert_str(said[0]).is_equal(Said.t(MossTalk.ARRIVE_FIRST[0][1]))
	assert_str(said[said.size() - 1]).is_equal("MOSS: " + " ".join(PackedStringArray(Said.t(CrewLines.MOSS_TRADER_GREETING[0]))))
	assert_array(_page().talk().replies()).is_equal(PackedStringArray(["What've you got?", "Who are you, exactly?",
		"What's with all the plants?", "I should get back."]))
	assert_str(_dialogue._frame.place()).is_equal(MossTalk.PLACE)


## Back aboard the same day he doesn't greet the pilot all over again; a later visit is short.
func test_back_aboard_the_same_day_and_a_later_visit() -> void:
	await _open_trader()
	_dialogue.close_dialogue()
	_dialogue.open_at_trader()
	_page().talk().skip()
	assert_str(_page().talk().transcript()[0]).is_equal(Said.t(MossTalk.ARRIVE_AGAIN[0][1]))
	Calendar.restore(5)
	_dialogue.close_dialogue()
	_dialogue.open_at_trader()
	_page().talk().skip()
	var said := _page().talk().transcript()
	assert_str(said[0]).is_equal(Said.t(MossTalk.ARRIVE[0][1]))
	assert_str(said[said.size() - 1]).contains(Said.t(CrewLines.MOSS_TRADER_GREETING[1][0]))


## A pilot who skipped his first visit still meets him for the first time.
func test_a_skipped_visit_is_not_a_meeting() -> void:
	Calendar.restore(5)
	await _open_trader()
	var said := _page().talk().transcript()
	assert_str(said[0]).is_equal(Said.t(MossTalk.ARRIVE_FIRST[0][1]))
	assert_str(said[said.size() - 1]).contains(Said.t(CrewLines.MOSS_TRADER_GREETING[0][0]))


## Asking him things: his answer, the reply greyed once asked, a second ask, and the mint only
## once the plants have come up.
func test_asking_him_things() -> void:
	await _open_trader()
	_say("What's with all the plants?")
	assert_str(_page().talk().last_said("MOSS")).is_equal(Said.t(MossTalk.ANSWERS["plants"][1][1]))
	assert_array(_page().talk().replies()).contains(["Why does it smell like mint in here?"])
	_say("What's with all the plants?")
	assert_str(_page().talk().last_said("MOSS")).is_equal(Said.t(MossTalk.ASKED_AGAIN[0][1]))
	assert_int(_page().mode).is_equal(TraderPage.Mode.TALK)


## "What've you got?" brings up the stock: every row with its price, beside the talk.
func test_his_stock_screen() -> void:
	_gs.stores = 200
	await _open_trader()
	_open_stock()
	assert_array(_page().stock().labels()).is_equal(PackedStringArray(["BIG CELL", "DATA DISK",
		"FERN", "CLIMBING VINE", "MARIGOLD", "CASE OF BEER", "MOUTHWASH"]))
	assert_int(_row("MARIGOLD")["price"]).is_equal(StockList.Price.SHORT)
	assert_int(_row("FERN")["price"]).is_equal(StockList.Price.OK)
	assert_str(_page().stock().detail()).contains("Fifty percent more battery").contains("100 SHORT")
	assert_bool(_page().talk().is_visible_in_tree()).override_failure_message("the talk stays up beside it").is_true()
	assert_str(_dialogue._frame.place()).is_equal(MossTalk.PLACE)
	assert_str(_dialogue._frame._aside.text).contains("200 CR")
	# What he said comes along to the foot, until a key moves on from it
	assert_str(_dialogue._frame.message()).is_equal("MOSS: " + Said.t(MossTalk.STOCK_OPEN[1][1]))
	_press(&"menu_down")
	_press(&"menu_up")
	assert_str(_dialogue._frame.message()).contains("100 SHORT")


## The data disk goes into the ship: no keys till it has, then the Log on its SHIP tab, and closing
## that is back in the talk, where he answers it.
func test_the_data_disk_goes_into_the_ship() -> void:
	_gs.progress.flag(Progress.SALVAGE_TAUGHT)
	var log_ui := auto_free(load("res://ui/log/LogUI.tscn").instantiate()) as LogUI
	add_child(log_ui)
	await _open_trader()
	_open_stock()
	_buy_row("DATA DISK")
	assert_str(_row("DATA DISK")["right"]).is_equal("OWNED")
	_press(&"menu_back")
	assert_int(_page().mode).override_failure_message("no keys while it is on its way").is_equal(TraderPage.Mode.STOCK)
	_page()._disk.custom_step(TraderPage.DISK_AFTER + 0.01)
	assert_bool(log_ui.visible).is_true()
	log_ui._shutter._turn.custom_step(1.0)
	var tab := log_ui._tabs[LogUI.SHIP_TAB] as ManualTab
	assert_str(log_ui.active_tab_title()).is_equal("SHIP")
	assert_bool(tab.disk().is_running()).is_true()
	tab.handle_action(&"menu_accept")
	log_ui.close_log()
	get_tree().paused = false
	assert_int(_page().mode).is_equal(TraderPage.Mode.TALK)
	_page()._stock._slide.custom_step(1.0)
	_page().talk().skip()
	var said := _page().talk().transcript()
	assert_array(said).contains(["BOUGHT  DATA DISK  100 CR", Said.t(MossTalk.STOCK_BOUGHT_DISK)])
	assert_array(said).contains(["MOSS: " + Loc.t(TraderStock.item(TraderStock.MARKED_PAGES)["says"])])


## ENTER on a row buys it there and then; ESC goes back to the talk, where he answers it.
func test_buying_from_the_stock_and_his_answer_in_the_talk() -> void:
	await _open_trader()
	assert_bool(_dialogue.aboard()).is_true()
	var saved := [0]
	_dialogue.purchased.connect(func() -> void: saved[0] += 1)
	_open_stock()
	_buy_row("FERN")
	assert_int(saved[0]).is_equal(1)
	assert_int(_gs.stores).is_equal(2000 - 120)
	assert_str(_row("FERN")["right"]).is_equal("OWNED")
	assert_int(_row("FERN")["price"]).is_equal(StockList.Price.DONE)
	_press(&"menu_accept")  # again: he has it already
	assert_int(saved[0]).is_equal(1)
	assert_str(_page().stock().detail()).contains(Said.t(CrewLines.MOSS_OWNED))
	_buy_row("CASE OF BEER")
	assert_str(_row("CASE OF BEER")["right"]).is_equal("GONE")
	_press(&"menu_back")
	assert_int(_page().mode).is_equal(TraderPage.Mode.TALK)
	var said := _page().talk().transcript()
	assert_array(said).contains(["BOUGHT  FERN, CASE OF BEER  160 CR"])
	assert_array(said).contains(["MOSS: " + Loc.t(TraderStock.item(StationGoods.FERN)["says"])])
	assert_array(said).contains(["MOSS: " + Loc.t(TraderStock.item(TraderStock.BEER)["says_each"][0])])
	assert_str(_page().talk().last_said("MOSS")).is_equal(Said.t(MossTalk.ANYTHING_ELSE))
	assert_array(_page().talk().replies()).contains(["What've you got?"])


## Nothing bought: he lets the pilot look.
func test_just_looking() -> void:
	await _open_trader()
	_open_stock()
	_press(&"menu_back")
	assert_str(_page().talk().last_said("MOSS")).is_equal(Said.t(MossTalk.STOCK_NOTHING[1][1]))


## A purse too short: refused on the stock screen in his words, nothing spent.
func test_a_short_purse_is_refused_on_the_stock() -> void:
	_gs.stores = 10
	await _open_trader()
	_open_stock()
	_buy_row("MARIGOLD")
	assert_str(_page().stock().detail()).contains("MOSS: You're 290 short.")
	assert_int(_gs.stores).is_equal(10)
	_press(&"menu_down")
	assert_str(_page().stock().detail()).override_failure_message("the refusal goes with the cursor").not_contains("MOSS:")


## Mouthwash as often as you like, his line moving on each time.
func test_mouthwash_twice_from_the_stock() -> void:
	await _open_trader()
	_open_stock()
	_buy_row("MOUTHWASH")
	_press(&"menu_accept")
	assert_str(_row("MOUTHWASH")["right"]).is_equal("5")
	_press(&"menu_back")
	assert_array(_page().talk().transcript()).contains(["MOSS: " + Loc.t(TraderStock.item(TraderStock.MOUTHWASH)["says_each"][1])])


## The cell bought on his page: nothing on the crew channel, his word is in the talk.
func test_gear_from_the_page_is_answered_in_the_talk() -> void:
	await _open_trader()
	_open_stock()
	_buy_row("BIG CELL")
	_press(&"menu_back")
	var says := Loc.t(TraderStock.item(Gear.CELL)["says"])
	assert_array(_channel().filter(func(l: Array) -> bool: return l[1] == says)).is_empty()
	assert_array(_page().talk().transcript()).contains(["MOSS: " + says])


## "I should get back." has him see the pilot off; ENTER then closes. ESC while talking closes
## at once.
func test_leaving() -> void:
	await _open_trader()
	var closed := [0]
	_dialogue.dialogue_closed.connect(func() -> void: closed[0] += 1)
	_say("I should get back.")
	assert_int(_page().mode).is_equal(TraderPage.Mode.LEAVING)
	assert_str(_page().talk().last_said("MOSS")).is_equal(Said.t(MossTalk.BYE))
	assert_bool(_dialogue.visible).is_true()
	_press(&"menu_accept")
	assert_bool(_dialogue.visible).is_false()
	assert_int(closed[0]).is_equal(1)
	_dialogue.open_at_trader()
	_page().talk().skip()
	_press(&"menu_back")
	assert_bool(_dialogue.visible).is_false()
	assert_int(closed[0]).is_equal(2)


## SRV-7's dock menu has no STORE row on any day (#350).
func test_the_dock_menu_has_no_store_row() -> void:
	for stage in [Progress.Stage.DAY_1, Progress.Stage.ORDINARY, Progress.Stage.HEADING, Progress.Stage.OPEN, Progress.Stage.POST_STORM]:
		_gs.progress.set_stage(stage)
		_dialogue.open_dialogue(get_tree().get_first_node_in_group("space_ports") as SpacePort)
		_dialogue.station_page().talk().skip()
		var replies := Array(_dialogue.station_page().talk().replies())
		assert_array(replies).override_failure_message(Progress.Stage.keys()[stage]).contains([Said.t(CrewTalk.OUT), Said.t(CrewTalk.REST)])
		for r: String in replies:
			assert_bool("store" in r.to_lower() or "trade" in r.to_lower()).is_false()
		_dialogue.close_dialogue()
