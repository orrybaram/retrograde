extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## Resting in a berth ends the day (Rest), and whenever a day turns, a docked or landed
## ship goes with what it is held to (Ship.ride_day, called from Calendar.place_bodies):
## at a port, in a Gate's berth, on a planet's ground, through REST, a relaunch or the dev
## panel's set_day. It is already in its new place when day_started is emitted, which is
## when the encounter field rebuilds its window round the ship.

const SAVE_FILE := "user://rest_test_save.cfg"

## Stands in for Main: the dark takes a frame to come down, so a second REST pressed
## while the first is under way finds it running.
const SLOW_MAIN_SOURCE := """extends Node
func _fade_to_black(_duration: float) -> void:
	await get_tree().process_frame
"""

var _gs: GameState
var _sun: Planet
var _was_active: bool
var _was_file: String
var _days: Array[int] = []
## [ship - dock] as day_started is emitted.
var _offsets_at_emit: Array[Vector2] = []
var _ship: Ship
var _dock_of: Callable


func before_test() -> void:
	_days.clear()
	_offsets_at_emit.clear()
	_ship = null
	_dock_of = Callable()
	_was_active = Playtest.active
	_was_file = Pilots.save_file
	Playtest.active = true
	Pilots.save_file = SAVE_FILE
	Calendar.restore(Calendar.FIRST_DAY)
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_sun = _planet("Sun", null)
	EventBus.day_started.connect(_on_day_started)


func after_test() -> void:
	if EventBus.day_started.is_connected(_on_day_started):
		EventBus.day_started.disconnect(_on_day_started)
	Calendar.restore(Calendar.FIRST_DAY)
	Playtest.active = _was_active
	Pilots.save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


func _on_day_started(day: int) -> void:
	_days.append(day)
	if _ship and _dock_of.is_valid():
		_offsets_at_emit.append(_ship.global_position - _dock_of.call())


# --- The world -------------------------------------------------------------------

## A planet with its seams taken off. With `parent` it orbits it, a quarter lap a day.
func _planet(planet_name: String, parent: Node, distance := 6000.0) -> Planet:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.name = planet_name
	planet.planet_name = planet_name
	planet.radius = 400.0
	if parent:
		planet.orbital_distance = distance
		planet.period_days = 4
		parent.add_child(planet)
	else:
		planet.enable_orbiting = false
		add_child(planet)
	for grown in planet.get_ore_deposits():
		grown.free()
	return planet


func _gate() -> Gate:
	var gate := auto_free(load("res://entities/structures/Gate.tscn").instantiate()) as Gate
	gate.power_cost = 0
	gate.orbital_distance = 3000.0
	gate.period_days = 4
	_sun.add_child(gate)
	return gate


## SRV-7, with its core running unless `dead` (a new game: pieces out, nobody on the port).
func _station(dead := false) -> SpaceStation:
	if not dead:
		_gs.progress.flag(Progress.CORE_STARTED)
	var station := auto_free(load("res://entities/structures/SpaceStation.tscn").instantiate()) as SpaceStation
	station.orbital_distance = 4500.0
	station.period_days = 6
	_sun.add_child(station)
	return station


func _port(station: SpaceStation) -> SpacePort:
	return station.get_node("PilotPad/SpacePort") as SpacePort


func _new_ship() -> Ship:
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(ship)
	return ship


## Docked at `dockable` with the approach skipped, and settled into the lock.
func _docked_at(dockable: Node2D) -> Ship:
	await get_tree().process_frame  # the dock's lamps refresh deferred
	var ship := _new_ship()
	ship.global_position = dockable.get_dock_position()
	assert_bool(ship.dock_at(dockable, true)).is_true()
	await _settle()
	return ship


func _settle(frames := 4) -> void:
	for i in frames:
		await get_tree().physics_frame


func _watch(ship: Ship, dock: Callable) -> void:
	_ship = ship
	_dock_of = dock


