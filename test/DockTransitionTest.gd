extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## Coming aboard and what MOSS says before his stock: the menu waits for the glide in and the
## clamps, the view turns into the terminal and a trace of it stays (AmberView), leaving gives it
## back, and MOSS's last line gets a beat before his stock opens beside the talk.

var _dialogue: SpacePortDialogue
var _view: AmberView
var _glow: UIGlow
var _gs: GameState
var _was_active: bool


func before_test() -> void:
	_was_active = Playtest.active
	Playtest.active = true
	TraderPage.forget()
	_gs = GameState.new()
	_gs.set_process(false)
	add_child(_gs)
	_gs.progress.set_stage(Progress.Stage.ORDINARY)
	_view = load("res://scenes/AmberView.tscn").instantiate() as AmberView
	add_child(_view)
	_glow = UIGlow.new()
	var ui := Control.new()
	ui.name = "UI"
	_glow.add_child(ui)
	add_child(_glow)
	_dialogue = load("res://ui/SpacePortDialogue.tscn").instantiate() as SpacePortDialogue
	ui.add_child(_dialogue)
	await get_tree().process_frame


func after_test() -> void:
	_glow.free()
	_view.free()
	_gs.free()
	Playtest.active = _was_active
	await get_tree().process_frame


func _press(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	_dialogue._input(ev)


func _until(what: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if what.call():
			return true
		await get_tree().process_frame
	return what.call()


func test_the_view_turns_into_the_terminal_and_a_trace_of_it_stays() -> void:
	_dialogue.open_at_trader()
	assert_bool(_dialogue.is_opening()).is_true()
	assert_str(_dialogue.trader_page().hint()).override_failure_message("no keys till it types").is_empty()
	await get_tree().create_timer(0.3).timeout
	assert_float(_view.turned()).is_between(0.01, 0.99)
	assert_float(_glow.tube()).is_equal_approx(_view.turned(), 0.001)
	assert_array(_dialogue.trader_page().talk().transcript()).override_failure_message("nothing said yet").is_empty()
	assert_bool(await _until(func() -> bool: return not _dialogue.is_opening(), 2.0)).is_true()
	assert_float(_view.turned()).is_equal(1.0)
	assert_bool(await _until(func() -> bool: return not _dialogue._turn.is_valid(), 4.0)).is_true()
	assert_bool(_view.visible).is_true()
	assert_float(_view._material.get_shader_parameter("light")).is_equal_approx(SpacePortDialogue.VIEW_LEFT, 0.001)
	assert_array(_dialogue.trader_page().talk().transcript()).is_not_empty()


func test_leaving_gives_the_view_back() -> void:
	var closed := [0]
	_dialogue.dialogue_closed.connect(func() -> void: closed[0] += 1)
	_dialogue.open_at_trader()
	await _until(func() -> bool: return not _dialogue.is_opening(), 2.0)
	_dialogue.close_dialogue()
	_dialogue.close_dialogue()  # undocking while it goes: closed once
	assert_int(closed[0]).is_equal(1)
	assert_bool(_dialogue.is_open()).override_failure_message("the keys are the ship's again").is_false()
	assert_bool(_dialogue.visible).override_failure_message("still going").is_true()
	assert_bool(await _until(func() -> bool: return not _dialogue.visible, 2.0)).is_true()
	assert_bool(_view.visible).is_false()
	assert_float(_glow.tube()).is_equal(0.0)


## Opened again before it has gone: it comes back up from where it was, and stays.
func test_opened_again_while_it_goes() -> void:
	_dialogue.open_at_trader()
	await _until(func() -> bool: return not _dialogue.is_opening(), 2.0)
	_dialogue.close_dialogue()
	await get_tree().create_timer(0.4).timeout
	_dialogue.open_at_trader()
	await get_tree().create_timer(1.3).timeout
	assert_bool(_dialogue.is_open()).is_true()
	assert_bool(_dialogue.is_opening()).is_false()
	assert_float(_view.turned()).is_equal(1.0)


func test_enter_hurries_it_up() -> void:
	_dialogue.open_at_trader()
	_press(&"menu_accept")
	assert_bool(await _until(func() -> bool: return not _dialogue.is_opening(), 0.5)).is_true()


## A tap that finishes his lines holds a beat; the stock comes right after, or on a press.
func test_his_last_lines_stay_to_be_read() -> void:
	_dialogue.open_at_trader()
	var page := _dialogue.trader_page()
	var talk := page.talk()
	talk.held = false
	talk.skip()
	page._on_chosen(0)
	talk._finish_page()  # the tap
	assert_bool(talk.is_reading()).is_true()
	assert_int(page.mode).is_equal(TraderPage.Mode.TALK)
	assert_str(talk.last_said("MOSS")).is_equal(Said.t(MossTalk.STOCK_OPEN[1][1]))
	await get_tree().create_timer(TalkLog.READ_BEAT * 0.5).timeout
	assert_int(page.mode).override_failure_message("holding a beat").is_equal(TraderPage.Mode.TALK)
	assert_bool(await _until(func() -> bool: return page.mode == TraderPage.Mode.STOCK, 1.0)).is_true()
	assert_bool(talk.busy()).is_false()


func test_a_press_opens_the_stock_before_the_time_is_up() -> void:
	_dialogue.open_at_trader()
	await _until(func() -> bool: return not _dialogue.is_opening(), 2.0)
	var page := _dialogue.trader_page()
	page.talk().skip()
	page._on_chosen(0)
	page.talk()._finish_page()
	_press(&"menu_accept")
	assert_int(page.mode).is_equal(TraderPage.Mode.STOCK)


## Nothing is said till the stock has gone from beside the talk.
func test_the_talk_waits_for_the_stock_to_go() -> void:
	_dialogue.open_at_trader()
	await _until(func() -> bool: return not _dialogue.is_opening(), 2.0)
	var page := _dialogue.trader_page()
	page.talk().skip()
	page._on_chosen(0)
	page.talk().skip()
	assert_bool(page.stock().visible).is_true()
	_press(&"menu_back")
	assert_bool(page.talk().held).is_true()
	assert_bool(await _until(func() -> bool: return not page.stock().visible, 1.0)).is_true()
	assert_bool(page.talk().held).is_false()
	assert_bool(await _until(func() -> bool: return not page.talk().busy(), 4.0)).is_true()


## The menu comes up only once the ship has slid in, the clamps have seated and a beat has gone,
## and the thrust held on the way in doesn't lift off again.
func test_the_menu_waits_for_the_clamps() -> void:
	_gs.make_station_intact()
	var station := load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	add_child(station)
	var ship := load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	add_child(ship)
	var port := station.get_node("PilotPad/SpacePort") as SpacePort
	ship.global_position = port.get_dock_position() + Vector2(0, 30).rotated(station.global_rotation)
	Input.action_press(&"thrust")
	ship.dock_at(port)
	await get_tree().process_frame
	await get_tree().process_frame
	var state := ship.state_machine.states["LandedState"] as LandedState
	state._dialogue = _dialogue  # in the game it is found in the scene
	assert_bool(state._arriving).is_true()
	assert_bool(_dialogue.visible).is_false()
	var early := await _until(func() -> bool: return state._clamp_pending and _dialogue.visible, 0.3)
	assert_bool(early).is_false()
	assert_bool(await _until(func() -> bool: return _dialogue.visible, 2.0)).is_true()
	Input.action_release(&"thrust")
	assert_bool(state._clamp_pending).is_false()
	assert_bool(state._arriving).is_false()
	assert_object(ship.docked_port()).is_same(port)
	ship.free()
	station.free()
