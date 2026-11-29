extends GdUnitTestSuite

## The Aux cell (Cell): it drains only in free flight, holds docked, landed, paused and
## through a Gate transit, and each ping spends a little. Below 30% the Aux derates; past
## empty the ship flies on a reserve, the pilot exhausted, until a day starts (a rest or a
## relaunch) and fills it again - only to 75% after a night on the reserve. Never harmful.
## The HUD still shows it as SHFT (ShiftGauge) with the day (`DAY 007`) beside it.

const SAVE_FILE := "user://cell_test_save.cfg"

var _gs: GameState
var _sun: Planet
var _was_active: bool
var _was_file: String
var _levels: Array = []


func before_test() -> void:
	_levels.clear()
	_was_active = Playtest.active
	_was_file = Playtest._save_file
	Playtest.active = true
	Playtest._save_file = SAVE_FILE
	Calendar.restore(Calendar.FIRST_DAY)
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_sun = auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	_sun.name = "Sun"
	_sun.planet_name = "Sun"
	_sun.radius = 400.0
	_sun.enable_orbiting = false
	_sun.global_position = Vector2(0, 40000)
	add_child(_sun)
	for grown in _sun.get_ore_deposits():
		grown.free()
	EventBus.cell_level_changed.connect(_on_level)


func after_test() -> void:
	if EventBus.cell_level_changed.is_connected(_on_level):
		EventBus.cell_level_changed.disconnect(_on_level)
	get_tree().paused = false
	Input.action_release("thrust")
	Calendar.restore(Calendar.FIRST_DAY)
	Playtest.active = _was_active
	Playtest._save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))
	InventoryManager.clear_inventory()
	Freight.clear_all(get_tree())


func _on_level(level: int) -> void:
	_levels.append(level)


func _new_ship() -> Ship:
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(ship)
	assert_object(ship.gs).is_same(_gs)
	return ship


func _settle(frames := 4) -> void:
	for i in frames:
		await get_tree().physics_frame


func _gate(distance := 3000.0) -> Gate:
	var gate := auto_free(load("res://entities/structures/Gate.tscn").instantiate()) as Gate
	gate.power_cost = 0
	gate.orbital_distance = distance
	gate.period_days = 4
	_sun.add_child(gate)
	return gate


func _docked_at(dockable: Node2D) -> Ship:
	await get_tree().process_frame
	var ship := _new_ship()
	ship.global_position = dockable.get_dock_position()
	assert_bool(ship.dock_at(dockable, true)).is_true()
	await _settle()
	return ship


## Thrust held for ten physics steps from rest, nose along +X: the speed it leaves.
func _burn(ship: Ship) -> float:
	ship.linear_velocity = Vector2.ZERO
	ship.rotation = 0.0
	Input.action_press("thrust")
	await _settle(10)
	Input.action_release("thrust")
	return ship.linear_velocity.length()


# --- The clock --------------------------------------------------------------------

func test_a_new_cell_is_full_and_about_twenty_minutes() -> void:
	var cell := Cell.new()
	assert_float(cell.left).is_equal(Cell.LENGTH)
	assert_float(Cell.LENGTH).is_between(18.0 * 60.0, 22.0 * 60.0)
	assert_int(cell.level()).is_equal(Cell.Level.OK)


func test_it_warns_below_thirty_percent_and_is_exhausted_at_empty() -> void:
	var cell := Cell.new()
	var seen: Array = []
	cell.level_changed.connect(func(l: Cell.Level) -> void: seen.append(l))
	cell.drain(Cell.LENGTH * 0.69)
	assert_int(cell.level()).is_equal(Cell.Level.OK)
	cell.drain(Cell.LENGTH * 0.02)
	assert_int(cell.level()).is_equal(Cell.Level.LOW)
	cell.drain(Cell.LENGTH)
	assert_float(cell.left).is_equal(0.0)
	assert_bool(cell.is_exhausted()).is_true()
	assert_array(seen).contains_exactly([Cell.Level.LOW, Cell.Level.RESERVE])
	cell.refill()
	assert_array(seen).contains_exactly([Cell.Level.LOW, Cell.Level.RESERVE, Cell.Level.OK])


func test_a_restore_is_quiet() -> void:
	var cell := Cell.new()
	var seen: Array = []
	cell.level_changed.connect(func(l: Cell.Level) -> void: seen.append(l))
	cell.restore(0.0)
	assert_bool(cell.is_exhausted()).is_true()
	assert_array(seen).is_empty()


