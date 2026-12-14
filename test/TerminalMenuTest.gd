extends GdUnitTestSuite

## A terminal's list (TerminalMenu): the cursor round the rows, passing over or resting on one
## that can't be taken, a held ENTER, what is refused out loud, ESC left to the owner, the rows
## made again, and what each terminal has set differently. Also the keys a log takes while it
## types (TerminalLog.handle).

var _menu: TerminalMenu
var _taken: Array[String] = []


func before_test() -> void:
	_taken.clear()
	TerminalLog.forget()
	_menu = auto_free(TerminalMenu.new()) as TerminalMenu
	add_child(_menu)


func after_test() -> void:
	TerminalLog.forget()
	await get_tree().process_frame  # the rows each move replaced go at the frame's end


func _row(label: String, enabled := true, more := {}) -> Dictionary:
	var row := {"label": label, "enabled": enabled, "action": func() -> void: _taken.append(label)}
	row.merge(more)
	return row


## Whether `what` made `id` sound. Headless plays nothing, so the sounds are empty ones for as
## long as it takes, known by the time each last played.
func _sounds(id: StringName, what: Callable) -> bool:
	var was_silent := Sfx._silent
	var was: Dictionary = Sfx._sounds
	Sfx._silent = false
	Sfx._sounds = {}
	for each: StringName in [&"ui_move", &"ui_select", &"ui_back", &"ui_deny"]:
		Sfx._sounds[each] = {stream = null, mod = {}}
	Sfx._last_played.clear()
	what.call()
	var heard: bool = Sfx._last_played.has(id)
	Sfx._last_played.clear()
	Sfx._sounds = was
	Sfx._silent = was_silent
	return heard


func _key(code: Key, echo := false) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	ev.echo = echo
	return ev


