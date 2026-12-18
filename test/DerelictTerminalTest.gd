extends GdUnitTestSuite


const LAYOUT := [
	"#########",
	"#B.S....p",
	"#########",
]

var _gs: GameState
var _requested: Array = []

func before_test() -> void:
	_gs = auto_free(GameState.new())
	add_child(_gs)
	_requested.clear()
	EventBus.radio_message_requested.connect(_on_requested)

func after_test() -> void:
	EventBus.radio_message_requested.disconnect(_on_requested)

func _on_requested(conv: RadioConversation) -> void:
	_requested.append(conv)

func _terminal() -> DerelictTerminal:
	var t: DerelictTerminal = auto_free(DerelictTerminal.new())
	add_child(t)
	return t

func _until(done: Callable, frames := 600) -> void:
	for i in frames:
		if done.call():
			return
		await get_tree().process_frame


func test_reading_the_nav_log_marks_the_computer_once() -> void:
	var t := _terminal()
	t.computer_key = BigDerelict.FIRST
	assert_bool(t.read_nav_log()).is_true()
	assert_bool(_gs.progress.holds(Progress.READ_COMPUTERS, BigDerelict.FIRST)).is_true()
	assert_bool(t.read_nav_log()).is_false()
	assert_int(_gs.progress.count(Progress.READ_COMPUTERS)).is_equal(1)


func test_reading_it_puts_unit7_on_the_radio_once() -> void:
	var t := _terminal()
	t.computer_key = BigDerelict.FIRST
	t.read_nav_log()
	t.read_nav_log()
	assert_int(_requested.size()).is_equal(1)
	var conv: RadioConversation = _requested[0]
	assert_str(String(conv.id)).is_equal(String(DerelictTerminal.MSG_NAV_LOG.id))
	assert_bool(conv.once).override_failure_message("plays once a save").is_true()
	assert_int(conv.lines.size()).is_between(2, 3)


func test_unit7_names_the_hauler_and_where_she_went() -> void:
	var t := _terminal()
	t.computer_key = BigDerelict.FIRST
	t.read_nav_log()
	var conv: RadioConversation = _requested[0]
	var said := ""
	for line in conv.lines:
		said += line.display_text(conv.vars) + " "
	assert_str(said).contains(DerelictTerminal.HAULER_NAME)
	assert_str(said).contains(DerelictTerminal.HAULER_PLANET)
	assert_str(said).not_contains("Cargo Bay")
	assert_str(said).not_contains("{")


func test_the_logs_carry_the_names() -> void:
	assert_str("\n".join(DerelictTerminal.boot_lines())).contains("MV " + DerelictTerminal.SHIP_NAME)
	assert_str("\n".join(DerelictTerminal.crew_log_lines())).contains("HAULER " + DerelictTerminal.HAULER_NAME)
	assert_int(DerelictTerminal.crew_log_lines().size()).is_equal(5)
	assert_str("\n".join(DerelictTerminal.nav_log_lines())).contains("POSITION SENT TO YOUR SHIP")
	assert_str("\n".join(DerelictTerminal.crew_log_lines())).contains("STORES POD")
	assert_str("\n".join(DerelictTerminal.nav_log_lines())).contains("STORES POD 3")


func test_no_key_marks_nothing() -> void:
	var t := _terminal()
	assert_bool(t.read_nav_log()).is_false()
	assert_int(_gs.progress.count(Progress.READ_COMPUTERS)).is_equal(0)
	assert_array(_requested).is_empty()


func test_the_menu_reads_the_nav_log_and_a_second_visit_says_nothing() -> void:
	var t := _terminal()
	t.open(BigDerelict.FIRST)
	assert_bool(t.visible).is_true()
	assert_int(t.phase()).is_equal(DerelictTerminal.Phase.BOOT)
	t.finish()
	await _until(func() -> bool: return t.phase() == DerelictTerminal.Phase.MENU)
	assert_int(t.phase()).is_equal(DerelictTerminal.Phase.MENU)

	t.choose("CREW CABIN")
	t.finish()
	await _until(func() -> bool: return not t.is_running())
	assert_str(t.shown_text()).contains(DerelictTerminal.HAULER_NAME)
	assert_bool(_gs.progress.holds(Progress.READ_COMPUTERS, BigDerelict.FIRST)) \
		.override_failure_message("the crew log doesn't send the position").is_false()

	t.call("_show_menu")
	t.choose("NAV LOG")
	t.finish()
	await _until(func() -> bool: return not t.is_running())
	await get_tree().process_frame
	assert_bool(_gs.progress.holds(Progress.READ_COMPUTERS, BigDerelict.FIRST)).is_true()
	assert_int(_requested.size()).is_equal(1)

	t.close()
	assert_bool(t.visible).is_false()
	t.open(BigDerelict.FIRST)
	assert_int(t.phase()).override_failure_message("read, it comes straight up on its menu") \
		.is_equal(DerelictTerminal.Phase.MENU)
	t.choose("NAV LOG")
	t.finish()
	await _until(func() -> bool: return not t.is_running())
	await get_tree().process_frame
	assert_int(_requested.size()).override_failure_message("UNIT-7 says it once").is_equal(1)
	t.close()
	# Cleared pages are only freed at the end of the frame.
	await get_tree().process_frame
	await get_tree().process_frame