func test_the_constants() -> void:
	assert_float(Cell.LENGTH).is_equal(1200.0)
	assert_float(Cell.LOW_RATIO).is_equal(0.3)
	assert_float(Cell.RESERVE).is_equal(300.0)
	assert_float(Cell.FLOOR).is_equal(0.5)
	assert_float(Cell.BAD_SLEEP).is_equal(0.75)
	assert_float(Cell.PING_COST).is_equal(2.0)


func test_past_empty_it_drains_the_reserve_then_is_depleted() -> void:
	var cell := Cell.new()
	var seen: Array = []
	var depleted := [0]
	cell.level_changed.connect(func(l: Cell.Level) -> void: seen.append(l))
	cell.depleted.connect(func() -> void: depleted[0] += 1)
	cell.drain(Cell.LENGTH + 100.0)
	assert_float(cell.left).is_equal(0.0)
	assert_float(cell.reserve).is_equal_approx(Cell.RESERVE - 100.0, 0.001)
	assert_int(cell.level()).is_equal(Cell.Level.RESERVE)
	assert_bool(cell.on_reserve()).is_true()
	assert_bool(cell.is_exhausted()).is_true()
	assert_bool(cell.is_depleted()).is_false()
	assert_float(cell.reserve_ratio()).is_equal_approx(200.0 / 300.0, 0.001)
	cell.drain(199.0)
	assert_int(depleted[0]).is_equal(0)
	cell.drain(5.0)
	assert_float(cell.reserve).is_equal(0.0)
	assert_bool(cell.is_depleted()).is_true()
	assert_int(depleted[0]).is_equal(1)
	# Clamped at the end: once, and no further
	cell.drain(10.0)
	cell.spend(10.0)
	assert_int(depleted[0]).is_equal(1)
	assert_float(cell.reserve).is_equal(0.0)
	assert_int(cell.level()).is_equal(Cell.Level.RESERVE)
	# One long step straight past LOW: only the level it lands on is announced
	assert_array(seen).contains_exactly([Cell.Level.RESERVE])


func test_spend_takes_from_the_cell_then_the_reserve_and_announces() -> void:
	var cell := Cell.new()
	var seen: Array = []
	cell.level_changed.connect(func(l: Cell.Level) -> void: seen.append(l))
	cell.restore(Cell.LENGTH * 0.3 + 1.0)
	cell.spend(2.0)
	assert_int(cell.level()).is_equal(Cell.Level.LOW)
	assert_array(seen).contains_exactly([Cell.Level.LOW])
	cell.restore(10.0)
	cell.spend(25.0)
	assert_float(cell.left).is_equal(0.0)
	assert_float(cell.reserve).is_equal_approx(Cell.RESERVE - 15.0, 0.001)
	assert_array(seen).contains_exactly([Cell.Level.LOW, Cell.Level.RESERVE])
	cell.spend(0.0)
	cell.spend(-5.0)
	assert_float(cell.reserve).is_equal_approx(Cell.RESERVE - 15.0, 0.001)


func test_refill_takes_a_share_and_fills_the_reserve() -> void:
	var cell := Cell.new()
	cell.drain(Cell.LENGTH + Cell.RESERVE)
	assert_bool(cell.is_depleted()).is_true()
	var seen: Array = []
	cell.level_changed.connect(func(l: Cell.Level) -> void: seen.append(l))
	cell.refill(0.75)
	assert_float(cell.left).is_equal_approx(Cell.LENGTH * 0.75, 0.001)
	assert_float(cell.reserve).is_equal(Cell.RESERVE)
	assert_bool(cell.is_depleted()).is_false()
	assert_int(cell.level()).is_equal(Cell.Level.OK)
	assert_array(seen).contains_exactly([Cell.Level.OK])
	cell.refill()
	assert_float(cell.left).is_equal(Cell.LENGTH)


func test_the_aux_ceiling_is_full_above_thirty_percent_then_falls_to_half() -> void:
	var cell := Cell.new()
	assert_float(cell.aux_ceiling()).is_equal(1.0)
	cell.restore(Cell.LENGTH * 0.3)
	assert_float(cell.aux_ceiling()).is_equal_approx(1.0, 0.0001)
	cell.restore(Cell.LENGTH * 0.15)
	assert_float(cell.aux_ceiling()).is_equal_approx(0.75, 0.0001)
	cell.restore(Cell.LENGTH * 0.06)
	assert_float(cell.aux_ceiling()).is_equal_approx(0.5 + 0.5 * 0.06 / 0.3, 0.0001)
	cell.restore(0.0001)
	assert_float(cell.aux_ceiling()).is_equal_approx(0.5, 0.001)
	cell.restore(0.0)
	assert_float(cell.aux_ceiling()).is_equal(Cell.FLOOR)
	cell.spend(Cell.RESERVE)
	assert_float(cell.aux_ceiling()).is_equal(Cell.FLOOR)
	# Monotonic down the low band
	var last := 1.0
	for i in 31:
		var r := 0.3 - i * 0.01
		var c := Cell.ceiling_for(r)
		assert_float(c).is_less_equal(last + 0.00001)
		last = c


