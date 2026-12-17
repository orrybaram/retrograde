extends Control
class_name BootLog

const DEFAULT_SIZE := TerminalScreen.SMALL
const SIZE_LIMIT := Vector2i(8, 32)
const OUTLINE := 4
const LEFT_MARGIN := 16.0
const START_DELAY := 1.2
const FADE_TIME := 1.2
const SWEEP_NEAR := SonarPulse.END_RADIUS + 80.0
const LATERAL_BEAT := 2.4
const SEAT_TURN := &"DIAG_TURN"

const UNLOCKS := {
	BootChecklist.FLIGHT: [&"thrust", &"reverse_thrust", &"turn_left", &"turn_right"],
	BootChecklist.SONAR: [ControlLock.SWEEP],
	BootChecklist.MAGNET: [ControlLock.CLAMP],
	BootChecklist.LATERAL: [&"strafe_left", &"strafe_right"],
	BootChecklist.LET_GO: [ControlLock.RELEASE],
}
const BOOST_LOCK: Array[StringName] = [&"boost"]
const FLIGHT_CHECK_LOCK: Array[StringName] = [&"thrust", &"reverse_thrust", &"turn_left",
	&"turn_right", &"strafe_left", &"strafe_right", &"boost",
	ControlLock.SWEEP, ControlLock.CLAMP, ControlLock.RELEASE]
const FLIGHT_CHECK_REACH: Array[StringName] = [&"thrust", &"reverse_thrust", &"turn_left",
	&"turn_right", &"strafe_left", &"strafe_right", &"boost"]

var checklist: BootChecklist = null
var flight_check: FlightCheck = null
var _check_step := 0
var dashboard: Control = null
var _label: RichTextLabel
var _delay := 0.0
var _fade: Tween = null
var _carried := 0.0
var _logged_pass := false
var _owed := false
var _passed: Array[String] = []
var prologue := false
var _awaiting_crew := false
var _was_docked := false
var handed_over := false
var text_size := DEFAULT_SIZE:
	set(value):
		text_size = clampi(value, SIZE_LIMIT.x, SIZE_LIMIT.y)
		if _label:
			_apply_size()


func _ready() -> void:
	add_to_group("boot_log")
	add_to_group("screen_effects")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("default_color", Colors.TERM)
	_label.add_theme_color_override("font_outline_color", Colors.HUD_RIM)
	_label.add_theme_constant_override("outline_size", OUTLINE)
	add_child(_label)
	_apply_size()
	EventBus.sonar_pulsed.connect(func(_origin: Vector2) -> void: _use(BootChecklist.SWEEP))
	EventBus.freight_answered.connect(func() -> void:
		if checklist:
			checklist.contact())
	EventBus.section_seated.connect(func(_id: String) -> void: _use(BootChecklist.SEATED))
	visible = false


func prepare(prologue_run := false) -> void:
	_passed.clear()
	_check_step = 0
	_owed = true
	prologue = prologue_run
	handed_over = false
	arm()


func arm() -> void:
	if not _owed:
		return
	if prologue:
		ControlLock.lock(FLIGHT_CHECK_LOCK)
		return
	for section in UNLOCKS:
		if not section in _passed:
			ControlLock.lock(UNLOCKS[section])
	ControlLock.lock(BOOST_LOCK)


func begin() -> void:
	if not _owed:
		return
	if prologue:
		_awaiting_crew = true
		visible = false
		return
	_start()


func _start() -> void:
	checklist = BootChecklist.new()
	checklist.restore(_passed)
	_delay = START_DELAY
	_carried = 0.0
	_logged_pass = false
	_label.text = ""
	arm()
	if _fade:
		_fade.kill()
	modulate.a = 1.0
	visible = true


func _start_flight_check() -> void:
	_awaiting_crew = false
	_was_docked = _docked()
	flight_check = FlightCheck.new(_check_step)
	flight_check.start()
	_lock_flight_check()


func _tick_flight_check(dt: float) -> void:
	var docked := _docked()
	if _was_docked and _undocked():
		flight_check.use(BootChecklist.THRUST)
	_was_docked = docked
	if _undocked():
		_read_stick(get_tree().get_first_node_in_group("ship") as Ship, flight_check.use)
	if _reaching_locked():
		flight_check.reach()
	var log := get_tree().get_first_node_in_group(&"crew_log")
	flight_check.tick(dt, log != null and log.call("is_typing"))
	if flight_check.is_done():
		_log_pass()
		stop()
	else:
		_lock_flight_check()