## One day turned by `turn`: the dock moves, the ship stays in its berth at the moment the
## day is announced and frames after, and it is still docked in `state`.
func _assert_rides(ship: Ship, dock: Callable, state: String, turn: Callable) -> void:
	_watch(ship, dock)
	var offset: Vector2 = ship.global_position - dock.call()
	var dock_before: Vector2 = dock.call()
	await turn.call()
	assert_float((dock.call() as Vector2).distance_to(dock_before)) \
		.override_failure_message("the dock moved with the day").is_greater(50.0)
	assert_int(_offsets_at_emit.size()).is_equal(1)
	assert_vector(_offsets_at_emit[0]).override_failure_message("in the berth when the day starts") \
		.is_equal_approx(offset, Vector2.ONE * 0.5)
	await _settle()
	assert_str(ship.state_machine.get_current_state_name()).is_equal(state)
	assert_vector(ship.global_position - dock.call()).is_equal_approx(offset, Vector2.ONE * 0.5)


# --- Riding the day ---------------------------------------------------------------

func test_a_ship_docked_at_a_port_rides_the_station_through_a_day() -> void:
	var port := _port(_station())
	var ship := await _docked_at(port)
	assert_str(ship.state_machine.get_current_state_name()).is_equal("LandedState")
	await _assert_rides(ship, port.get_dock_position, "LandedState", func() -> void: Calendar.end_day())


func test_a_ship_in_a_gates_berth_rides_the_gate_through_a_day() -> void:
	var gate := _gate()
	var ship := await _docked_at(gate)
	assert_str(ship.state_machine.get_current_state_name()).is_equal("GateDockedState")
	await _assert_rides(ship, gate.get_dock_position, "GateDockedState", func() -> void: Calendar.end_day())


## The dev panel's DAY rows jump the count with set_day, any number of days at a time.
func test_set_day_carries_a_docked_ship_too() -> void:
	var gate := _gate()
	var ship := await _docked_at(gate)
	await _assert_rides(ship, gate.get_dock_position, "GateDockedState", func() -> void: Calendar.set_day(Calendar.day + 5))
	assert_int(Calendar.day).is_equal(Calendar.FIRST_DAY + 5)


func test_a_ship_landed_on_a_planet_rides_it_through_a_day() -> void:
	var moon := _planet("Rook", _sun)
	var ore := OreDeposit.new()
	ore.ore_index = 9
	moon.add_child(ore)
	_gs.mark_planet_scanned(moon.save_key())
	ore.refresh()
	var ship := _new_ship()
	ship.global_position = ore.global_position + ore.normal() * 20.0
	ship.set_meta("pending_ore", ore)
	ship.state_machine.change_state("PlanetLandedState")
	await await_millis(PlanetLandedState.SETTLE_TIME * 1000.0 + 150.0)
	var centre := func() -> Vector2: return moon.global_position
	await _assert_rides(ship, centre, "PlanetLandedState", func() -> void: Calendar.end_day())


## A ship in flight is a free body: the day moves the planets, not it.
func test_a_ship_in_flight_stays_where_it_is() -> void:
	_gate()
	var ship := _new_ship()
	ship.global_position = Vector2(1234, -567)
	await _settle()
	var at := ship.global_position
	Calendar.end_day()
	assert_vector(ship.global_position).is_equal_approx(at, Vector2.ONE * 0.5)


# --- REST --------------------------------------------------------------------------

func test_rest_at_a_port_ends_the_day_once_and_keeps_the_ship_in_its_berth() -> void:
	var port := _port(_station())
	var ship := await _docked_at(port)
	var state := ship.state_machine.current_state as LandedState
	await _assert_rides(ship, port.get_dock_position, "LandedState", func() -> void: await state._on_rest_requested())
	assert_array(_days).contains_exactly([Calendar.FIRST_DAY + 1])


