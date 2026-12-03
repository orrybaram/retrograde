extends GdUnitTestSuite

## Tests for the dock's spending (issue #137): docked at a running port, SRV-7 spends Stores on
## the ship with no menu: the tank is topped up past the free half, as far as the Stores
## allow. There is no hull to patch (#205): Stores go to fuel only.
##
## The GameState is kept out of the tree on purpose, so the dock's autosave finds nothing
## to save and never touches the player's save file.


func _gs(stores: int) -> GameState:
	var gs := auto_free(GameState.new()) as GameState
	gs.progress.flag(Progress.CORE_STARTED)
	gs.stores = stores
	return gs


func _ship(fuel: float) -> Ship:
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(ship)
	ship.drive.fuel = fuel
	return ship


func _landed(ship: Ship) -> LandedState:
	var state := auto_free(LandedState.new()) as LandedState
	state.entity = ship
	return state


## Docks as a running port does, then runs the dock's work for `seconds`, in small steps,
## the way physics_process does.
func _dock(state: LandedState, gs: GameState, seconds: float) -> void:
	state._start_refuel(gs)
	state._start_service(gs)
	var step := 1.0 / 60.0
	var t := 0.0
	while t < seconds:
		state._service(step)
		t += step


func _full_fuel_cost(ship: Ship) -> int:
	return ceili(ship.drive.max_fuel * (1.0 - Drive.FREE_FRACTION) * Economy.REFUEL_COST_PER_POINT)


func test_nothing_is_bought_while_the_free_half_fills() -> void:
	var ship := _ship(0.0)
	var gs := _gs(10000)
	var state := _landed(ship)
	state.locked_dockable = ship  # docked: anything non-null
	_dock(state, gs, LandedState.REFUEL_TIME * Drive.FREE_FRACTION * 0.5)
	assert_float(ship.drive.fuel).is_less(ship.drive.max_fuel * Drive.FREE_FRACTION)
	assert_int(gs.stores).is_equal(10000)


func test_with_stores_left_the_tank_fills_past_half() -> void:
	var ship := _ship(0.0)
	var gs := _gs(10000)
	var state := _landed(ship)
	state.locked_dockable = ship
	_dock(state, gs, LandedState.REFUEL_TIME * 2.0)
	assert_float(ship.drive.fuel).is_equal(ship.drive.max_fuel)
	assert_int(gs.stores).is_equal(10000 - _full_fuel_cost(ship))
	assert_bool(state._topping_up).is_false()


func test_from_the_free_half_stores_go_straight_to_the_tank() -> void:
	var ship := _ship(0.0)
	ship.drive.fuel = ship.drive.max_fuel * Drive.FREE_FRACTION
	var gs := _gs(1000)
	var state := _landed(ship)
	state.locked_dockable = ship
	_dock(state, gs, LandedState.REFUEL_TIME * 2.0)
	assert_float(ship.drive.fuel).is_equal(ship.drive.max_fuel)
	assert_int(gs.stores).is_equal(1000 - _full_fuel_cost(ship))


func test_too_few_stores_partly_fill_the_tank_and_reach_zero() -> void:
	var ship := _ship(0.0)
	var gs := _gs(10)
	var state := _landed(ship)
	state.locked_dockable = ship
	_dock(state, gs, LandedState.REFUEL_TIME * 2.0)
	assert_int(gs.stores).is_equal(0)
	var expected := ship.drive.max_fuel * Drive.FREE_FRACTION + 10.0 / Economy.REFUEL_COST_PER_POINT
	assert_float(ship.drive.fuel).is_equal_approx(expected, 0.01)


func test_no_stores_buys_nothing() -> void:
	var ship := _ship(0.0)
	var gs := _gs(0)
	var state := _landed(ship)
	state.locked_dockable = ship
	_dock(state, gs, LandedState.REFUEL_TIME * 2.0)
	assert_float(ship.drive.fuel).is_equal_approx(ship.drive.max_fuel * Drive.FREE_FRACTION, 0.001)


## A spent cell isn't bought back: the dock spends on fuel only, whatever the cell holds.
func test_a_full_tank_spends_nothing_even_on_a_low_cell() -> void:
	var ship := _ship(150.0)
	ship.drive.fuel = ship.drive.max_fuel
	var gs := _gs(500)
	gs.cell.set_left(10.0)
	var state := _landed(ship)
	state.locked_dockable = ship
	_dock(state, gs, 1.0)
	assert_int(gs.stores).is_equal(500)
	assert_float(gs.cell.left).is_equal(10.0)


## Taking off mid-spend stops it, and settles the fraction of a Store already run up.
func test_leaving_the_dock_stops_the_spending() -> void:
	var ship := _ship(0.0)
	ship.drive.fuel = ship.drive.max_fuel * Drive.FREE_FRACTION
	var gs := _gs(10000)
	var state := _landed(ship)
	state.locked_dockable = ship
	_dock(state, gs, 0.5)
	var fuel := ship.drive.fuel
	assert_float(fuel).is_greater(ship.drive.max_fuel * Drive.FREE_FRACTION)
	state._topping_up = false
	state._settle()
	var stores := gs.stores
	assert_int(stores).is_less(10000)
	state._service(1.0)
	assert_float(ship.drive.fuel).is_equal(fuel)
	assert_int(gs.stores).is_equal(stores)


func test_a_spent_cell_holds_the_fill_until_the_pilot_rests() -> void:
	var ship := _ship(0.0)
	var gs := _gs(500)
	ship.gs = gs
	gs.cell.empty()
	var state := _landed(ship)
	_dock(state, gs, LandedState.REFUEL_TIME * 2.0)
	assert_float(ship.drive.fuel).is_equal(0.0)
	assert_int(gs.stores).is_equal(500)
	gs.cell.refill(Cell.BAD_SLEEP)
	state._service(1.0)
	assert_float(ship.drive.fuel).is_greater(0.0)
	ship.gs = null