func _reaching_locked() -> bool:
	for id in FLIGHT_CHECK_REACH:
		if Input.is_action_pressed(id) and not ControlLock.allows(id):
			return true
	return false


func _lock_flight_check() -> void:
	ControlLock.lock(FLIGHT_CHECK_LOCK)
	ControlLock.unlock(flight_check.open_controls())


func _crew_quiet() -> bool:
	if RobotRadio.crew_channel.is_active():
		return false
	var chatter := get_tree().get_first_node_in_group(&"crew_chatter")
	return chatter == null or (int(chatter.get("morning_owed")) < 0 and not chatter.get("towed_owed"))


func _log_pass() -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.write_log(ShipLog.DIAG, Loc.t(&"DIAG_MANUAL_DIAGNOSTIC"), Loc.t(&"DIAG_PASS"), ShipLog.INFO, false)


func stop() -> void:
	_awaiting_crew = false
	if checklist:
		_passed = checklist.cleared_sections()
		if checklist.is_complete():
			_hand_over()
	if flight_check:
		_check_step = flight_check.step
		if flight_check.is_done():
			_hand_over()
	checklist = null
	flight_check = null
	ControlLock.clear()
	if _fade:
		_fade.kill()
	visible = false


func _hand_over() -> void:
	_owed = false
	handed_over = true
	Save.save_diagnostic_owed(false)


func forget() -> void:
	stop()
	_owed = false
	prologue = false
	handed_over = false
	_check_step = 0
	_passed.clear()


func has_locks() -> bool:
	return ControlLock.any()


func clear_now() -> void:
	stop()


func is_owed() -> bool:
	return _owed


func is_running() -> bool:
	return checklist != null or flight_check != null

func holds_corner() -> bool:
	return _owed or is_running()


func seek_target() -> Freight:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null:
		return null
	var nearest: Freight = null
	var best := INF
	for node in get_tree().get_nodes_in_group("freight"):
		var f := node as Freight
		if f == null or f.section == "" or not f.is_loose() or f.is_buried():
			continue
		var d := ship.global_position.distance_squared_to(f.global_position)
		if d < best:
			best = d
			nearest = f
	return nearest


func text() -> String:
	return checklist.plain() if checklist else ""


func _use(mark: StringName) -> void:
	if checklist:
		checklist.use(mark)


func _process(dt: float) -> void:
	if _awaiting_crew and _crew_quiet():
		_start_flight_check()
	if flight_check:
		_tick_flight_check(dt)
	if checklist == null:
		return
	_place()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship:
		_read_ship(ship)
	if _delay > 0.0:
		_delay -= dt
		if _delay > 0.0:
			return
		checklist.open(BootChecklist.FLIGHT)
	if ship:
		_open_sections(ship, dt)
	var typed_was := checklist.typed_chars
	var stamped_was := checklist.stamped()
	checklist.tick(dt)
	if checklist.typed_chars > typed_was:
		Sfx.play("type")
	if checklist.stamped() > stamped_was:
		Sfx.play("ok_stamp")
	for section in UNLOCKS:
		if checklist.is_live(section):
			ControlLock.unlock(UNLOCKS[section])
	if checklist.is_complete():
		ControlLock.clear()
		if not _logged_pass:
			_logged_pass = true
			_log_pass()
	_label.text = checklist.render()
	if checklist.is_finished() and (_fade == null or not _fade.is_valid()):
		_fade = create_tween()
		_fade.tween_property(self, "modulate:a", 0.0, FADE_TIME)
		_fade.tween_callback(stop)


