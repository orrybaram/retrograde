extends GdUnitTestSuite

## The pilot's shift (ShiftClock): it drains only in free flight, holds docked, landed,
## paused and through a Gate transit, warns low, and at empty leaves the pilot exhausted -
## sluggish thrust - until a day starts (a rest or a relaunch) and fills it again. Never
## harmful. The HUD shows it as SHFT (ShiftGauge) with the day (`DAY 007`) beside it.

const SAVE_FILE := "user://shift_test_save.cfg"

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
	EventBus.shift_level_changed.connect(_on_level)


func after_test() -> void:
	if EventBus.shift_level_changed.is_connected(_on_level):
		EventBus.shift_level_changed.disconnect(_on_level)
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

func test_a_new_shift_is_full_and_about_twenty_minutes() -> void:
	var shift := ShiftClock.new()
	assert_float(shift.left).is_equal(ShiftClock.LENGTH)
	assert_float(ShiftClock.LENGTH).is_between(18.0 * 60.0, 22.0 * 60.0)
	assert_int(shift.level()).is_equal(ShiftClock.Level.OK)


func test_it_warns_below_thirty_percent_and_is_exhausted_at_empty() -> void:
	var shift := ShiftClock.new()
	var seen: Array = []
	shift.level_changed.connect(func(l: ShiftClock.Level) -> void: seen.append(l))
	shift.drain(ShiftClock.LENGTH * 0.69)
	assert_int(shift.level()).is_equal(ShiftClock.Level.OK)
	shift.drain(ShiftClock.LENGTH * 0.02)
	assert_int(shift.level()).is_equal(ShiftClock.Level.LOW)
	shift.drain(ShiftClock.LENGTH)
	assert_float(shift.left).is_equal(0.0)
	assert_bool(shift.is_exhausted()).is_true()
	assert_array(seen).contains_exactly([ShiftClock.Level.LOW, ShiftClock.Level.EMPTY])
	shift.refill()
	assert_array(seen).contains_exactly([ShiftClock.Level.LOW, ShiftClock.Level.EMPTY, ShiftClock.Level.OK])


func test_a_restore_is_quiet() -> void:
	var shift := ShiftClock.new()
	var seen: Array = []
	shift.level_changed.connect(func(l: ShiftClock.Level) -> void: seen.append(l))
	shift.restore(0.0)
	assert_bool(shift.is_exhausted()).is_true()
	assert_array(seen).is_empty()


func test_running_low_and_out_logs_a_warning_and_tells_the_bus() -> void:
	_gs.shift.set_left(ShiftClock.LENGTH * 0.2)
	_gs.shift.empty()
	assert_array(_levels).contains_exactly([ShiftClock.Level.LOW, ShiftClock.Level.EMPTY])
	var names: Array = _gs.ship_log.entries.map(func(e: Dictionary) -> String: return e["name"])
	assert_array(names).contains(["SHIFT", "PILOT"])


func test_a_new_day_fills_the_shift() -> void:
	_gs.shift.empty()
	Calendar.end_day()
	assert_float(_gs.shift.left).is_equal(ShiftClock.LENGTH)


func test_a_new_game_is_a_full_shift() -> void:
	_gs.shift.empty()
	_gs.reset_all_state()
	assert_float(_gs.shift.left).is_equal(ShiftClock.LENGTH)


# --- Where it drains --------------------------------------------------------------

func test_it_drains_in_flight() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	await _settle(2)
	assert_str(ship.state_machine.get_current_state_name()).is_equal("FlyingState")
	var before := _gs.shift.left
	await _settle(30)
	assert_float(_gs.shift.left).is_less(before)
	# Roughly a physics step per frame: no faster than time passes
	assert_float(before - _gs.shift.left).is_less_equal(30.0 / Engine.physics_ticks_per_second + 0.05)


func test_it_drains_while_carrying() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	await _settle(2)
	var piece := Freight.spawn(self, ship.global_position + Vector2(30, 0))
	assert_bool(ship.carry(piece, true)).is_true()
	assert_str(ship.state_machine.get_current_state_name()).is_equal("CarryingState")
	var before := _gs.shift.left
	await _settle(10)
	assert_float(_gs.shift.left).is_less(before)


func test_it_holds_in_a_gates_berth() -> void:
	var ship := await _docked_at(_gate())
	assert_str(ship.state_machine.get_current_state_name()).is_equal("GateDockedState")
	var before := _gs.shift.left
	await _settle(30)
	assert_float(_gs.shift.left).is_equal(before)


func test_it_holds_docked_at_a_port() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var station := auto_free(load("res://entities/structures/SpaceStation.tscn").instantiate()) as SpaceStation
	station.orbital_distance = 4500.0
	station.period_days = 6
	_sun.add_child(station)
	var port := station.get_node("DockArm/Slide/SpacePort") as SpacePort
	var ship := await _docked_at(port)
	assert_str(ship.state_machine.get_current_state_name()).is_equal("LandedState")
	var before := _gs.shift.left
	await _settle(30)
	assert_float(_gs.shift.left).is_equal(before)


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
	var before := _gs.shift.left
	await _settle(30)
	assert_str(ship.state_machine.get_current_state_name()).is_equal("PlanetLandedState")
	assert_float(_gs.shift.left).is_equal(before)


func test_it_holds_while_paused() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	await _settle(2)
	get_tree().paused = true
	var before := _gs.shift.left
	await _settle(30)
	get_tree().paused = false
	assert_float(_gs.shift.left).is_equal(before)


