extends Control
class_name BootLog

## The ship's manual diagnostic on the HUD: a `BootChecklist` typed out in
## bare terminal text in the dashboard's bottom-left corner, growing upward. It stands in for
## the dashboard while the game owes it (holds_corner): the HUD keeps the dashboard dark
## until the log is done, and powers its pieces back on once the pilot has the controls. It
## runs once, on a new game, from a beat after control is handed over until every row is
## OK - then DIAGNOSTIC COMPLETE holds, and it fades for good. Only whether it is still owed
## is saved: a continue from a game quit mid-diagnostic runs it again from the top.
##
## While it runs the ship's controls are locked (ControlLock) and come back a section at a
## time, as each section's heading types: FLIGHT's stick, SONAR's Sweep, MAGNET's clamp,
## LATERAL's strafe, MOUNT's let-go. The boost (BOOST_LOCK) stays locked until it completes.
## A new game locks from its first frame (prepare); a ship lost mid-diagnostic relaunches locked where it left
## off, its passes on file (arm, begin). Anything else that stops the log clears every lock.
##
## In the prologue (prepare(true)) nothing types here: Dalla talks the pilot through the
## flight controls on the crew channel instead (FlightCheck). The whole stick
## (FLIGHT_CHECK_LOCK) is locked from the first frame, the ship sitting on its berth, until
## the morning's talk is done; then she asks for each control in turn and hands it back. The
## first is the thrust, and the thrust that counts is the one that takes the ship off the
## berth. The rest, boost and the action key included, come back when she passes the ship. The dashboard is dark from the first frame, as in the full run, and powers up
## once she passes it. One thing at a time: until then the rest of the crew keep quiet and
## Dalla keeps her berth (CrewShip.diagnostic_owed).
##
## Everything it knows it reads, never asks for: the ship's stick flags for the flight
## rows, the Sweep and the seating off the EventBus, the magnet and the release holds off
## the ship's state, and where Freight and Mounts are, and how long a load has been carried,
## for when to open the later sections.

const TEXT_SIZE := 11
## The log's own size, bigger than the corner's other text; the dev panel tunes `text_size`.
const DEFAULT_SIZE := 16
const SIZE_LIMIT := Vector2i(8, 32)
const OUTLINE := 4
## Its inset from the screen's left edge; its bottom edge is the dashboard's.
const LEFT_MARGIN := 16.0
## A beat of flight before the first line types, so it reads as the ship waking up.
const START_DELAY := 1.2
const FADE_TIME := 1.2
## A loose piece's Lug this close to the ship opens SONAR: just past a tapped Sweep's reach,
## so the row has typed by the time a ring would get there.
const SWEEP_NEAR := SonarPulse.END_RADIUS + 80.0
## Seconds carrying before LATERAL opens: a beat after the pickup, once MAGNET has cleared.
const LATERAL_BEAT := 2.4
## MOUNT's SEAT field with the Section close enough but turned wrong.
const SEAT_TURN := "TURN"

## What each section gives back.
const UNLOCKS := {
	BootChecklist.FLIGHT: [&"thrust", &"reverse_thrust", &"turn_left", &"turn_right"],
	BootChecklist.SONAR: [ControlLock.SWEEP],
	BootChecklist.MAGNET: [ControlLock.CLAMP],
	BootChecklist.LATERAL: [&"strafe_left", &"strafe_right"],
	BootChecklist.LET_GO: [ControlLock.RELEASE],
}
## Held through the whole diagnostic: no section hands it back, only completing does.
const BOOST_LOCK: Array[StringName] = [&"boost"]
## Held through the prologue's flight check, less what Dalla has asked for so far
## (FlightCheck.open_controls).
const FLIGHT_CHECK_LOCK: Array[StringName] = [&"thrust", &"reverse_thrust", &"turn_left",
	&"turn_right", &"strafe_left", &"strafe_right", &"boost",
	ControlLock.SWEEP, ControlLock.CLAMP, ControlLock.RELEASE]
## The locked controls whose press gets a word from Dalla (FlightCheck.reach): the stick and
## the boost. The action key is left out: one key carries several uses (ControlLock).
const FLIGHT_CHECK_REACH: Array[StringName] = [&"thrust", &"reverse_thrust", &"turn_left",
	&"turn_right", &"strafe_left", &"strafe_right", &"boost"]