func test_a_low_cell_derates_the_thrust() -> void:
	var ship := _new_ship()
	var normal := ship.effective_thrust()
	_gs.cell.set_left(Cell.LENGTH * 0.15)
	assert_float(ship.effective_thrust()).is_equal_approx(normal * 0.75, 0.001)
	assert_bool(ship.is_exhausted()).is_false()


func test_a_ping_costs_two_seconds_of_cell() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	await _settle(2)
	_gs.cell.restore(600.0)
	var before := _gs.cell.left
	ship._pay_ping()
	assert_float(before - _gs.cell.left).is_equal_approx(Cell.PING_COST, 0.0001)
	# On the reserve it comes off the reserve
	_gs.cell.restore(0.0, 100.0)
	ship._pay_ping()
	assert_float(_gs.cell.reserve).is_equal_approx(100.0 - Cell.PING_COST, 0.0001)


## The real thing: a held-and-released `action` in flight sends a ring and pays for it.
func test_a_ping_in_flight_spends_the_cell() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	await _settle(2)
	_gs.cell.restore(600.0)
	var pings := [0]
	ship.sonar.pulsed.connect(func(_at: Vector2) -> void: pings[0] += 1)
	Input.action_press("action")
	await _settle(6)
	var before := _gs.cell.left
	Input.action_release("action")
	await _settle(1)
	assert_int(pings[0]).is_equal(1)
	# The ping, plus at most a physics step or two of flight
	assert_float(before - _gs.cell.left).is_between(Cell.PING_COST, Cell.PING_COST + 0.1)


## Off the flight states the cell holds, pings included: a sweep while landed is free.
func test_a_ping_off_the_flight_states_is_free() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	await _settle(2)
	_gs.cell.restore(600.0)
	# Stand in for a landed state: any state that isn't flight, with sonar allowed
	var held := ShipState.new()
	held.name = "HeldForTest"
	ship.state_machine.add_child(held)
	held.entity = ship
	ship.state_machine.current_state = held
	assert_bool(ship._drains_cell()).is_false()
	var pings := [0]
	ship.sonar.pulsed.connect(func(_at: Vector2) -> void: pings[0] += 1)
	Input.action_press("action")
	await _settle(6)
	Input.action_release("action")
	await _settle(1)
	assert_int(pings[0]).is_equal(1)
	assert_float(_gs.cell.left).is_equal(600.0)


func test_resting_on_reserve_gives_three_quarters_and_before_empty_a_full_cell() -> void:
	_gs.cell.set_left(Cell.LENGTH * 0.05)
	Calendar.end_day()
	assert_float(_gs.cell.left).is_equal(Cell.LENGTH)
	_gs.cell.empty()
	_gs.cell.spend(50.0)
	Calendar.end_day()
	assert_float(_gs.cell.ratio()).is_equal_approx(Cell.BAD_SLEEP, 0.0001)
	assert_float(_gs.cell.reserve).is_equal(Cell.RESERVE)
	assert_bool(_gs.cell.is_exhausted()).is_false()
	# Depleted is still a night on the reserve
	_gs.cell.empty()
	_gs.cell.spend(Cell.RESERVE)
	Calendar.end_day()
	assert_float(_gs.cell.ratio()).is_equal_approx(Cell.BAD_SLEEP, 0.0001)


func test_running_low_and_out_logs_a_warning_and_tells_the_bus() -> void:
	_gs.cell.set_left(Cell.LENGTH * 0.2)
	_gs.cell.empty()
	assert_array(_levels).contains_exactly([Cell.Level.LOW, Cell.Level.RESERVE])
	var names: Array = _gs.ship_log.entries.map(func(e: Dictionary) -> String: return e["name"])
	assert_array(names).contains(["CELL", "PILOT"])


