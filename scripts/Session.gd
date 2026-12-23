extends RefCounted
class_name Session

signal live

class Launch extends RefCounted:
	var boots := false
	var reset: Callable = func() -> void: pass
	var restore_world: Callable = func() -> void: pass
	var place_ship: Callable = func() -> void: pass

class Screen extends RefCounted:
	func cover(_boots: bool) -> bool:
		return false

	func uncover(_booting: bool, _wake: bool) -> void:
		pass

	func wakes() -> bool:
		return false

	func wake_up() -> void:
		pass

static var _launching := false

var _tree: SceneTree
var _ship: Ship
var _spawner: ShipSpawner
var _gs: GameState
var _screen: Screen
var tow_cost := 0
var _save: Callable


func _init(tree: SceneTree, ship: Ship, spawner: ShipSpawner, gs: GameState, screen: Screen = null, save := Callable()) -> void:
	_tree = tree
	_ship = ship
	_spawner = spawner
	_gs = gs
	_screen = screen if screen else Screen.new()
	_save = save if save.is_valid() else func(state: GameState, ship_: Ship) -> void: Save.save(state, ship_)


func run(launch: Launch) -> void:
	_launching = true
	_tree.call_group("interior_host", "leave")
	await launch.reset.call()
	var polygon := _ship.ship_polygon if _ship else null
	if polygon:
		polygon.visible = false
	var wake := _screen.wakes()
	var booting := _screen.cover(launch.boots)
	_tree.paused = false
	await _tree.process_frame

	await launch.restore_world.call()
	await launch.place_ship.call()

	await _screen.uncover(booting, wake)
	if polygon:
		polygon.visible = true
	_tree.paused = false
	_launching = false
	live.emit()
	EventBus.ship_respawned.emit()
	if _gs and _ship:
		_save.call(_gs, _ship)
	if wake:
		await _screen.wake_up()


func new_game(stage := Progress.Stage.DAY_1) -> Launch:
	var launch := Launch.new()
	var prologue := stage != Progress.Stage.POST_STORM
	launch.boots = prologue
	launch.reset = func() -> void:
		_clear_world()
		if _gs:
			_gs.reset_all_state()
			Mornings.seed_for(_gs.progress, stage)
			_gs.progress.set_stage(stage)
			Gear.start(_gs.progress)
			_gs.sync_cell()
			if prologue:
				_gs.make_station_intact()
		RobotRadio.reset()
		RobotRadio.guide_awake = false
		var field := EncounterField.get_instance(_tree)
		if field:
			field.reset()
		Calendar.restore(Mornings.day_for(stage))
		Rest.clear()
		if _ship:
			_ship.reset_to_initial_state()
	launch.restore_world = func() -> void:
		EventBus.planets_restored.emit()
		if _gs and not prologue:
			_gs.open_ship_log()
	launch.place_ship = func() -> void:
		if not _spawner:
			return
		# Clear stale orbits first, or the dock is read from a shifted station.
		PlanetDescent.set_orbits(_tree, [])
		var station := await _spawner.find_home_station()
		if not station:
			push_warning("Session: no home station for a new game")
		elif prologue:
			await _spawner.spawn_docked_at(station)
		else:
			await _spawner.spawn_adrift(station)
	return launch


func resume(saved: SaveSnapshot = null) -> Launch:
	if saved == null:
		saved = Save.snapshot()
	var launch := Launch.new()
	launch.boots = _gs != null and _gs.progress.resumed().flagged(Progress.CORE_STARTED)
	# A dictionary because a lambda can't reassign a captured local.
	var held := {"clamped": null}
	launch.restore_world = func() -> void:
		if _gs and _ship:
			Save.load_into(_gs, _ship, saved)
			_clear_world()
			var world := _ship.get_parent()
			DerelictShip.restore_all(world, _ship.ship_polygon, saved.derelicts())
			held.clamped = Freight.restore_all(world, saved.freight(), _gs.progress)
		var field := EncounterField.get_instance(_tree)
		if field:
			field.restore(saved.encounters())
		var belt = _tree.get_first_node_in_group(&"asteroid_belt")
		if belt:
			belt.restore(saved.belt())
		Calendar.restore(saved.day())
		Rest.clear()
		EventBus.planets_restored.emit()
		await _tree.physics_frame
	launch.place_ship = func() -> void:
		if not _spawner:
			return
		var clamped: Variant = held.clamped
		var orbits: Variant = saved.orbits()
		if orbits != null:
			PlanetDescent.set_orbits(_tree, [])
		if clamped != null:
			await _spawner.spawn_in_flight(saved.spawn_position(), saved.spawn_rotation(), saved.spawn_velocity())
			if is_instance_valid(clamped) and not _ship.carry(clamped, true):
				Freight.unpack_stack(clamped)
		elif saved.aboard() != "":
			var at := Transform2D(saved.spawn_rotation(), saved.spawn_position())
			var d := BigDerelict.find_by_key(_tree, saved.aboard())
			if d:
				at = d.breach_park()
			await _spawner.spawn_in_flight(at.origin, at.get_rotation(), Vector2.ZERO)
		elif saved.in_flight():
			await _spawner.spawn_in_flight(saved.spawn_position(), saved.spawn_rotation(), saved.spawn_velocity())
		else:
			if saved.dockable_key() == "":
				PlanetDescent.set_orbits(_tree, [])
			await _spawner.spawn_home(saved)
		if orbits != null:
			PlanetDescent.set_orbits(_tree, orbits)
	return launch


func relaunch() -> Launch:
	var launch := Launch.new()
	launch.boots = StationPower.is_powered(_gs)
	launch.reset = func() -> void:
		if _ship:
			_ship.relaunch()
		if _gs:
			_gs.cell.refill()
	launch.restore_world = func() -> void:
		Calendar.end_day()
	launch.place_ship = func() -> void:
		if _spawner:
			PlanetDescent.set_orbits(_tree, [])
			await _spawner.spawn_home(Save.snapshot())
	return launch


func tow(crew := true) -> Launch:
	var launch := Launch.new()
	launch.reset = func() -> void:
		if _ship:
			_ship.let_go_all()
			_ship.tow_reset()
	launch.restore_world = func() -> void:
		Calendar.end_day()
		if _gs:
			_gs.cell.refill(Cell.BAD_SLEEP if crew else Cell.LIMP_SLEEP)
			if crew:
				tow_cost = mini(Economy.TOW_COST, _gs.stores)
				_gs.stores -= tow_cost
				_gs.write_log(ShipLog.SYS, Loc.t(&"SHIPLOG_TOW"), Loc.t(&"SHIPLOG_HOME_CR") % tow_cost, ShipLog.WARN)
			else:
				_gs.write_log(ShipLog.SYS, Names.GUIDE_SHOWN, Loc.t(&"SHIPLOG_BROUGHT_HOME"), ShipLog.WARN)
	launch.place_ship = func() -> void:
		if _spawner:
			PlanetDescent.set_orbits(_tree, [])
			var station := await _spawner.find_home_station()
			if station:
				await _spawner.spawn_docked_at(station)
			else:
				await _spawner.spawn_home(Save.snapshot())
	return launch


static func is_launching() -> bool:
	return _launching


func _clear_world() -> void:
	DerelictShip.clear_all(_tree)
	Freight.clear_all(_tree)
