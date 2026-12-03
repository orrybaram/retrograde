extends GdUnitTestSuite

## SRV-7's store: what can be bought, when, and the dock menu's STORE page.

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
	_gs.make_station_intact()
	await get_tree().process_frame
	_dialogue = load("res://ui/SpacePortDialogue.tscn").instantiate() as SpacePortDialogue
	add_child(_dialogue)
	_ship.drive.fuel = _ship.drive.max_fuel * 0.5
	_gs.stores = 200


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


func test_several_decorations_can_be_owned_and_shown_at_once() -> void:
	assert_str(DockStore.buy(_gs, "lights")).is_empty()
	assert_str(DockStore.buy(_gs, "sign")).is_empty()
	assert_int(_gs.stores).is_equal(200 - 45 - 90)
	assert_array(BerthDecoration.owned(_gs.progress)).is_equal(["lights", "sign"])
	var deco := get_tree().get_first_node_in_group(BerthDecoration.GROUP) as BerthDecoration
	assert_array(deco.kinds).is_equal(["lights", "sign"])


func test_one_is_never_paid_for_twice() -> void:
	DockStore.buy(_gs, "lights")
	assert_str(DockStore.buy(_gs, "lights")).contains("own")
	assert_int(_gs.stores).is_equal(155)


func test_too_few_credits_buys_nothing() -> void:
	_gs.stores = 40
	assert_str(DockStore.buy(_gs, "fern")).is_equal("You need 30 more CR.")
	assert_int(_gs.stores).is_equal(40)
	assert_bool(DockStore.owns(_gs, "fern")).is_false()


func test_it_sells_only_decorations() -> void:
	for it in DockStore.ITEMS:
		assert_bool(it["id"] in BerthDecoration.KINDS).is_true()


func test_the_store_closes_with_the_storm() -> void:
	assert_bool(DockStore.is_open(_gs)).is_true()
	_gs.progress.flag(Progress.STORM_HIT)
	assert_bool(DockStore.is_open(_gs)).is_false()
	assert_str(DockStore.buy(_gs, "lights")).is_not_empty()
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	assert_bool(DockStore.is_open(_gs)).is_false()


func test_the_page_buys_and_the_crew_react() -> void:
	_open_store()
	var saved := [0]
	_dialogue.purchased.connect(func() -> void: saved[0] += 1)
	_row("STRING LIGHTS")["action"].call()
	assert_str(_dialogue._store_page._note.text).contains("DALLA")
	assert_int(saved[0]).is_equal(1)
	_row("STRING LIGHTS")["action"].call()
	assert_int(saved[0]).is_equal(1)
	assert_str(_row("STRING LIGHTS")["right"]).is_equal("OWNED")
	_row("BACK")["action"].call()
	assert_str(_dialogue._page).is_equal("hub")


func test_there_is_no_store_row_after_the_storm() -> void:
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	_dialogue.open_dialogue(get_tree().get_first_node_in_group("space_ports") as SpacePort)
	assert_bool(_row("STORE").is_empty()).is_true()