func test_a_new_day_fills_the_cell() -> void:
	_gs.cell.set_left(1.0)
	Calendar.end_day()
	assert_float(_gs.cell.left).is_equal(Cell.LENGTH)


func test_a_new_game_is_a_full_cell() -> void:
	_gs.cell.empty()
	_gs.reset_all_state()
	assert_float(_gs.cell.left).is_equal(Cell.LENGTH)


# --- Where it drains --------------------------------------------------------------

func test_it_drains_in_flight() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	await _settle(2)
	assert_str(ship.state_machine.get_current_state_name()).is_equal("FlyingState")
	var before := _gs.cell.left
	await _settle(30)
	assert_float(_gs.cell.left).is_less(before)
	# Roughly a physics step per frame: no faster than time passes
	assert_float(before - _gs.cell.left).is_less_equal(30.0 / Engine.physics_ticks_per_second + 0.05)


func test_it_drains_while_carrying() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	await _settle(2)
	var piece := Freight.spawn(self, ship.global_position + Vector2(30, 0))
	assert_bool(ship.carry(piece, true)).is_true()
	assert_str(ship.state_machine.get_current_state_name()).is_equal("CarryingState")
	var before := _gs.cell.left
	await _settle(10)
	assert_float(_gs.cell.left).is_less(before)


func test_it_holds_in_a_gates_berth() -> void:
	var ship := await _docked_at(_gate())
	assert_str(ship.state_machine.get_current_state_name()).is_equal("GateDockedState")
	var before := _gs.cell.left
	await _settle(30)
	assert_float(_gs.cell.left).is_equal(before)


func test_it_holds_docked_at_a_port() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var station := auto_free(load("res://entities/structures/SpaceStation.tscn").instantiate()) as SpaceStation
	station.orbital_distance = 4500.0
	station.period_days = 6
	_sun.add_child(station)
	var port := station.get_node("DockArm/Slide/SpacePort") as SpacePort
	var ship := await _docked_at(port)
	assert_str(ship.state_machine.get_current_state_name()).is_equal("LandedState")
	var before := _gs.cell.left
	await _settle(30)
	assert_float(_gs.cell.left).is_equal(before)


func test_it_holds_landed_on_a_planet() -> void:
	var moon := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	moon.name = "Rook"
	moon.planet_name = "Rook"
	moon.radius = 400.0
	moon.orbital_distance = 6000.0
	moon.period_days = 4
	_sun.add_child(moon)
	for grown in moon.get_ore_deposits():
		grown.free()
	var ore := OreDeposit.new()
	ore.ore_index = 9
	moon.add_child(ore)
	_gs.mark_planet_scanned(moon.save_key())
	ore.refresh()
	var ship := _new_ship()
	ship.max_cargo_weight = 50.0
	ship.global_position = ore.global_position + ore.normal() * 20.0
	ship.set_meta("pending_ore", ore)
	ship.state_machine.change_state("PlanetLandedState")
	await _settle(2)
	var before := _gs.cell.left
	await _settle(30)
	assert_str(ship.state_machine.get_current_state_name()).is_equal("PlanetLandedState")
	assert_float(_gs.cell.left).is_equal(before)


func test_it_holds_while_paused() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	await _settle(2)
	get_tree().paused = true
	var before := _gs.cell.left
	await _settle(30)
	get_tree().paused = false
	assert_float(_gs.cell.left).is_equal(before)


## A Gate transit happens in the berth: the trip across the system costs no cell.
func test_it_holds_through_a_gate_transit() -> void:
	var from := _gate()
	var to := _gate(5000.0)
	var ship := await _docked_at(from)
	var before := _gs.cell.left
	await GateTransit.run(ship, to)
	await _settle(4)
	assert_str(ship.state_machine.get_current_state_name()).is_equal("GateDockedState")
	assert_float(_gs.cell.left).is_equal(before)


## A menu over the game (the Log) holds it.
func test_it_holds_behind_a_menu() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	var log_ui := auto_free(load("res://ui/log/LogUI.tscn").instantiate()) as LogUI
	add_child(log_ui)
	await _settle(2)
	log_ui.visible = true
	await _settle(2)
	var before := _gs.cell.left
	await _settle(20)
	assert_float(_gs.cell.left).is_equal(before)


# --- Exhausted --------------------------------------------------------------------