func _bar(row: Node) -> Color:
	return ((row as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat).bg_color


func test_the_cursor_goes_round_both_ways() -> void:
	_menu.show_items([_row("A"), _row("B"), _row("C")])
	assert_str(_menu.selected_label()).is_equal("A")
	_menu.handle(&"menu_up")
	assert_str(_menu.selected_label()).is_equal("C")
	_menu.handle(&"menu_down")
	assert_str(_menu.selected_label()).is_equal("A")
	_menu.handle(&"menu_down", true)  # a held arrow keeps moving
	assert_str(_menu.selected_label()).is_equal("B")


func test_it_passes_over_rows_that_cant_be_taken() -> void:
	_menu.show_items([_row("A", false), _row("B"), _row("C", false), _row("D")])
	assert_str(_menu.selected_label()).is_equal("B")
	_menu.handle(&"menu_down")
	assert_str(_menu.selected_label()).is_equal("D")
	_menu.handle(&"menu_down")
	assert_str(_menu.selected_label()).is_equal("B")
	_menu.choose("C")
	assert_str(_menu.selected_label()).is_equal("B")
	assert_array(_taken).is_empty()


func test_with_nothing_to_take_it_shows_no_cursor_and_takes_nothing() -> void:
	_menu.show_items([_row("A", false), _row("B", false)])
	_menu.handle(&"menu_down")
	assert_object(_bar(_menu.get_child(0))).is_equal(Color.TRANSPARENT)
	assert_bool(_sounds("ui_deny", _menu.handle.bind(&"menu_accept"))).is_false()
	assert_array(_taken).is_empty()


func test_it_can_rest_on_a_row_that_cant_be_taken_and_refuses_it() -> void:
	_menu.rests_on_disabled = true
	_menu.show_items([_row("POWER", false, {"short": 40}), _row("REST")])
	assert_str(_menu.selected_label()).is_equal("POWER")
	assert_int(_menu.selected_item()["short"]).is_equal(40)
	assert_object(_bar(_menu.get_child(0))).is_equal(Colors.TERM_BAR)
	assert_bool(_sounds("ui_deny", _menu.handle.bind(&"menu_accept"))).is_true()
	assert_bool(_sounds("ui_select", _menu.handle.bind(&"menu_accept"))).is_false()
	assert_array(_taken).is_empty()
	_menu.handle(&"menu_up")
	_menu.handle(&"menu_up")
	assert_str(_menu.selected_label()).is_equal("POWER")


func test_enter_takes_the_row_and_held_takes_nothing() -> void:
	_menu.show_items([_row("A"), _row("B")])
	assert_bool(_menu.handle(&"menu_accept", true)).override_failure_message("held, it is still the menu's").is_true()
	assert_array(_taken).is_empty()
	assert_bool(_sounds("ui_select", _menu.handle.bind(&"menu_accept"))).is_true()
	assert_array(_taken).contains_exactly(["A"])


func test_a_quiet_row_leaves_the_sound_to_what_it_does() -> void:
	_menu.show_items([_row("FIT", true, {"quiet": true})])
	assert_bool(_sounds("ui_select", _menu.handle.bind(&"menu_accept"))).is_false()
	assert_array(_taken).contains_exactly(["FIT"])


func test_back_is_the_owners() -> void:
	var asked := [0]
	_menu.back.connect(func() -> void: asked[0] += 1)
	_menu.show_items([_row("A")])
	assert_bool(_sounds("ui_back", _menu.handle.bind(&"menu_back"))).is_true()
	assert_int(asked[0]).is_equal(1)
	assert_array(_taken).is_empty()


func test_it_takes_only_a_menus_keys() -> void:
	_menu.show_items([_row("A"), _row("B")])
	var moves := [0]
	_menu.moved.connect(func() -> void: moves[0] += 1)
	for action: StringName in [&"", &"menu_left", &"menu_clear", &"pause"]:
		assert_bool(_menu.handle(action)).override_failure_message(action).is_false()
	assert_int(moves[0]).is_equal(0)
	assert_bool(_sounds("ui_move", _menu.handle.bind(&"menu_down"))).is_true()
	assert_int(moves[0]).is_equal(1)


func test_new_rows_keep_the_cursor_and_clear_takes_it_to_the_top() -> void:
	_menu.show_items([_row("A"), _row("B"), _row("C")])
	_menu.choose("C")
	_menu.show_items([_row("D"), _row("E")])
	assert_str(_menu.selected_label()).is_equal("E")
	_menu.show_items([_row("D"), _row("E", false), _row("F")])
	assert_str(_menu.selected_label()).override_failure_message("on to one that can be taken").is_equal("F")
	_menu.clear()
	assert_str(_menu.selected_label()).is_equal("")
	assert_int(_menu.get_child_count()).is_equal(0)
	assert_bool(_menu.handle(&"menu_down")).is_true()  # with no rows, nothing to move over
	_menu.handle(&"menu_accept")
	_menu.show_items([_row("A"), _row("B")])
	assert_str(_menu.selected_label()).is_equal("A")


## A row may throw its own menu away and put up another.
func test_taking_a_row_can_change_the_rows() -> void:
	_menu.show_items([{"label": "MORE", "action": func() -> void:
		_menu.clear()
		_menu.show_items([_row("X"), _row("Y")])}])
	_menu.handle(&"menu_accept")
	assert_str(_menu.selected_label()).is_equal("X")
	assert_array(_taken).is_empty()


func test_the_way_out_is_set_apart() -> void:
	_menu.show_items([_row("A"), _row("DEPART", true, {"separator_before": true}), _row("QUIT", true, {"gap_before": true})])
	assert_int(_menu.get_child_count()).is_equal(5)
	assert_float((_menu.get_child(1) as Control).custom_minimum_size.y).is_equal(TerminalMenu.APART_GAP)
	assert_int(_menu.get_child(1).get_child_count()).override_failure_message("a rule").is_equal(1)
	assert_float((_menu.get_child(3) as Control).custom_minimum_size.y).is_equal(TerminalMenu.APART_GAP)
	assert_int(_menu.get_child(3).get_child_count()).override_failure_message("no rule").is_equal(0)


func test_a_click_takes_a_row_only_where_it_may() -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	_menu.show_items([_row("A"), _row("B")])
	assert_int((_menu.get_child(1) as Control).mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
	_menu.clickable = true
	_menu.show_items([_row("A"), _row("B"), _row("C", false)])
	_menu.get_child(2).gui_input.emit(click)
	assert_array(_taken).is_empty()
	_menu.get_child(1).gui_input.emit(click)
	assert_array(_taken).contains_exactly(["B"])
	assert_str(_menu.selected_label()).is_equal("B")


# --- The terminals that have one ---------------------------------------------------------

## The launch key is the dock's on the core's console (LandedState closes it), so the menu
## leaves it; ENTER is the console's even held.
func test_the_core_console_leaves_the_action_key() -> void:
	var t := auto_free(CoreTerminal.new()) as CoreTerminal
	add_child(t)
	t.open(PackedStringArray(["FUEL TANK"]))
	var asked := [0]
	t.rest_requested.connect(func() -> void: asked[0] += 1)
	t._input(_key(KEY_SPACE))
	t._input(_key(KEY_ENTER, true))
	assert_int(asked[0]).is_equal(0)
	assert_bool(t._readout.is_typing()).is_true()
	t._input(_key(KEY_DOWN))
	assert_bool(t._readout.is_typing()).override_failure_message("a move finishes the readout").is_false()
	t._input(_key(KEY_UP))
	t._input(_key(KEY_ENTER))
	assert_int(asked[0]).is_equal(1)
	t._input(_key(KEY_ESCAPE))
	assert_bool(t.visible).is_false()


func test_the_derelicts_computer_takes_the_action_key() -> void:
	var t := auto_free(DerelictTerminal.new()) as DerelictTerminal
	add_child(t)
	t.open("k")
	t._input(_key(KEY_ESCAPE))  # finishes the boot log
	assert_int(t.phase()).is_equal(DerelictTerminal.Phase.MENU)
	var action := InputEventAction.new()
	action.action = &"action"
	action.pressed = true
	t._input(action)
	assert_int(t.phase()).is_equal(DerelictTerminal.Phase.PAGE)
	assert_bool(t.is_running()).is_true()
	t._input(_key(KEY_ESCAPE))
	t._input(_key(KEY_ENTER, true))
	assert_int(t.phase()).override_failure_message("held since the log").is_equal(DerelictTerminal.Phase.PAGE)
	t._input(action)
	assert_int(t.phase()).is_equal(DerelictTerminal.Phase.MENU)
	t.close()


func test_a_log_takes_every_menu_key_while_it_types() -> void:
	var log := auto_free(TerminalLog.new()) as TerminalLog
	add_child(log)
	log.type([{"text": "ONE"}, {"text": "TWO"}])
	assert_bool(log.handle(_key(KEY_F9))).is_false()
	assert_bool(log.handle(_key(KEY_DOWN))).is_true()
	assert_bool(log.handle(_key(KEY_ENTER, true))).is_true()
	assert_bool(log._hurry.held()).is_false()
	assert_bool(log.handle(_key(KEY_SPACE))).is_true()
	assert_bool(log._hurry.held()).is_true()
	assert_bool(log.is_typing()).is_true()
	assert_bool(log.handle(_key(KEY_ESCAPE))).is_true()
	assert_bool(log.is_typing()).is_false()
	assert_array(Array(log.lines())).contains_exactly(["ONE", "TWO"])