## A Gate transit happens in the berth: the trip across the system costs no shift.
func test_it_holds_through_a_gate_transit() -> void:
	var from := _gate()
	var to := _gate(5000.0)
	var ship := await _docked_at(from)
	var before := _gs.shift.left
	await GateTransit.run(ship, to)
	await _settle(4)
	assert_str(ship.state_machine.get_current_state_name()).is_equal("GateDockedState")
	assert_float(_gs.shift.left).is_equal(before)


## A menu over the game (the Log) holds it.
func test_it_holds_behind_a_menu() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	var log_ui := auto_free(load("res://ui/log/LogUI.tscn").instantiate()) as LogUI
	add_child(log_ui)
	await _settle(2)
	log_ui.visible = true
	await _settle(2)
	var before := _gs.shift.left
	await _settle(20)
	assert_float(_gs.shift.left).is_equal(before)


# --- Exhausted --------------------------------------------------------------------

func test_exhausted_thrust_is_sluggish_and_a_rest_restores_it() -> void:
	var ship := _new_ship()
	var normal := ship.effective_thrust()
	assert_float(normal).is_equal(ship.thrust_power)
	_gs.shift.empty()
	assert_bool(ship.is_exhausted()).is_true()
	assert_float(ship.effective_thrust()).is_less(normal)
	assert_float(ship.effective_thrust()).is_equal_approx(normal * ShiftClock.EXHAUSTED_THRUST, 0.001)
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
	_gs.shift.empty()
	await _settle(2)
	var tired := await _burn(ship)
	assert_float(tired).is_less(rested * 0.75)
	assert_float(tired).is_greater(0.0)


func test_exhaustion_never_harms_the_ship() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	_gs.shift.empty()
	await _settle(60)
	assert_float(ship.hull_strength).is_equal(ship.max_hull)
	assert_bool(ship.is_gone()).is_false()


func test_the_sonar_flickers_only_while_exhausted() -> void:
	var ship := _new_ship()
	ship.global_position = Vector2(500, 0)
	await _settle(2)
	assert_bool(ship.sonar.flicker).is_false()
	_gs.shift.empty()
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
	_gs.shift.empty()
	assert_bool(glitch.pilot_exhausted()).is_true()
	var hit := false
	for i in 300:
		await get_tree().process_frame
		if glitch.severity() > 0.1:
			hit = true
			break
	assert_bool(hit).override_failure_message("the dashboard took a nod").is_true()


# --- Saved --------------------------------------------------------------------------

func test_the_save_holds_the_shift_and_an_old_save_is_full() -> void:
	_gs.shift.restore(432.5)
	Save.save(_gs, null, SAVE_FILE)
	_gs.shift.refill()
	Save.load_into(_gs, null, SAVE_FILE)
	assert_float(_gs.shift.left).is_equal_approx(432.5, 0.001)
	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_FILE)).is_equal(OK)
	cfg.erase_section(Save.SHIFT_SECTION)
	cfg.save(SAVE_FILE)
	_gs.shift.empty()
	Save.load_into(_gs, null, SAVE_FILE)
	assert_float(_gs.shift.left).is_equal(ShiftClock.LENGTH)
	assert_array(_levels).override_failure_message("a load warns of nothing").is_equal([ShiftClock.Level.EMPTY])


# --- The HUD ------------------------------------------------------------------------

func test_the_gauge_is_mustard_then_orange_below_thirty_percent_then_rust() -> void:
	assert_object(ShiftGauge.color_for(ShiftClock.level_for(ShiftClock.LENGTH))).is_equal(Colors.PRIMARY)
	assert_object(ShiftGauge.color_for(ShiftClock.level_for(ShiftClock.LENGTH * 0.31))).is_equal(Colors.PRIMARY)
	assert_object(ShiftGauge.color_for(ShiftClock.level_for(ShiftClock.LENGTH * 0.29))).is_equal(Colors.ORANGE)
	assert_object(ShiftGauge.color_for(ShiftClock.level_for(1.0))).is_equal(Colors.ORANGE)
	assert_object(ShiftGauge.color_for(ShiftClock.level_for(0.0))).is_equal(Colors.DANGER)


func test_the_gauge_lights_ten_blocks_and_shows_rest_only_at_empty() -> void:
	assert_int(ShiftGauge.lit_blocks(1.0)).is_equal(10)
	assert_int(ShiftGauge.lit_blocks(0.25)).is_equal(3)
	assert_int(ShiftGauge.lit_blocks(0.001)).is_equal(1)
	assert_int(ShiftGauge.lit_blocks(0.0)).is_equal(0)
	var gauge := auto_free(ShiftGauge.new()) as ShiftGauge
	gauge.set_shift(0.2, ShiftClock.Level.LOW)
	assert_bool(gauge.shows_rest()).is_false()
	gauge.set_shift(0.0, ShiftClock.Level.EMPTY)
	assert_bool(gauge.shows_rest()).is_true()
	assert_bool(ShiftGauge.tag_lit(0.1)).is_true()
	assert_bool(ShiftGauge.tag_lit(0.6)).is_false()


func test_the_hud_shows_the_shift_and_the_day() -> void:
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
	_gs.shift.set_left(ShiftClock.LENGTH * 0.2)
	Calendar.restore(7)
	await get_tree().process_frame
	assert_int(gauge.level).is_equal(ShiftClock.Level.LOW)
	assert_str(day.text).is_equal("DAY 007")
	Calendar.end_day()
	await get_tree().process_frame
	assert_float(gauge.ratio).is_equal(1.0)
	assert_str(day.text).is_equal("DAY 008")