func test_exhausted_thrust_is_sluggish_and_a_rest_restores_it() -> void:
	var ship := _new_ship()
	var normal := ship.effective_thrust()
	assert_float(normal).is_equal(ship.thrust_power)
	_gs.cell.empty()
	assert_bool(ship.is_exhausted()).is_true()
	assert_float(ship.effective_thrust()).is_less(normal)
	assert_float(ship.effective_thrust()).is_equal_approx(normal * Cell.FLOOR, 0.001)
	Calendar.end_day()
	assert_bool(ship.is_exhausted()).is_false()
	assert_float(ship.effective_thrust()).is_equal(normal)


## In the physics: the same burn from rest leaves an exhausted pilot slower.
func test_an_exhausted_burn_gets_less_speed() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	await _settle(2)
	var rested := await _burn(ship)
	ship.linear_velocity = Vector2.ZERO
	ship.global_position = Vector2(500, 0)
	_gs.cell.empty()
	await _settle(2)
	var tired := await _burn(ship)
	assert_float(tired).is_less(rested * 0.75)
	assert_float(tired).is_greater(0.0)


func test_exhaustion_never_harms_the_ship() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	_gs.cell.empty()
	await _settle(60)
	assert_float(ship.hull_strength).is_equal(ship.max_hull)
	assert_bool(ship.is_gone()).is_false()


func test_the_sonar_flickers_only_while_exhausted() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	await _settle(2)
	assert_bool(ship.sonar.flicker).is_false()
	_gs.cell.empty()
	await _settle(2)
	assert_bool(ship.sonar.flicker).is_true()
	Calendar.end_day()
	await _settle(2)
	assert_bool(ship.sonar.flicker).is_false()
	assert_float(ship.sonar.modulate.a).is_equal(1.0)


func test_an_exhausted_pilots_dashboard_nods() -> void:
	var hud := auto_free(Control.new()) as Control
	var dash := MarginContainer.new()
	dash.name = "DashboardAnchor"
	hud.add_child(dash)
	var glitch := HudGlitch.new()
	hud.add_child(glitch)
	add_child(hud)
	assert_bool(glitch.pilot_exhausted()).is_false()
	_gs.cell.empty()
	assert_bool(glitch.pilot_exhausted()).is_true()
	var hit := false
	for i in 300:
		await get_tree().process_frame
		if glitch.severity() > 0.1:
			hit = true
			break
	assert_bool(hit).override_failure_message("the dashboard took a nod").is_true()


# --- Saved --------------------------------------------------------------------------

func test_the_save_holds_the_cell_and_a_save_without_one_is_full() -> void:
	_gs.cell.restore(432.5)
	Save.save(_gs, null, SAVE_FILE)
	_gs.cell.refill()
	Save.load_into(_gs, null, SAVE_FILE)
	assert_float(_gs.cell.left).is_equal_approx(432.5, 0.001)
	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_FILE)).is_equal(OK)
	cfg.erase_section(Save.CELL_SECTION)
	cfg.save(SAVE_FILE)
	_gs.cell.empty()
	Save.load_into(_gs, null, SAVE_FILE)
	assert_float(_gs.cell.left).is_equal(Cell.LENGTH)
	assert_array(_levels).override_failure_message("a load warns of nothing").is_equal([Cell.Level.RESERVE])


func test_the_save_holds_the_reserve() -> void:
	_gs.cell.empty()
	_gs.cell.spend(123.0)
	Save.save(_gs, null, SAVE_FILE)
	_gs.cell.refill()
	_levels.clear()
	Save.load_into(_gs, null, SAVE_FILE)
	assert_float(_gs.cell.left).is_equal(0.0)
	assert_float(_gs.cell.reserve).is_equal_approx(Cell.RESERVE - 123.0, 0.001)
	assert_bool(_gs.cell.on_reserve()).is_true()
	assert_bool(_gs.cell.is_depleted()).is_false()
	assert_array(_levels).is_empty()
	# A rest after that load is still a night on the reserve
	Calendar.end_day()
	assert_float(_gs.cell.ratio()).is_equal_approx(Cell.BAD_SLEEP, 0.001)


func test_a_depleted_save_loads_depleted_and_quiet() -> void:
	_gs.cell.empty()
	_gs.cell.spend(Cell.RESERVE)
	Save.save(_gs, null, SAVE_FILE)
	_gs.cell.refill()
	var fired := [false]
	_gs.cell.depleted.connect(func() -> void: fired[0] = true)
	Save.load_into(_gs, null, SAVE_FILE)
	assert_bool(_gs.cell.is_depleted()).is_true()
	assert_float(_gs.cell.reserve).is_equal(0.0)
	assert_bool(fired[0]).is_false()