## A new game's SRV-7 is dead and in pieces, and its dock still has REST on the core's
## console: the first days of the game have somewhere to end.
func test_rest_at_a_dead_sr7_ends_the_day() -> void:
	var port := _port(_station(true))
	assert_bool(port.is_open()).is_false()
	var ship := await _docked_at(port)
	var state := ship.state_machine.current_state as LandedState
	assert_bool(state._core_cold()).override_failure_message("the core's console answers a dead SRV-7").is_true()
	await _assert_rides(ship, port.get_dock_position, "LandedState", func() -> void: await state._on_rest_requested())
	assert_array(_days).contains_exactly([Calendar.FIRST_DAY + 1])


func test_rest_at_a_gate_ends_the_day_once_and_keeps_the_ship_in_its_berth() -> void:
	var gate := _gate()
	var ship := await _docked_at(gate)
	var state := ship.state_machine.current_state as GateDockedState
	await _assert_rides(ship, gate.get_dock_position, "GateDockedState", func() -> void: await state._on_rest_requested())
	assert_array(_days).contains_exactly([Calendar.FIRST_DAY + 1])


## REST pressed again while the dark is coming down is the same rest.
func test_a_second_rest_during_the_first_ends_no_second_day() -> void:
	var script := GDScript.new()
	script.source_code = SLOW_MAIN_SOURCE
	script.reload()
	var main := auto_free(Node.new()) as Node
	main.set_script(script)
	add_child(main)
	var gate := _gate()
	var ship := await _docked_at(gate)
	Rest.run(ship, main)
	assert_bool(Rest.is_resting()).is_true()
	Rest.run(ship, main)
	var frames := 0
	while Rest.is_resting() and frames < 300:
		await get_tree().process_frame
		frames += 1
	assert_bool(Rest.is_resting()).is_false()
	assert_array(_days).contains_exactly([Calendar.FIRST_DAY + 1])


func test_resting_saves_the_new_day() -> void:
	var gate := _gate()
	var ship := await _docked_at(gate)
	await Rest.run(ship)
	assert_int(SaveSnapshot.read(SAVE_FILE).day()).is_equal(Calendar.FIRST_DAY + 1)


# --- The rows -------------------------------------------------------------------

func _labels(items: Array) -> Array:
	return items.map(func(item: Dictionary) -> String: return item["label"])


func _take_row(items: Array, label: String) -> void:
	for item in items:
		if item["label"] == label:
			(item["action"] as Callable).call()
			return
	fail("no %s row" % label)


## DEPART is always the last row, set apart, with REST just above it.
func _assert_rest_then_depart(items: Array) -> void:
	var labels := _labels(items)
	assert_str(labels.back()).is_equal("DEPART")
	assert_str(labels[labels.size() - 2]).is_equal("REST")
	assert_bool(items.back().get("separator_before", false)).is_true()


func test_the_gate_terminal_offers_rest_then_depart() -> void:
	var terminal := auto_free(GateTerminal.new()) as GateTerminal
	add_child(terminal)
	terminal.open(_gate())
	_assert_rest_then_depart(terminal._menu_items)
	var asked := [0]
	terminal.rest_requested.connect(func() -> void: asked[0] += 1)
	_take_row(terminal._menu_items, "REST")
	assert_int(asked[0]).is_equal(1)


func test_the_port_dialogue_offers_rest_last() -> void:
	var dialogue := auto_free(load("res://ui/SpacePortDialogue.tscn").instantiate()) as SpacePortDialogue
	add_child(dialogue)
	dialogue.open_dialogue(_port(_station()))
	var talk := dialogue.station_page().talk()
	talk.skip()
	assert_str(talk.replies()[-1]).is_equal(Said.t(CrewTalk.REST))
	_gs.cell.spend(60.0)
	var asked := [0]
	dialogue.rest_requested.connect(func() -> void: asked[0] += 1)
	talk.chosen.emit(talk.replies().size() - 1)
	assert_int(asked[0]).is_equal(1)