func _apply_size() -> void:
	_label.add_theme_font_size_override("normal_font_size", text_size)
	if checklist:
		_label.text = checklist.render()
	var font := _label.get_theme_font("normal_font")
	if font:
		var width := BootChecklist.LABEL_COL + BootChecklist.KEY_COL + Loc.t(BootChecklist.STAMP_OK).length() + 1
		_label.custom_minimum_size.x = font.get_string_size("0".repeat(width), HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
	_label.reset_size()


func _place() -> void:
	var box := _label.get_combined_minimum_size()
	var bottom := get_parent_area_size().y + (dashboard.offset_bottom if dashboard else 0.0)
	position = Vector2(LEFT_MARGIN, bottom - box.y)


func _read_stick(ship: Ship, use: Callable) -> void:
	if ship.want_thrust:
		use.call(BootChecklist.THRUST)
	if ship.want_reverse_thrust:
		use.call(BootChecklist.REVERSE)
	if ship.want_turn_left:
		use.call(BootChecklist.TURN_LEFT)
	if ship.want_turn_right:
		use.call(BootChecklist.TURN_RIGHT)
	if ship.want_strafe_left:
		use.call(BootChecklist.STRAFE_LEFT)
	if ship.want_strafe_right:
		use.call(BootChecklist.STRAFE_RIGHT)


func _read_ship(ship: Ship) -> void:
	_read_stick(ship, checklist.use)
	if ship.is_carrying():
		checklist.use(BootChecklist.CLAMP)
	elif checklist.is_used(BootChecklist.CLAMP):
		checklist.use(BootChecklist.RELEASE)
	var state := ship.state_machine.current_state if ship.state_machine else null
	if state is CarryingState:
		checklist.hold_progress = state.release_progress()
	elif checklist.is_open(BootChecklist.SONAR) and not checklist.is_done("sweep"):
		checklist.hold_progress = ship.sonar.charge_progress() if ship.sonar else 0.0
	elif state is FlyingState:
		checklist.hold_progress = state.magnet_progress()
	else:
		checklist.hold_progress = 0.0


func _open_sections(ship: Ship, dt: float) -> void:
	if checklist.is_cleared(BootChecklist.FLIGHT):
		_bring_nav_online()
	if _after(BootChecklist.SONAR):
		for node in get_tree().get_nodes_in_group("freight"):
			var f := node as Freight
			if f and f.is_loose() and not f.is_buried() \
					and ship.global_position.distance_to(f.lug_global()) < SWEEP_NEAR:
				checklist.open(BootChecklist.SONAR)
				break
	if _after(BootChecklist.MAGNET):
		checklist.open(BootChecklist.MAGNET)
	_show_lug_range(ship)
	_show_seat_range(ship)
	if not ship.is_carrying():
		_carried = 0.0
	else:
		_carried += dt
		if _after(BootChecklist.LATERAL) and _carried >= LATERAL_BEAT:
			checklist.open(BootChecklist.LATERAL)
	if _after(BootChecklist.LET_GO):
		checklist.open(BootChecklist.LET_GO)


func _after(section: String) -> bool:
	var i := BootChecklist.ORDER.find(section)
	return i == 0 or (i > 0 and checklist.is_cleared(BootChecklist.ORDER[i - 1]))


func _bring_nav_online() -> void:
	if checklist.is_nav_online():
		return
	checklist.nav_online()
	var target := seek_target()
	if target and NavSystem.get_target() == null:
		NavSystem.track(target.tracking_target())


func _show_lug_range(ship: Ship) -> void:
	if not checklist.is_open(BootChecklist.MAGNET) or checklist.is_cleared(BootChecklist.MAGNET):
		return
	if ship.is_carrying():
		_show_range(BootChecklist.MAGNET, 0.0, true)
		return
	var nose := ship.to_global(Ship.NOSE)
	var best := INF
	for node in get_tree().get_nodes_in_group("freight"):
		var f := node as Freight
		if f and f.is_loose():
			best = minf(best, nose.distance_to(f.lug_global()))
	_show_range(BootChecklist.MAGNET, best, best <= Freight.MAGNET_RANGE)


func _show_seat_range(ship: Ship) -> void:
	if not checklist.is_open(BootChecklist.LET_GO) or checklist.is_cleared(BootChecklist.LET_GO):
		return
	var f := ship.freight if ship.is_carrying() else null
	var mount := Mount.for_section(get_tree(), f.section) if f and f.section != "" else null
	if mount == null or mount.seated:
		_show_range(BootChecklist.LET_GO, INF, false)
		return
	if mount.fits(f):
		_show_range(BootChecklist.LET_GO, 0.0, true)
		return
	var best := INF
	for seat in mount.seats():
		best = minf(best, seat.origin.distance_to(f.global_position))
	if best <= Mount.SEAT_RANGE:
		checklist.set_range(BootChecklist.LET_GO, Loc.t(SEAT_TURN), Colors.TERM)
	else:
		_show_range(BootChecklist.LET_GO, best, false)


func _show_range(section: String, distance: float, in_range: bool) -> void:
	if in_range:
		checklist.set_range(section, Loc.t(BootChecklist.IN_RANGE), Colors.SUCCESS)
	elif is_inf(distance):
		checklist.set_range(section, BootChecklist.RANGE_UNKNOWN, Colors.TERM_DIM)
	else:
		checklist.set_range(section, TrackingSolution.format_distance(distance).to_upper(), Colors.TERM_HIGH)


func _undocked() -> bool:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or ship.state_machine == null:
		return false
	return ship.state_machine.current_state is FlyingState


func _docked() -> bool:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or ship.state_machine == null:
		return false
	return ship.state_machine.current_state is LandedState
