extends GdUnitTestSuite

## Credits gained fly into the HUD's Stores readout as chips (ui/CreditChips.gd): what's in
## the air is held back from the readout until it lands, the tag counts what has landed, and
## the readout ends where the Stores are.

var _label: Label
var _chips: CreditChips


func before_test() -> void:
	var root := auto_free(Control.new()) as Control
	root.size = Vector2(1280, 720)
	add_child(root)
	_label = Label.new()
	_label.text = "340 CR"
	_label.position = Vector2(150, 640)
	root.add_child(_label)
	_chips = CreditChips.new()
	_chips.label = _label
	root.add_child(_chips)


## Long enough for any run of chips to land.
func _fly_all() -> void:
	for i in 200:
		_chips.advance(1.0 / 60.0)


func test_chip_count_grows_with_the_amount_within_bounds() -> void:
	assert_int(CreditChips.chip_count(1)).is_equal(1)
	assert_int(CreditChips.chip_count(4)).is_equal(CreditChips.MIN_CHIPS)
	assert_int(CreditChips.chip_count(25)).is_equal(5)
	assert_int(CreditChips.chip_count(120)).is_equal(10)
	assert_int(CreditChips.chip_count(480)).is_equal(CreditChips.MAX_CHIPS)


func test_a_gain_is_held_in_the_air_then_lands_whole() -> void:
	_chips.launch(120, Vector2(900, 200))
	assert_int(_chips.unlanded()).is_equal(120)
	_chips.advance(0.3)
	assert_int(_chips.unlanded()).override_failure_message("none there yet").is_equal(120)
	_fly_all()
	assert_int(_chips.unlanded()).is_equal(0)


func test_chips_land_a_share_at_a_time() -> void:
	_chips.launch(480, Vector2(1200, 100))
	var seen := {}
	for i in 200:
		_chips.advance(1.0 / 60.0)
		seen[_chips.unlanded()] = true
	assert_int(seen.size()).override_failure_message("counted in steps, not at once").is_greater(3)
	assert_int(_chips.unlanded()).is_equal(0)


func test_the_tag_counts_what_landed_then_fades() -> void:
	var tag := _label.get_node("CreditTag") as Label
	assert_bool(tag.visible).is_false()
	_chips.launch(120, Vector2(900, 200))
	for i in 200:
		_chips.advance(1.0 / 60.0)
		if _chips.unlanded() == 0:
			break
	assert_bool(tag.visible).is_true()
	assert_str(tag.text).is_equal("+120")
	_fly_all()
	assert_bool(tag.visible).override_failure_message("faded once it's all in").is_false()


func test_a_gain_mid_flight_joins_the_run() -> void:
	_chips.launch(25, Vector2(900, 200))
	_chips.advance(0.2)
	_chips.launch(120, Vector2(600, 300))
	assert_int(_chips.unlanded()).is_equal(145)
	_fly_all()
	assert_int(_chips.unlanded()).is_equal(0)
	assert_str((_label.get_node("CreditTag") as Label).text).is_equal("+145")


func test_a_hidden_readout_takes_the_gain_at_once() -> void:
	_label.visible = false
	_chips.launch(120, Vector2(900, 200))
	assert_int(_chips.unlanded()).is_equal(0)


func test_the_readout_flares_at_the_end_and_cools() -> void:
	_chips.launch(25, Vector2(900, 200))
	var brightest := 1.0
	for i in 200:
		_chips.advance(1.0 / 60.0)
		brightest = maxf(brightest, _label.self_modulate.r)
	assert_float(brightest).is_greater(1.3)
	assert_float(_label.self_modulate.r).is_equal_approx(1.0, 0.001)


func test_a_gain_reaches_the_hud_through_the_event_bus() -> void:
	var hud := auto_free(load("res://ui/HUD.tscn").instantiate()) as Control
	var gs := auto_free(GameState.new()) as GameState
	gs.set_process(false)
	add_child(gs)
	add_child(hud)
	await await_idle_frame()
	gs.stores = 340
	hud.boot_log.queue_free()
	hud.boot_log = null
	hud._process(0.0)
	gs.stores += 120
	EventBus.credits_gained.emit(120, Vector2(900, 200))
	hud._update_labels()
	assert_str(hud.stores_label.text).override_failure_message("held while in the air").is_equal("340 CR")
	for i in 200:
		hud.credit_chips.advance(1.0 / 60.0)
	hud._update_labels()
	assert_str(hud.stores_label.text).is_equal("460 CR")