## Nobody runs a dead port: turning in and heading out and nothing of the port's, and nothing on
## screen calls it a berth.
func test_a_dead_port_offers_only_rest_and_depart() -> void:
	var dialogue := auto_free(load("res://ui/SpacePortDialogue.tscn").instantiate()) as SpacePortDialogue
	add_child(dialogue)
	dialogue.open_dialogue(_port(_station(true)))
	dialogue.station_page().talk().skip()
	assert_array(Array(dialogue.station_page().talk().replies())).contains_exactly([Said.t(CrewTalk.OUT), Said.t(CrewTalk.REST)])
	assert_str(dialogue._frame.place().to_upper().replace(" ", "")).not_contains("BERTH")


func test_the_core_console_offers_rest_then_depart() -> void:
	var terminal := auto_free(CoreTerminal.new()) as CoreTerminal
	add_child(terminal)
	terminal.open()
	_assert_rest_then_depart(terminal._menu_items)
	var asked := [0]
	terminal.rest_requested.connect(func() -> void: asked[0] += 1)
	_take_row(terminal._menu_items, "REST")
	assert_int(asked[0]).is_equal(1)


## SRV-7 still in pieces: REBOOT CORE is on the console but grayed out, the cursor starts
## past it and never lands on it, and the readout names what is missing.
func test_the_core_console_grays_out_reboot_with_pieces_missing() -> void:
	var terminal := auto_free(CoreTerminal.new()) as CoreTerminal
	add_child(terminal)
	terminal.open(PackedStringArray(["FUEL TANK", "LOWER WING"]))
	var reboot: Dictionary = terminal._menu_items[0]
	assert_str(reboot["label"]).is_equal("REBOOT CORE")
	assert_bool(reboot["enabled"]).is_false()
	assert_str(terminal.selected_label()).is_equal("REST")
	for i in 4:
		terminal._menu.handle(&"menu_up")
		assert_str(terminal.selected_label()).is_not_equal("REBOOT CORE")
	var asked := [0]
	terminal.reboot_requested.connect(func() -> void: asked[0] += 1)
	terminal._menu.choose("REBOOT CORE")
	assert_int(asked[0]).is_equal(0)
	var text := "\n".join(CoreTerminal.readout(PackedStringArray(["FUEL TANK", "LOWER WING"])).map(
		func(line: Dictionary) -> String: return line["text"]))
	assert_str(text).contains("FUEL TANK ......... MISSING")
	assert_str(text).contains("LOWER WING ........ MISSING")
	assert_str(text).contains("HULL SECTIONS ..... OPEN")
	await get_tree().process_frame  # the rows each move replaced go at the frame's end


## Whole, the readout is the standby report and REBOOT CORE is the first row, selected.
func test_the_core_console_offers_reboot_when_whole() -> void:
	var terminal := auto_free(CoreTerminal.new()) as CoreTerminal
	add_child(terminal)
	terminal.open()
	assert_str(terminal.selected_label()).is_equal("REBOOT CORE")
	assert_bool(terminal._menu_items[0]["enabled"]).is_true()
	var lines := CoreTerminal.readout(PackedStringArray()).map(
		func(line: Dictionary) -> String: return line["text"])
	assert_array(lines).contains_exactly(CoreTerminal.STATUS_LINES.map(Loc.t))


## With every piece out the readout is at its longest, and DEPART still clears the foot.
func test_the_core_console_fits_with_everything_missing() -> void:
	var view := auto_free(Control.new()) as Control
	view.size = Vector2(1280, 720)
	add_child(view)
	var terminal := CoreTerminal.new()
	terminal.size = view.size
	view.add_child(terminal)
	terminal.open(PackedStringArray(["FUEL TANK", "SOLAR ARRAY", "DORSAL ARM", "LOWER WING"]))
	terminal._readout.finish()
	await get_tree().process_frame
	var page: Control = terminal._frame.body
	assert_float(page.get_combined_minimum_size().y).is_less_equal(720.0 - TerminalScreen.CELL.y - TerminalScreen.FOOT)
	terminal.close()
	await get_tree().process_frame