## A save from before the cell kept the pilot's shift seconds: they load as the cell.
func test_an_old_shift_save_loads_as_the_cell() -> void:
	Save.save(_gs, null, SAVE_FILE)
	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_FILE)).is_equal(OK)
	cfg.erase_section(Save.CELL_SECTION)
	cfg.set_value(Save.SHIFT_SECTION, Save.SHIFT_LEFT_KEY, 250.0)
	cfg.save(SAVE_FILE)
	Save.load_into(_gs, null, SAVE_FILE)
	assert_float(_gs.cell.left).is_equal_approx(250.0, 0.001)
	assert_float(_gs.cell.reserve).is_equal(Cell.RESERVE)
	assert_int(_gs.cell.level()).is_equal(Cell.Level.LOW)
	# An old exhausted pilot is on a full reserve
	cfg.set_value(Save.SHIFT_SECTION, Save.SHIFT_LEFT_KEY, 0.0)
	cfg.save(SAVE_FILE)
	Save.load_into(_gs, null, SAVE_FILE)
	assert_bool(_gs.cell.on_reserve()).is_true()
	assert_float(_gs.cell.reserve).is_equal(Cell.RESERVE)
	# And the next save writes the cell, not the shift
	Save.save(_gs, null, SAVE_FILE)
	cfg = ConfigFile.new()
	assert_int(cfg.load(SAVE_FILE)).is_equal(OK)
	assert_bool(cfg.has_section(Save.SHIFT_SECTION)).is_false()
	assert_bool(cfg.has_section_key(Save.CELL_SECTION, Save.CELL_RESERVE_KEY)).is_true()


# --- The HUD ------------------------------------------------------------------------

func test_the_gauge_is_mustard_then_orange_below_thirty_percent_then_rust() -> void:
	assert_object(ShiftGauge.color_for(Cell.level_for(Cell.LENGTH))).is_equal(Colors.PRIMARY)
	assert_object(ShiftGauge.color_for(Cell.level_for(Cell.LENGTH * 0.31))).is_equal(Colors.PRIMARY)
	assert_object(ShiftGauge.color_for(Cell.level_for(Cell.LENGTH * 0.29))).is_equal(Colors.ORANGE)
	assert_object(ShiftGauge.color_for(Cell.level_for(1.0))).is_equal(Colors.ORANGE)
	assert_object(ShiftGauge.color_for(Cell.level_for(0.0))).is_equal(Colors.DANGER)


func test_the_gauge_lights_ten_blocks_and_shows_rest_only_at_empty() -> void:
	assert_int(ShiftGauge.lit_blocks(1.0)).is_equal(10)
	assert_int(ShiftGauge.lit_blocks(0.25)).is_equal(3)
	assert_int(ShiftGauge.lit_blocks(0.001)).is_equal(1)
	assert_int(ShiftGauge.lit_blocks(0.0)).is_equal(0)
	var gauge := auto_free(ShiftGauge.new()) as ShiftGauge
	gauge.set_shift(0.2, Cell.Level.LOW)
	assert_bool(gauge.shows_rest()).is_false()
	gauge.set_shift(0.0, Cell.Level.RESERVE)
	assert_bool(gauge.shows_rest()).is_true()
	assert_bool(ShiftGauge.tag_lit(0.1)).is_true()
	assert_bool(ShiftGauge.tag_lit(0.6)).is_false()


func test_the_hud_shows_the_cell_and_the_day() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	var hud := auto_free(load("res://ui/HUD.tscn").instantiate()) as Control
	add_child(hud)
	await get_tree().process_frame
	await get_tree().process_frame
	var gauge: ShiftGauge = hud.shift_gauge
	var day: Label = hud.day_label
	assert_object(gauge).is_not_null()
	assert_str(day.text).is_equal("DAY 001")
	# Above the minimap dial (and the fuel arc on its rim), in the same column
	var dial := hud.get_node("DashboardAnchor/HBox/LeftColumn/MinimapDial") as Control
	assert_object(gauge.get_parent()).is_same(dial.get_parent())
	assert_int(gauge.get_index()).is_less(dial.get_index())
	_gs.cell.set_left(Cell.LENGTH * 0.2)
	Calendar.restore(7)
	await get_tree().process_frame
	assert_int(gauge.level).is_equal(Cell.Level.LOW)
	assert_str(day.text).is_equal("DAY 007")
	Calendar.end_day()
	await get_tree().process_frame
	assert_float(gauge.ratio).is_equal(1.0)
	assert_str(day.text).is_equal("DAY 008")