func test_the_port_links_only_a_ship_stopped_by_it() -> void:
	var t := _terminal()
	var i: Interior = auto_free(Interior.new())
	i.layout = PackedStringArray(LAYOUT)
	i.derelict_key = "test_derelict"
	add_child(i)
	var ship: RigidBody2D = auto_free(RigidBody2D.new())
	ship.gravity_scale = 0.0
	add_child(ship)
	assert_bool(i.at_port()).override_failure_message("no ship aboard").is_false()
	i.ship = ship
	ship.global_position = i.to_global(i.spawn_position())
	assert_bool(i.at_port()).is_false()
	ship.global_position = i.to_global(i.port_position() + Vector2(-Interior.PORT_REACH + 4.0, 0))
	assert_bool(i.at_port()).is_true()
	ship.linear_velocity = Vector2(Interior.STILL * 2.0, 0)
	assert_bool(i.at_port()).override_failure_message("not while still moving").is_false()
	ship.linear_velocity = Vector2.ZERO
	assert_bool(i.can_open_terminal()).is_true()
	assert_bool(i.open_terminal()).is_true()
	assert_bool(t.visible).is_true()
	assert_str(t.computer_key).override_failure_message("no derelict about: its own key").is_equal("test_derelict")
	assert_bool(i.can_open_terminal()).override_failure_message("already open").is_false()
	assert_bool(FlyingState.ui_blocks_input(get_tree())).override_failure_message("the ship is held").is_true()
	t.close()
	assert_bool(FlyingState.ui_blocks_input(get_tree())).is_false()


func test_linking_seats_the_nose_in_the_port_then_opens_the_screen() -> void:
	var t := _terminal()
	var i: Interior = auto_free(Interior.new())
	i.layout = PackedStringArray(LAYOUT)
	add_child(i)
	var ship: RigidBody2D = auto_free(RigidBody2D.new())
	ship.gravity_scale = 0.0
	add_child(ship)
	i.ship = ship
	ship.global_position = i.to_global(i.port_position() + Vector2(-50, 12))
	i.link()
	assert_bool(i.is_linking()).is_true()
	assert_bool(t.visible).override_failure_message("not before it seats").is_false()
	for k in 60:
		i._physics_process(1.0 / 60.0)
	assert_bool(i.is_linking()).is_false()
	assert_bool(t.visible).is_true()
	assert_vector(ship.global_position).is_equal_approx(i.port.seat().origin, Vector2(0.1, 0.1))
	assert_vector(ship.global_transform.x).is_equal_approx(Vector2.RIGHT, Vector2(0.01, 0.01))
	t.close()


func test_the_plan_follows_the_row_and_the_hint_names_what_it_does() -> void:
	var t := _terminal()
	t.open(BigDerelict.FIRST)
	t.finish()
	await _until(func() -> bool: return t.phase() == DerelictTerminal.Phase.MENU)
	assert_int(t._plan.picked).is_equal(0)
	assert_str(t._frame.hint()).contains("UNLOCK")
	t._menu.handle(&"menu_down")
	assert_int(t._plan.picked).is_equal(1)
	assert_str(t._frame.hint()).not_contains("UNLOCK")
	t._menu.handle(&"menu_down")
	t._menu.handle(&"menu_down")
	assert_int(t._plan.picked).is_equal(TallowPlan.CABIN)
	assert_str(t._frame.hint()).contains("READ")
	t.choose("HOLD 1")
	assert_bool(t._plan.door_open).is_true()
	t.close()
	await get_tree().process_frame