var checklist: BootChecklist = null
## The prologue's run, and the step a ship lost during it picks up from.
var flight_check: FlightCheck = null
var _check_step := 0
## The dashboard it stands in for: its bottom edge is where the log sits.
var dashboard: Control = null
var _label: RichTextLabel
var _delay := 0.0
var _fade: Tween = null
var _carried := 0.0
## This run's PASS has gone in the ship's log.
var _logged_pass := false
## This game still owes the diagnostic (a new game, until it completes), and the sections
## it has passed so far, which survive the ship being lost.
var _owed := false
var _passed: Array[String] = []
## This game's run is the prologue's short one (prepare).
var prologue := false
## begin() came in the prologue: Dalla's check starts once the crew have said their piece
## (_process).
var _awaiting_crew := false
## The ship sat on its berth last frame, so leaving it now is the check's thrust.
var _was_docked := false
## The last diagnostic ran to PASS, so the pilot was handed the controls (HUD powers the
## dashboard up for this, and simply shows it for anything else that ends the log).
var handed_over := false
## Font size of the log; its small aside scales with it.
var text_size := DEFAULT_SIZE:
	set(value):
		text_size = clampi(value, SIZE_LIMIT.x, SIZE_LIMIT.y)
		if _label:
			_apply_size()


func _ready() -> void:
	add_to_group("boot_log")
	# Main.clear_screen_effects: a new game, a load or a quit to the menu clears it
	add_to_group("screen_effects")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("default_color", Colors.PRIMARY)
	_label.add_theme_color_override("font_outline_color", Colors.SPACE_BG)
	_label.add_theme_constant_override("outline_size", OUTLINE)
	add_child(_label)
	_apply_size()
	EventBus.sonar_pulsed.connect(func(_origin: Vector2) -> void: _use(BootChecklist.SWEEP))
	EventBus.freight_answered.connect(func() -> void:
		if checklist:
			checklist.contact())
	EventBus.section_seated.connect(func(_id: String) -> void: _use(BootChecklist.SEATED))
	visible = false


## A new game owes a diagnostic from its first frame: nothing passed yet, and every
## control locked through the wake, before the log starts typing (begin). `prologue_run`
## makes it the prologue's short run, which locks the whole stick until Dalla asks for it.
func prepare(prologue_run := false) -> void:
	_passed.clear()
	_check_step = 0
	_owed = true
	prologue = prologue_run
	handed_over = false
	arm()


## Lock every control a section still owed would hand back, and the boost. A relaunch arms again from its
## first frame, so a clone lost mid-diagnostic comes up locked where it left off.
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


## Start the log, if the game still owes one: the sections already passed (by a clone lost
## since) come up passed and unlocked, and the rest run again from their triggers.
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
	checklist.small_size = _small_size()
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
		flight_check.use(BootChecklist.THRUST)  # off the berth: that was the thrust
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


## The pilot is holding a flight control or the boost that the check still has locked.
func _reaching_locked() -> bool:
	for id in FLIGHT_CHECK_REACH:
		if Input.is_action_pressed(id) and not ControlLock.allows(id):
			return true
	return false


## Everything locked but the controls Dalla has asked for so far.
func _lock_flight_check() -> void:
	ControlLock.lock(FLIGHT_CHECK_LOCK)
	ControlLock.unlock(flight_check.open_controls())


## Nobody is talking and no morning or tow ribbing is still to be said.
func _crew_quiet() -> bool:
	if RobotRadio.crew_channel.is_active():
		return false
	var chatter := get_tree().get_first_node_in_group(&"crew_chatter")
	return chatter == null or (int(chatter.get("morning_owed")) < 0 and not chatter.get("towed_owed"))


func _log_pass() -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.write_log(ShipLog.DIAG, "MANUAL DIAGNOSTIC", "PASS", ShipLog.INFO, false)


## Gone for now - the ship was lost, or a scenario skipped the opening - with every lock
## off. What had passed is kept for a relaunch; a finished diagnostic is owed no more.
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


## Not this game's any more: a load, or a scenario past the opening. A relaunch after
## this brings nothing back.
func forget() -> void:
	stop()
	_owed = false
	prologue = false
	handed_over = false
	_check_step = 0
	_passed.clear()


## Whether anything is still locked (ControlLock), for scenarios.
func has_locks() -> bool:
	return ControlLock.any()


func clear_now() -> void:
	stop()


## This game hasn't passed the diagnostic yet (Save keeps it).
func is_owed() -> bool:
	return _owed


func is_running() -> bool:
	return checklist != null or flight_check != null

## Whether the log has the dashboard's corner: from a new game's first frame until it fades
## for good, through a relaunch mid-diagnostic.
func holds_corner() -> bool:
	return _owed or is_running()


## The piece of SRV-7 the pilot should fly to once PROPULSION clears: the loose, unburied
## Section nearest the ship, or null. Navigation tracks it then (_bring_nav_online), so the
## tracking indicator points to it until it is clamped and the Mount takes over.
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


## What the log reads right now, as plain text.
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


func _small_size() -> int:
	return maxi(1, roundi(text_size * float(BootChecklist.SMALL_SIZE) / TEXT_SIZE))


func _apply_size() -> void:
	_label.add_theme_font_size_override("normal_font_size", text_size)
	if checklist:
		checklist.small_size = _small_size()
		_label.text = checklist.render()
	var font := _label.get_theme_font("normal_font")
	if font:
		var width := BootChecklist.LABEL_COL + BootChecklist.KEY_COL + BootChecklist.STAMP_OK.length() + 1
		_label.custom_minimum_size.x = font.get_string_size("0".repeat(width), HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
	_label.reset_size()


## Bottom left, growing upward from the dashboard's bottom edge. Read off its offsets, not
## its position, which HudGlitch shakes.
func _place() -> void:
	var box := _label.get_combined_minimum_size()
	var bottom := get_parent_area_size().y + (dashboard.offset_bottom if dashboard else 0.0)
	position = Vector2(LEFT_MARGIN, bottom - box.y)


## Each flight control in use now, as its mark, to `use`.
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
		checklist.use(BootChecklist.RELEASE)  # carried, and now not
	var state := ship.state_machine.current_state if ship.state_machine else null
	if state is CarryingState:
		checklist.hold_progress = state.release_progress()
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


## A section opens only once the one above it in the run has cleared, so the log never
## asks for two things at once (SONAR before PROPULSION is through, say).
func _after(section: String) -> bool:
	var i := BootChecklist.ORDER.find(section)
	return i == 0 or (i > 0 and checklist.is_cleared(BootChecklist.ORDER[i - 1]))


## PROPULSION through: navigation comes up, a line says so, and the ship tracks the
## nearest loose Section of SRV-7 - unless something is tracked already (the piece a lost
## clone let go of).
func _bring_nav_online() -> void:
	if checklist.is_nav_online():
		return
	checklist.nav_online()
	var target := seek_target()
	if target and NavSystem.get_target() == null:
		NavSystem.track(target.tracking_target())


## CLAMP's LUG field: how far the nose is from the nearest loose Lug, IN RANGE once the
## magnet would take it (Freight.MAGNET_RANGE).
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


## MOUNT's SEAT field: how far the carried Section is from its Mount's nearest seat, TURN
## when it is close but not lined up, IN RANGE once letting go would seat it (Mount.fits).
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
		checklist.set_range(BootChecklist.LET_GO, SEAT_TURN, Colors.PRIMARY)
	else:
		_show_range(BootChecklist.LET_GO, best, false)


func _show_range(section: String, distance: float, in_range: bool) -> void:
	if in_range:
		checklist.set_range(section, BootChecklist.IN_RANGE, Colors.SUCCESS)
	elif is_inf(distance):
		checklist.set_range(section, BootChecklist.RANGE_UNKNOWN, Colors.PRIMARY_DIM)
	else:
		checklist.set_range(section, TrackingSolution.format_distance(distance).to_upper(), Colors.TEXT)


## The ship has left its berth and is flying.
func _undocked() -> bool:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or ship.state_machine == null:
		return false
	return ship.state_machine.current_state is FlyingState


## The ship sits on a berth (LandedState): its thrust is what takes it off.
func _docked() -> bool:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or ship.state_machine == null:
		return false
	return ship.state_machine.current_state is LandedState
